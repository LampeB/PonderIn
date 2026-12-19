import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import '../../helpers/local_owner.dart';

/// Premium access comes only from the tier the account server grants
/// (student, manual or paid premium). The store SDK (RevenueCat) left the
/// code with V1-05 (docs/decisions/2026-12-19-v1-native-boundary.md).

AppUser _user(SubscriptionType sub) => AppUser(
  id: 'u',
  email: 't@t.fr',
  username: 'thomas',
  subscriptionType: sub,
  createdAt: DateTime(2026),
);

ProviderContainer _container({AppUser? user}) {
  final c = ProviderContainer(
    overrides: [
      // These tests cover the account code (V2): accounts on.
      accountsEnabledProvider.overrideWithValue(true),
      // The local owner follows the account, as for an adopted profile.
      localOwnerIdProvider.overrideWith(
        (ref) => ref.watch(currentUserProvider)?.id,
      ),
      ...signedInAs(user),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('free user → not premium', () {
    final c = _container(user: _user(SubscriptionType.free));
    expect(c.read(isPremiumProvider), isFalse);
  });

  test('student tier → premium (granted by the account server)', () {
    final c = _container(user: _user(SubscriptionType.student));
    expect(c.read(isPremiumProvider), isTrue);
  });

  test('signed out → not premium', () {
    final c = _container();
    expect(c.read(isPremiumProvider), isFalse);
  });

  // V1 and V2 have no subscription (V1-06, V1-05): the free-plan caps apply
  // only with accounts and subscriptions (V3), to a learner without premium.
  for (final (accounts, subscriptions, premium, limited) in [
    (false, false, false, false),
    (false, true, false, false),
    (true, false, false, false),
    (true, true, false, true),
    (true, true, true, false),
  ]) {
    test('commercial caps: accounts $accounts, subscriptions $subscriptions, '
        'premium $premium → $limited', () {
      final c = ProviderContainer(
        overrides: [
          accountsEnabledProvider.overrideWithValue(accounts),
          subscriptionsEnabledProvider.overrideWithValue(subscriptions),
          isPremiumProvider.overrideWithValue(premium),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(commercialLimitsProvider), limited);
    });
  }
}
