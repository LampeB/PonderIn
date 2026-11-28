import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:vocab_kr/core/config/app_config.dart';
import 'package:vocab_kr/core/errors/app_exception.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/domain/repositories/auth_repository.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/purchases/purchase_provider.dart';
import 'package:vocab_kr/services/purchases/purchase_service.dart';

/// The premium decision combines two sources: a RevenueCat entitlement OR a
/// Supabase-granted tier (student / manual premium). This pins the OR.

AppUser _user(SubscriptionType sub) => AppUser(
  id: 'u',
  email: 't@t.fr',
  username: 'thomas',
  subscriptionType: sub,
  createdAt: DateTime(2026),
);

/// Minimal RevenueCat CustomerInfo built from JSON (the models are
/// json-constructible; no plugin needed).
CustomerInfo _customerInfo({required bool premiumActive}) =>
    CustomerInfo.fromJson(_customerJson(premiumActive: premiumActive));

Map<String, dynamic> _customerJson({required bool premiumActive}) {
  final entitlement = {
    'identifier': 'premium',
    'isActive': true,
    'willRenew': true,
    'periodType': 'NORMAL',
    'latestPurchaseDate': '2026-07-01T00:00:00Z',
    'latestPurchaseDateMillis': 0,
    'originalPurchaseDate': '2026-07-01T00:00:00Z',
    'originalPurchaseDateMillis': 0,
    'productIdentifier': 'premium_annual',
    'isSandbox': false,
    'ownershipType': 'PURCHASED',
    'store': 'APP_STORE',
    'verification': 'NOT_REQUESTED',
  };
  return {
    'entitlements': {
      'all': premiumActive ? {'premium': entitlement} : <String, dynamic>{},
      'active': premiumActive ? {'premium': entitlement} : <String, dynamic>{},
      'verification': 'NOT_REQUESTED',
    },
    'allPurchaseDates': <String, dynamic>{},
    'activeSubscriptions': <String>[],
    'allPurchasedProductIdentifiers': <String>[],
    'nonSubscriptionTransactions': <dynamic>[],
    'firstSeen': '2026-07-01T00:00:00Z',
    'originalAppUserId': 'anonymous-purchase-alias',
    'requestDate': '2026-07-01T00:00:00Z',
    'allExpirationDates': <String, dynamic>{},
    'originalApplicationVersion': null,
    'originalPurchaseDate': null,
    'managementURL': null,
    'latestExpirationDate': null,
  };
}

class _BillingAuth implements AuthRepository {
  _BillingAuth(this.currentUser);
  final changes = StreamController<AppUser?>.broadcast(sync: true);
  Future<Result<AppUser>>? profile;
  @override
  AppUser? currentUser;
  @override
  Stream<AppUser?> get authStateChanges => changes.stream;
  @override
  Future<Result<AppUser>> reloadProfile() =>
      profile ?? Future.value(Success(currentUser!));
  void switchTo(AppUser? user) {
    currentUser = user;
    changes.add(user);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RevenueCatChannel {
  static const channel = MethodChannel('purchases_flutter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final logins = <String>[];
  final reads = <String>[];
  final transitions = <String>[];
  String? nativeUser;
  late Future<bool> Function(String id, int attempt) login;

  void install() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'setupPurchases':
          return null;
        case 'logIn':
          final user = (call.arguments as Map)['appUserID'] as String;
          logins.add(user);
          transitions.add('login:$user');
          final premium = await login(
            user,
            logins.where((x) => x == user).length,
          );
          nativeUser = user;
          return {
            'customerInfo': _customerJson(premiumActive: premium),
            'created': false,
          };
        case 'logOut':
          transitions.add('logout:$nativeUser');
          nativeUser = null;
          return _customerJson(premiumActive: false);
        case 'isAnonymous':
          return nativeUser == null;
        case 'getAppUserID':
          return nativeUser;
        case 'getCustomerInfo':
          reads.add(nativeUser!);
          return _customerJson(premiumActive: false);
        default:
          fail('Unexpected purchase method ${call.method}');
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Future<void> latePremiumCallback() async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(
          'Purchases-CustomerInfoUpdated',
          _customerJson(premiumActive: true),
        ),
      ),
      (_) {},
    );
  }
}

Future<void> _until(bool Function() ready) async {
  for (var i = 0; i < 25 && !ready(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(ready(), isTrue);
}

ProviderContainer _container({CustomerInfo? info, AppUser? user}) {
  final c = ProviderContainer(
    overrides: [
      customerInfoProvider.overrideWith(
        (ref) => info == null || user == null
            ? const Stream.empty()
            : Stream.value((
                userId: user.id,
                token: ref.read(authSessionIdentityProvider).token,
                info: info,
              )),
      ),
      currentUserProvider.overrideWithValue(user),
    ],
  );
  addTearDown(c.dispose);
  // Providers are lazy: subscribe now so the stream has emitted by _settle().
  c.listen(customerInfoProvider, (_, _) {});
  return c;
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const testMode = bool.fromEnvironment('TEST_MODE');

  Future<ProviderContainer> realBilling(
    _RevenueCatChannel native,
    _BillingAuth auth,
  ) async {
    native.install();
    addTearDown(auth.changes.close);
    final service = PurchaseService();
    addTearDown(service.dispose);
    if (!testMode) await service.configure('fixture');
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        purchaseServiceProvider.overrideWithValue(service),
        myListsProvider.overrideWith(
          (ref) => Stream.value([
            for (var i = 0; i < AppConfig.maxFreeVocabLists; i++)
              VocabularyList(
                id: '$i',
                ownerId: 'b',
                name: 'List $i',
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(isPremiumProvider, (_, _) {});
    await container.read(authStateProvider.future);
    await container.read(myListsProvider.future);
    return container;
  }

  test(
    'premium A cannot grant list quota to B during profile and billing loads',
    () async {
      final user = _user(SubscriptionType.free);
      final pendingLogin = Completer<bool>();
      final profile = Completer<Result<AppUser>>();
      final native = _RevenueCatChannel()
        ..login = (id, _) async => id == 'u' ? true : await pendingLogin.future;
      final auth = _BillingAuth(user);
      final providers = await realBilling(native, auth);
      await _until(() => providers.read(isPremiumProvider));
      final other = user.copyWith(id: 'b');
      auth.profile = profile.future;
      auth.switchTo(other);
      try {
        expect(providers.read(currentUserProvider)?.id, 'b');
        expect(providers.read(isPremiumProvider), isFalse);
        final result = await providers
            .read(listActionsProvider.notifier)
            .createList('Over limit', null);
        expect(result.exceptionOrNull, isA<QuotaExceededException>());
      } finally {
        pendingLogin.complete(false);
        profile.complete(Success(other));
      }
      await _until(
        () => providers.read(customerInfoProvider).valueOrNull?.userId == 'b',
      );
      await native.latePremiumCallback();
      await _until(() => native.reads.isNotEmpty);
      expect(native.reads.single, 'b');
      expect(providers.read(isPremiumProvider), isFalse);
    },
    skip: testMode,
  );

  test(
    'A to B to A waits for a newly associated entitlement and ignores delayed login',
    () async {
      final user = _user(SubscriptionType.free);
      final pendingB = Completer<bool>();
      final nextA = Completer<bool>();
      final native = _RevenueCatChannel()
        ..login = (id, attempt) async => id == 'b'
            ? await pendingB.future
            : (attempt == 1 ? true : await nextA.future);
      final auth = _BillingAuth(user);
      final providers = await realBilling(native, auth);
      await _until(() => providers.read(isPremiumProvider));
      auth.switchTo(user.copyWith(currentStreak: 5));
      await _settle();
      expect(providers.read(isPremiumProvider), isTrue);
      expect(native.logins, ['u']);

      auth.switchTo(user.copyWith(id: 'b'));
      await _until(() => native.logins.contains('b'));
      auth.switchTo(null);
      auth.switchTo(user);
      expect(providers.read(isPremiumProvider), isFalse);
      pendingB.complete(true);
      await _until(() => native.logins.length == 3);
      expect(native.transitions, ['login:u', 'login:b', 'logout:b', 'login:u']);
      expect(providers.read(isPremiumProvider), isFalse);
      nextA.complete(false);
      await _until(
        () => providers.read(customerInfoProvider).valueOrNull?.userId == 'u',
      );
      expect(providers.read(isPremiumProvider), isFalse);
    },
    skip: testMode,
  );

  if (testMode) {
    test(
      'TEST_MODE keeps RevenueCat disabled through account changes',
      () async {
        final user = _user(SubscriptionType.free);
        final native = _RevenueCatChannel();
        final auth = _BillingAuth(user);
        final providers = await realBilling(native, auth);
        auth.switchTo(user.copyWith(id: 'b'));
        await _settle();
        expect(providers.read(isPremiumProvider), isFalse);
        expect(native.logins, isEmpty);
        expect(native.transitions, isEmpty);
      },
    );
  }
  test('no RevenueCat info + free user → not premium', () async {
    final c = _container(user: _user(SubscriptionType.free));
    await _settle();
    expect(c.read(isPremiumProvider), isFalse);
  });

  test(
    'no RevenueCat info + student tier → premium (Supabase-granted)',
    () async {
      final c = _container(user: _user(SubscriptionType.student));
      await _settle();
      expect(c.read(isPremiumProvider), isTrue);
    },
  );

  test(
    'active RevenueCat entitlement → premium even for a free-tier user',
    () async {
      final c = _container(
        info: _customerInfo(premiumActive: true),
        user: _user(SubscriptionType.free),
      );
      await _settle();
      expect(c.read(isPremiumProvider), isTrue);
    },
  );

  test(
    'RevenueCat info without the entitlement falls back to the tier',
    () async {
      final c = _container(
        info: _customerInfo(premiumActive: false),
        user: _user(SubscriptionType.free),
      );
      await _settle();
      expect(c.read(isPremiumProvider), isFalse);
    },
  );

  test('signed out → not premium', () async {
    final c = _container();
    await _settle();
    expect(c.read(isPremiumProvider), isFalse);
  });
}
