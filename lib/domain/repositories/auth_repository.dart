import '../entities/app_user.dart';
import '../../core/errors/failure.dart';

typedef SignUpOutcome = ({AppUser user, bool requiresEmailConfirmation});

abstract interface class AuthRepository {
  Stream<AppUser?> get authStateChanges;
  AppUser? get currentUser;

  Future<Result<AppUser>> signInWithEmail({
    required String email,
    required String password,
  });

  Future<Result<SignUpOutcome>> signUpWithEmail({
    required String email,
    required String password,
    required String username,
  });

  Future<Result<AppUser>> signInWithGoogle();
  Future<Result<AppUser>> signInWithApple();
  Future<Result<void>> signOut();
  Future<Result<void>> sendPasswordResetEmail(String email);
  Future<Result<AppUser>> updateProfile({
    String? displayName,
    String? avatarUrl,
    String? bio,
  });
  Future<Result<AppUser>> reloadProfile();
  Future<Result<void>> updateStreak({
    required String userId,
    required DateTime studyDate,
  });
  Future<Result<void>> deleteAccount();
}

/// A login and its auth event can share the same profile initialization.
abstract interface class AuthProfileHydrator {
  Future<Result<AppUser>> hydrateProfile();

  /// Marks events that require a fresh read even for an enriched session.
  Stream<({AppUser? user, bool refreshProfile})> get profileSessionChanges;
}
