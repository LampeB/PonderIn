/// Where the router sends [location].
///
/// V1 has no account ([accountsEnabled] false, AppConfig.accountsEnabled):
/// the sign-in screens are never shown, and an old link to them lands on the
/// splash, which opens the home screen once the local profile is ready
/// (OFF-02).
///
/// With accounts (V2), session arrival can precede the profile response. The
/// splash gate owns restoring account data before any authenticated landing
/// page is shown.
String? authRedirect({
  required bool isSignedIn,
  required String location,
  bool accountsEnabled = true,
}) {
  final signInScreen = location == '/welcome' || location == '/auth';
  if (!accountsEnabled) return signInScreen ? '/splash' : null;
  final public = location == '/splash' || signInScreen;
  if (!isSignedIn && !public) {
    return '/welcome';
  }
  if (isSignedIn && signInScreen) {
    return '/splash';
  }
  return null;
}
