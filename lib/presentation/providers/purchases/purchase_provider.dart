import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../auth/auth_provider.dart';

/// Whether subscriptions exist in this build (AppConfig.subscriptionsEnabled):
/// off in V1 and V2, so no upgrade action, no `/paywall` push and no
/// free-plan cap. Tests of the V3 behaviour override it.
final subscriptionsEnabledProvider = Provider<bool>(
  (_) => AppConfig.subscriptionsEnabled,
);

/// True when the account server grants premium access (paid, student or
/// manual subscription type). V1 has no account, so this is always false.
///
/// The store SDK (RevenueCat), its purchase flow and the subscription offer
/// screen left the code with V1-05 (docs/decisions/2026-12-19-v1-native-boundary.md):
/// V3 (subscriptions) brings them back from the Git history.
final isPremiumProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  final session = ref.watch(authSessionIdentityProvider);
  if (user == null || !session.matches(session.token, user.id)) return false;
  return user.subscriptionType.hasAccess;
});

/// Whether the free-plan caps (lists, words per list) apply. V1 and V2 have
/// no subscription, so no commercial cap (V1-06, V1-05); with accounts and
/// subscriptions (V3) the caps return for a learner without premium access.
final commercialLimitsProvider = Provider<bool>(
  (ref) =>
      ref.watch(accountsEnabledProvider) &&
      ref.watch(subscriptionsEnabledProvider) &&
      !ref.watch(isPremiumProvider),
);
