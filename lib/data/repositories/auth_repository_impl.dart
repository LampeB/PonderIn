import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../domain/entities/app_user.dart';
import '../../domain/entities/subscription_type.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../core/errors/failure.dart';
import '../../core/errors/app_exception.dart';
import '../datasources/remote/auth_remote_datasource.dart';

class AuthRepositoryImpl implements AuthRepository, AuthProfileHydrator {
  AuthRepositoryImpl(this._remote);
  final AuthRemote _remote;

  String? _accountId;
  int _accountRevision = 0;
  int _profileRevision = 0;
  Future<Result<AppUser>>? _profileRead;
  AppUser? _lastProfile;

  static const _inactiveAccount = Failure<AppUser>(
    AuthException('Profile account is no longer active'),
  );

  sb.User? get _activeUser {
    final user = _remote.currentUser;
    _observeAccount(user?.id);
    return user;
  }

  void _observeAccount(String? id) {
    if (id == _accountId) return;
    _accountId = id;
    _resetProfile();
  }

  void _resetProfile() {
    ++_accountRevision;
    _lastProfile = null;
    _profileRead = null;
  }

  bool _isActive(sb.User user, int revision) =>
      _activeUser?.id == user.id && _accountRevision == revision;

  @override
  Stream<AppUser?> get authStateChanges =>
      profileSessionChanges.map((change) => change.user);

  @override
  Stream<({AppUser? user, bool refreshProfile})> get profileSessionChanges =>
      _remote.authStateChanges.map((state) {
        final user = state.event == sb.AuthChangeEvent.signedOut
            ? null
            : state.session?.user;
        _observeAccount(user?.id);
        return (
          user: user == null ? null : _mapUser(user),
          refreshProfile: switch (state.event) {
            sb.AuthChangeEvent.initialSession ||
            sb.AuthChangeEvent.signedIn ||
            sb.AuthChangeEvent.signedOut => false,
            _ => true,
          },
        );
      });

  @override
  AppUser? get currentUser {
    final user = _activeUser;
    if (user == null) return null;
    final profile = _lastProfile;
    final email = user.email ?? '';
    if (profile == null) return _mapUser(user);
    return profile.email == email ? profile : profile.copyWith(email: email);
  }

  @override
  Future<Result<AppUser>> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final result = await _remote.signInWithEmail(email, password);
    return result.fold(
      onSuccess: (user) async {
        if (_activeUser?.id != user.id) return _inactiveAccount;
        return _finishAuthentication(user);
      },
      onFailure: (e) => Failure(e),
    );
  }

  @override
  Future<Result<SignUpOutcome>> signUpWithEmail({
    required String email,
    required String password,
    required String username,
  }) async {
    final normalized = username.trim().toLowerCase();

    if (await _remote.checkUsernameExists(normalized)) {
      return const Failure(
        AuthException.forReason(AuthFailureReason.usernameTaken),
      );
    }

    final result = await _remote.signUpWithEmail(email, password, normalized);
    return result.fold(
      onSuccess: (signup) async {
        final user = signup.user;
        // With email confirmation enabled, signup can return a user without
        // a signed-in session. The database trigger creates its profile.
        if (!signup.sessionEstablished) {
          return Success((
            user: _mapUser(user, fallbackUsername: normalized),
            requiresEmailConfirmation: true,
          ));
        }
        if (_activeUser?.id != user.id) {
          return Failure(_inactiveAccount.exception);
        }
        final profile = await _finishAuthentication(
          user,
          fallbackUsername: normalized,
        );
        return profile.fold(
          onSuccess: (user) =>
              Success((user: user, requiresEmailConfirmation: false)),
          onFailure: (e) => Failure(e),
        );
      },
      onFailure: (e) => Failure(e),
    );
  }

  Future<Result<AppUser>> _finishAuthentication(
    sb.User user, {
    String? fallbackUsername,
  }) async {
    final revision = _accountRevision;
    final result = await _hydrate(user, fallbackUsername: fallbackUsername);
    if (!_isActive(user, revision)) return _inactiveAccount;
    // Valid credentials establish a local session even if the profile is
    // temporarily unavailable. Prefer any profile already read for it.
    return Success(
      result.valueOrNull ??
          _lastProfile ??
          _mapUser(user, fallbackUsername: fallbackUsername),
    );
  }

  @override
  Future<Result<AppUser>> signInWithGoogle() async {
    // OAuth handled by Supabase deep link; implement platform-specific flow
    return const Failure(UnknownException('Google sign-in not yet configured'));
  }

  @override
  Future<Result<AppUser>> signInWithApple() async {
    return const Failure(UnknownException('Apple sign-in not yet configured'));
  }

  @override
  Future<Result<void>> signOut() {
    _resetProfile();
    return _remote.signOut();
  }

  @override
  Future<Result<void>> sendPasswordResetEmail(String email) =>
      _remote.sendPasswordReset(email);

  @override
  Future<Result<AppUser>> updateProfile({
    String? displayName,
    String? avatarUrl,
    String? bio,
  }) async {
    final user = _activeUser;
    if (user == null) return const Failure(AuthException('Not signed in'));
    final revision = _accountRevision;
    final profileRevision = ++_profileRevision;
    _profileRead = null;
    final data = {
      'id': user.id,
      'display_name': ?displayName,
      'avatar_url': ?avatarUrl,
      'bio': ?bio,
      'updated_at': DateTime.now().toIso8601String(),
    };
    final result = await _remote.upsertProfile(data);
    if (!_isActive(user, revision)) return _inactiveAccount;
    if (result.exceptionOrNull case final error?) return Failure(error);
    if (_superseded(user, revision, profileRevision) case final stale?) {
      return stale;
    }
    return result.fold(
      onSuccess: (p) => Success(_lastProfile = _mapUserWithProfile(user, p)),
      onFailure: (e) => Failure(e),
    );
  }

  @override
  Future<Result<AppUser>> reloadProfile() async {
    final user = _activeUser;
    if (user == null) return const Failure(AuthException('Not signed in'));
    return _startProfileRead(user);
  }

  @override
  Future<Result<AppUser>> hydrateProfile() async {
    final user = _activeUser;
    if (user == null) return const Failure(AuthException('Not signed in'));
    return _hydrate(user);
  }

  Future<Result<AppUser>> _hydrate(sb.User user, {String? fallbackUsername}) {
    if (_profileRead case final active?) return active;
    if (_lastProfile != null) return Future.value(Success(currentUser!));
    return _startProfileRead(user, fallbackUsername: fallbackUsername);
  }

  Future<Result<AppUser>> _startProfileRead(
    sb.User user, {
    String? fallbackUsername,
  }) {
    final account = _accountRevision;
    final profile = ++_profileRevision;
    return _profileRead =
        _loadProfile(
          user,
          account,
          profile,
          fallbackUsername: fallbackUsername,
        ).whenComplete(() {
          if (account == _accountRevision && profile == _profileRevision) {
            _profileRead = null;
          }
        });
  }

  Result<AppUser>? _superseded(sb.User user, int account, int profile) {
    if (!_isActive(user, account)) return _inactiveAccount;
    if (profile == _profileRevision) return null;
    return _lastProfile == null
        ? const Failure(AuthException('Profile request was superseded'))
        : Success(currentUser!);
  }

  Future<Result<AppUser>> _loadProfile(
    sb.User user,
    int account,
    int revision, {
    String? fallbackUsername,
  }) async {
    final fetched = await _remote.getProfile(user.id);
    if (_superseded(user, account, revision) case final stale?) return stale;
    if (fetched.exceptionOrNull case final error?) return Failure(error);
    var profile = fetched.valueOrNull;
    if (profile == null) {
      final username = _safeUsername(
        user.userMetadata?['username'] as String? ?? fallbackUsername,
        user.email,
      );
      final created = await _remote.createProfileIfMissing({
        'id': user.id,
        'username': username,
        'display_name': username,
      });
      if (_superseded(user, account, revision) case final stale?) return stale;
      if (created.exceptionOrNull case final error?) return Failure(error);
      profile = created.valueOrNull;
      if (profile == null) {
        // A concurrent writer won the insert. Read its profile as-is.
        final winner = await _remote.getProfile(user.id);
        if (_superseded(user, account, revision) case final stale?) {
          return stale;
        }
        if (winner.exceptionOrNull case final error?) return Failure(error);
        profile = winner.valueOrNull;
      }
    }
    if (profile == null) return const Failure(NotFoundException());
    return Success(_lastProfile = _mapUserWithProfile(user, profile));
  }

  // Ensures username meets DB minimum length of 3 chars.
  static String _safeUsername(String? fromMeta, String? email) {
    final raw = fromMeta ?? email?.split('@').first ?? 'user';
    return raw.length >= 3 ? raw : raw.padRight(3, '_');
  }

  @override
  Future<Result<void>> updateStreak({
    required String userId,
    required DateTime studyDate,
  }) async {
    final user = _activeUser;
    if (user == null || user.id != userId) {
      return const Failure(AuthException('Study account is no longer active'));
    }
    final account = _accountRevision;
    final result = await _remote.updateStreak(
      userId: userId,
      studyDate: studyDate,
    );
    if (result.isSuccess && _isActive(user, account)) {
      ++_profileRevision;
      _profileRead = null;
    }
    return result;
  }

  @override
  Future<Result<void>> deleteAccount() async {
    // Requires Supabase admin call — implement via Edge Function
    return const Failure(
      UnknownException('Account deletion not yet implemented'),
    );
  }

  AppUser _mapUser(sb.User user, {String? fallbackUsername}) => AppUser(
    id: user.id,
    email: user.email ?? '',
    username:
        user.userMetadata?['username'] as String? ?? fallbackUsername ?? '',
    createdAt: DateTime.tryParse(user.createdAt) ?? DateTime.now(),
  );

  AppUser _mapUserWithProfile(sb.User user, Map<String, dynamic> profile) =>
      AppUser(
        id: user.id,
        email: user.email ?? '',
        username: profile['username'] as String? ?? '',
        displayName: profile['display_name'] as String?,
        avatarUrl: profile['avatar_url'] as String?,
        bio: profile['bio'] as String?,
        totalWordsMastered: profile['total_words_mastered'] as int? ?? 0,
        currentStreak: profile['current_streak'] as int? ?? 0,
        longestStreak: profile['longest_streak'] as int? ?? 0,
        lastStudyDate: DateTime.tryParse(
          profile['last_study_date'] as String? ?? '',
        ),
        subscriptionType: SubscriptionType.fromString(
          profile['subscription_type'] as String?,
        ),
        createdAt: DateTime.tryParse(user.createdAt) ?? DateTime.now(),
      );
}
