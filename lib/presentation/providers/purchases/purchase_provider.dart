import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_provider.dart';

/// True when the account server grants premium access (paid, student or
/// manual subscription type). V1 has no account, so this is always false.
///
/// The store SDK (RevenueCat), its purchase flow and the subscription offer
/// screen left the code with V1-05 (docs/decisions/2026-12-19-v1-native-boundary.md):
/// V2 brings them back with the store, from the Git history.
final isPremiumProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  final session = ref.watch(authSessionIdentityProvider);
  if (user == null || !session.matches(session.token, user.id)) return false;
  return user.subscriptionType.hasAccess;
});

/// Whether the free-plan caps (lists, words per list) apply. V1 has no
/// subscription, so it has no commercial cap (V1-06); with accounts the caps
/// return for a learner without premium access.
final commercialLimitsProvider = Provider<bool>(
  (ref) => ref.watch(accountsEnabledProvider) && !ref.watch(isPremiumProvider),
);
