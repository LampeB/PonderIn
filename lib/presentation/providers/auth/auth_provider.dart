import 'dart:async' show StreamController, unawaited;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/datasources/remote/auth_remote_datasource.dart';
import '../../../data/repositories/auth_repository_impl.dart';
import '../../../domain/entities/app_user.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/failure.dart';
import '../purchases/purchase_service_provider.dart';

// Test builds deliberately skip the RevenueCat bootstrap. Auth must skip its
// companion login/logout calls too, otherwise native purchase calls race the
// E2E runner with an unconfigured SDK.
const _kTestMode = bool.fromEnvironment('TEST_MODE');

/// Whether accounts exist in this build (AppConfig.accountsEnabled). Off in
/// V1: Supabase is not initialised, no session is read, and the account is
/// always null. Tests of the account code turn it on.
final accountsEnabledProvider = Provider<bool>(
  (_) => AppConfig.accountsEnabled,
);

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  if (!ref.watch(accountsEnabledProvider)) {
    // V1 never initialises Supabase: reaching the server is a bug.
    throw StateError('No account server in this build (V1).');
  }
  return Supabase.instance.client;
});

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>(
  (ref) => AuthRemoteDataSource(ref.watch(supabaseClientProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepositoryImpl(ref.watch(authRemoteDataSourceProvider)),
);

final authStateProvider = AsyncNotifierProvider<AuthNotifier, AppUser?>(
  AuthNotifier.new,
);

/// A stable token for work started by the signed-in session. Auth transitions
/// rotate it synchronously, even if downstream providers haven't rebuilt yet.
final authSessionIdentityProvider = Provider<AuthSessionIdentity>((ref) {
  final identity = AuthSessionIdentity._();
  ref.onDispose(identity._dispose);
  return identity;
});

class AuthSessionIdentity {
  AuthSessionIdentity._();

  AuthRepository? _repository;
  String? _userId;
  Object _token = Object();
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  Object get token {
    final repository = _repository;
    // The local session can change before its auth event is delivered.
    if (repository != null) _setUser(repository.currentUser?.id);
    return _token;
  }

  bool matches(Object captured, String userId) =>
      identical(captured, token) && (_repository == null || _userId == userId);

  void _setUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;
    _token = Object();
    if (!_changes.isClosed) _changes.add(null);
  }

  void _invalidate() {
    _repository = null;
    _userId = null;
    _token = Object();
    if (!_changes.isClosed) _changes.add(null);
  }

  void _dispose() {
    _invalidate();
    unawaited(_changes.close());
  }
}

class AuthNotifier extends AsyncNotifier<AppUser?> {
  late AuthRepository _repo;
  int _revision = 0;
  bool _active = false;

  AuthSessionIdentity get _sessionIdentity =>
      ref.read(authSessionIdentityProvider);

  void _publishSession(AuthSessionIdentity identity, String? userId) {
    identity._setUser(userId);
    if (_kTestMode) return;
    final token = identity._token;
    ref
        .read(purchaseServiceProvider)
        .setSession(
          userId,
          token,
          isCurrent: () => userId != null && identity.matches(token, userId),
        );
  }

  bool _isCurrent(int revision, AuthRepository repo, String? userId) =>
      _active &&
      revision == _revision &&
      identical(repo, _repo) &&
      repo.currentUser?.id == userId;

  Stream<AppUser?> get stream => _repo.authStateChanges;

  @override
  Future<AppUser?> build() async {
    // No account in V1: no repository, no session, no profile request.
    if (!ref.watch(accountsEnabledProvider)) return null;
    final repo = _repo = ref.watch(authRepositoryProvider);
    final profiles = repo is AuthProfileHydrator
        ? repo as AuthProfileHydrator
        : null;
    Future<Result<AppUser>> hydrateProfile() =>
        profiles?.hydrateProfile() ?? repo.reloadProfile();

    final identity = _sessionIdentity;
    final user = repo.currentUser;
    identity._repository = repo;
    _publishSession(identity, user?.id);
    _active = true;
    final revision = ++_revision;
    // Establish the local identity before refreshing its profile.
    final changes =
        profiles?.profileSessionChanges ??
        repo.authStateChanges.map((user) => (user: user, refreshProfile: true));
    final subscription = changes.listen((change) async {
      if (!_active || !identical(repo, _repo)) return;
      final user = change.user;
      _publishSession(identity, user?.id);
      final local = repo.currentUser;
      if (local?.id != user?.id) return;
      final eventRevision = ++_revision;
      if (user == null) {
        state = const AsyncData(null);
        return;
      }
      // Isolate local reads as soon as the session changes, even if fetching
      // the new account's profile is slow. Keep an enriched same-user profile.
      if (state.valueOrNull?.id != user.id) state = AsyncData(local ?? user);
      final result = await (change.refreshProfile
          ? repo.reloadProfile()
          : hydrateProfile());
      if (!_isCurrent(eventRevision, repo, user.id)) return;
      final profile = result.valueOrNull;
      if (profile?.id == user.id) state = AsyncData(profile);
    });
    ref.onDispose(() {
      unawaited(subscription.cancel());
      if (identical(repo, _repo)) {
        _active = false;
        identity._invalidate();
        ++_revision;
      }
    });
    if (user == null) return null;
    final result = await hydrateProfile();
    if (!_isCurrent(revision, repo, user.id)) {
      // Riverpod also consumes build's returned future. Never return the old
      // identity after an intervening event/method already changed the state.
      if (!_active || !identical(repo, _repo)) return null;
      final current = repo.currentUser;
      final shown = state.valueOrNull;
      return shown?.id == current?.id ? shown : null;
    }
    final profile = result.valueOrNull;
    return profile?.id == user.id ? profile : user;
  }

  Future<Result<AppUser>> signIn(String email, String password) async {
    final repo = _repo;
    final revision = ++_revision;
    _publishSession(_sessionIdentity, null);
    state = const AsyncLoading();
    final result = await repo.signInWithEmail(email: email, password: password);
    if (!_active || revision != _revision || !identical(repo, _repo)) {
      return result;
    }
    result.fold(
      onSuccess: (user) {
        if (!_isCurrent(revision, repo, user.id)) return;
        _publishSession(_sessionIdentity, user.id);
        state = AsyncData(user);
      },
      onFailure: (e) => state = AsyncError(e, StackTrace.current),
    );
    return result;
  }

  Future<Result<SignUpOutcome>> signUp(
    String email,
    String password,
    String username,
  ) async {
    final repo = _repo;
    final revision = ++_revision;
    _publishSession(_sessionIdentity, null);
    state = const AsyncLoading();
    final result = await repo.signUpWithEmail(
      email: email,
      password: password,
      username: username,
    );
    if (!_active || revision != _revision || !identical(repo, _repo)) {
      return result;
    }
    result.fold(
      onSuccess: (outcome) {
        if (outcome.requiresEmailConfirmation) {
          final current = repo.currentUser;
          _publishSession(_sessionIdentity, current?.id);
          state = AsyncData(current);
          return;
        }
        final user = outcome.user;
        if (!_isCurrent(revision, repo, user.id)) return;
        _publishSession(_sessionIdentity, user.id);
        state = AsyncData(user);
      },
      onFailure: (e) => state = AsyncError(e, StackTrace.current),
    );
    return result;
  }

  Future<void> signOut() async {
    final repo = _repo;
    ++_revision;
    _publishSession(_sessionIdentity, null);
    state = const AsyncData(null);
    await repo.signOut();
  }

  Future<void> reloadProfile() async {
    final repo = _repo;
    final userId = repo.currentUser?.id;
    final revision = ++_revision;
    if (userId == null) return;
    final result = await repo.reloadProfile();
    if (!_isCurrent(revision, repo, userId)) return;
    result.fold(
      onSuccess: (user) {
        if (user.id == userId) state = AsyncData(user);
      },
      onFailure: (_) {},
    );
  }

  /// A slow profile request must not hide an already restored local session.
  /// The pending request may still enrich this identity when it completes.
  AppUser? useLocalSession() {
    if (!ref.read(accountsEnabledProvider)) return null;
    final user = ref.read(authRepositoryProvider).currentUser;
    _publishSession(_sessionIdentity, user?.id);
    final resolved = state.valueOrNull;
    if (user != null && resolved?.id == user.id) return resolved;
    state = AsyncData(user);
    return user;
  }

  Future<Result<void>> sendPasswordReset(String email) =>
      _repo.sendPasswordResetEmail(email);
}

final currentUserProvider = Provider<AppUser?>((ref) {
  return ref.watch(authStateProvider).valueOrNull;
});
