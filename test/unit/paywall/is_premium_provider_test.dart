import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:ponderin/core/config/app_config.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/data/sync/push_sync.dart';
import 'package:ponderin/data/sync/study_day_sync.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/repositories/auth_repository.dart';
import 'package:ponderin/domain/repositories/vocabulary_repository.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/providers/quiz/study_day_sync_provider.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/services/purchases/purchase_service.dart';
import '../../helpers/local_owner.dart';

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
  final offerings = <String>[];
  final restores = <String>[];
  final transitions = <String>[];
  String? nativeUser;
  late Future<bool> Function(String id, int attempt) login;
  FutureOr<bool> Function(String id)? customerInfo;
  FutureOr<void> Function()? checkUser;
  FutureOr<void> Function(String id)? loadOfferings;
  bool restoredPremium = false;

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
          await checkUser?.call();
          return nativeUser;
        case 'getCustomerInfo':
          final user = nativeUser!;
          reads.add(user);
          return _customerJson(
            premiumActive: await customerInfo?.call(user) ?? false,
          );
        case 'getOfferings':
          final user = nativeUser!;
          offerings.add(user);
          await loadOfferings?.call(user);
          return {
            'all': <String, Object>{},
            'current': {
              'identifier': 'fixture',
              'serverDescription': 'Fixture',
              'metadata': <String, Object>{},
              'availablePackages': <Object>[],
            },
          };
        case 'restorePurchases':
          restores.add(nativeUser!);
          return _customerJson(premiumActive: restoredPremium);
        default:
          fail('Unexpected purchase method ${call.method}');
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Future<void> customerInfoCallback({bool premiumActive = true}) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(
          'Purchases-CustomerInfoUpdated',
          _customerJson(premiumActive: premiumActive),
        ),
      ),
      (_) {},
    );
  }
}

class _Push implements PushSync {
  @override
  Future<int> pushAll() async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StudyDays implements StudyDaySync {
  @override
  Future<void> pushPending(String userId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BillingLists implements VocabularyRepository {
  @override
  Future<Result<VocabularyList>> createList({
    required String name,
    String? description,
    String langA = 'fr',
    String langB = 'ko',
  }) async => Success(
    VocabularyList(
      id: 'new-list',
      ownerId: 'u',
      name: name,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoStarterSeeder implements StarterSeeder {
  @override
  Future<void> ensureSeededForPair(String source, String target) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
      // These tests cover the account code (V2): accounts on.
      accountsEnabledProvider.overrideWithValue(true),
      // The local owner follows the account, as for an adopted profile.
      localOwnerIdProvider.overrideWith(
        (ref) => ref.watch(currentUserProvider)?.id,
      ),
      customerInfoProvider.overrideWith(
        (ref) => info == null || user == null
            ? const Stream.empty()
            : Stream.value((
                userId: user.id,
                token: ref.read(authSessionIdentityProvider).token,
                info: info,
              )),
      ),
      ...signedInAs(user),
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
    _BillingAuth auth, {
    List<Override> overrides = const [],
  }) async {
    native.install();
    addTearDown(auth.changes.close);
    final service = PurchaseService();
    addTearDown(service.dispose);
    if (!testMode) await service.configure('fixture');
    final container = ProviderContainer(
      overrides: [
        // These tests cover the account code (V2): accounts on.
        accountsEnabledProvider.overrideWithValue(true),
        // The local owner follows the account, as for an adopted profile.
        localOwnerIdProvider.overrideWith(
          (ref) => ref.watch(currentUserProvider)?.id,
        ),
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
        ...overrides,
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
      await native.customerInfoCallback();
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

  test(
    'reconnect retries a rejected login once for concurrent purchase requests',
    () async {
      final network = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(network.close);
      final retry = Completer<bool>();
      final native = _RevenueCatChannel()
        ..restoredPremium = true
        ..login = (_, attempt) async {
          if (attempt == 1) throw PlatformException(code: 'NETWORK_ERROR');
          return retry.future;
        };
      final user = _user(SubscriptionType.free);
      final auth = _BillingAuth(user);
      final providers = await realBilling(
        native,
        auth,
        overrides: [
          // These tests cover the account code (V2): accounts on.
          accountsEnabledProvider.overrideWithValue(true),
          // The local owner follows the account, as for an adopted profile.
          localOwnerIdProvider.overrideWith(
            (ref) => ref.watch(currentUserProvider)?.id,
          ),
          connectivityStreamProvider.overrideWith((ref) => network.stream),
          outboundMutationsProvider.overrideWith((ref) => const Stream.empty()),
          syncOnLoginProvider.overrideWith((ref) async {}),
          pushSyncProvider.overrideWithValue(_Push()),
          studyDaySyncProvider.overrideWithValue(_StudyDays()),
          vocabularyRepositoryProvider.overrideWithValue(_BillingLists()),
          starterSeederProvider.overrideWithValue(_NoStarterSeeder()),
        ],
      );
      providers.listen(pushOnReconnectProvider, (_, _) {});
      network.add([ConnectivityResult.none]);
      await _until(() => providers.read(connectivityStreamProvider).hasValue);
      await _settle();
      expect(native.logins, ['u']);
      expect(providers.read(isPremiumProvider), isFalse);
      final identity = providers.read(authSessionIdentityProvider);
      final token = identity.token;
      final lists = providers.read(listActionsProvider.notifier);
      expect(
        (await lists.createList('At quota', null)).exceptionOrNull,
        isA<QuotaExceededException>(),
      );

      network.add([ConnectivityResult.wifi]);
      await _until(() => native.logins.length == 2);
      final service = providers.read(purchaseServiceProvider);
      final offers = service.getOfferings();
      final restore = service.restorePurchases();
      auth.switchTo(user.copyWith(currentStreak: 6));
      await _settle();
      expect(native.logins, ['u', 'u']);
      expect(native.offerings, isEmpty);
      expect(native.restores, isEmpty);
      try {
        retry.complete(true);
        expect((await offers).current?.identifier, 'fixture');
        expect(PurchaseService.hasPremium(await restore), isTrue);
        await _until(() => providers.read(isPremiumProvider));
        expect(
          (await lists.createList('Recovered access', null)).valueOrNull?.id,
          'new-list',
        );
        expect(identity.token, same(token));
        expect(native.logins, ['u', 'u']);
        expect(native.offerings, ['u']);
        expect(native.restores, ['u']);
      } finally {
        if (!retry.isCompleted) retry.complete(false);
      }
    },
    skip: testMode,
  );

  test(
    'an explicit restore can recover a failed association without a network event',
    () async {
      final native = _RevenueCatChannel()
        ..restoredPremium = true
        ..login = (_, attempt) async {
          if (attempt == 1) throw PlatformException(code: 'NETWORK_ERROR');
          return true;
        };
      final providers = await realBilling(
        native,
        _BillingAuth(_user(SubscriptionType.free)),
      );
      await _settle();
      expect(native.logins, ['u']);
      expect(providers.read(isPremiumProvider), isFalse);
      final restored = await providers
          .read(purchaseNotifierProvider.notifier)
          .restore();
      expect(restored, isNotNull);
      expect(PurchaseService.hasPremium(restored!), isTrue);
      expect(native.restores, ['u']);
      expect(native.logins, ['u', 'u']);
    },
    skip: testMode,
  );

  test(
    'offers retain a customer update and a reread callback does not loop',
    () async {
      final offersReply = Completer<void>();
      final native = _RevenueCatChannel()
        ..login = ((_, _) async => false)
        ..loadOfferings = (_) => offersReply.future;
      native.customerInfo = (_) async {
        // Some SDK reads also emit customerInfo updates while answering.
        await native.customerInfoCallback();
        return true;
      };
      final providers = await realBilling(
        native,
        _BillingAuth(_user(SubscriptionType.free)),
      );
      await _until(
        () => providers.read(customerInfoProvider).valueOrNull != null,
      );
      final offers = providers.read(purchaseServiceProvider).getOfferings();
      await _until(() => native.offerings.isNotEmpty);
      await native.customerInfoCallback();
      await native.customerInfoCallback();
      expect(native.reads, isEmpty);
      expect(providers.read(isPremiumProvider), isFalse);
      offersReply.complete();
      expect((await offers).current?.identifier, 'fixture');
      await _until(() => providers.read(isPremiumProvider));
      await _settle();
      await native.customerInfoCallback();
      await _settle();
      expect(native.reads, ['u']);
    },
    skip: testMode,
  );

  for (final initialPremium in [false, true]) {
    test('a distinct callback during final account verification '
        '${initialPremium ? 'revokes' : 'grants'} premium access', () async {
      final checking = Completer<void>();
      final confirm = Completer<void>();
      final native = _RevenueCatChannel()
        ..login = (_, _) async => initialPremium;
      native.customerInfo = (_) =>
          native.reads.length == 1 ? initialPremium : !initialPremium;
      native.checkUser = () async {
        if (native.reads.length == 1 && !checking.isCompleted) {
          checking.complete();
          await confirm.future;
        }
      };
      final providers = await realBilling(
        native,
        _BillingAuth(_user(SubscriptionType.free)),
      );
      await _until(
        () => providers.read(customerInfoProvider).valueOrNull != null,
      );
      expect(providers.read(isPremiumProvider), initialPremium);

      try {
        await native.customerInfoCallback(premiumActive: !initialPremium);
        await checking.future.timeout(const Duration(seconds: 2));
        // The old read has returned, but its account check is still pending.
        await native.customerInfoCallback(premiumActive: !initialPremium);
        await native.customerInfoCallback(premiumActive: !initialPremium);
        await native.customerInfoCallback(premiumActive: initialPremium);
        expect(native.reads, ['u']);
        expect(providers.read(isPremiumProvider), initialPremium);
      } finally {
        confirm.complete();
      }

      await _until(() => providers.read(isPremiumProvider) != initialPremium);
      await native.customerInfoCallback(premiumActive: !initialPremium);
      await _settle();
      expect(native.reads, ['u', 'u']);
      expect(providers.read(isPremiumProvider), !initialPremium);
    }, skip: testMode);
  }

  test(
    'a pending update cannot refresh a later session of the same account',
    () async {
      final offersReply = Completer<void>();
      final native = _RevenueCatChannel()
        ..login = ((_, _) async => false)
        ..loadOfferings = (_) => offersReply.future;
      native.customerInfo = (_) => true;
      final user = _user(SubscriptionType.free);
      final auth = _BillingAuth(user);
      final providers = await realBilling(native, auth);
      await _until(
        () => providers.read(customerInfoProvider).valueOrNull != null,
      );
      final service = providers.read(purchaseServiceProvider);
      final offers = expectLater(
        service.getOfferings(),
        throwsA(isA<StateError>()),
      );
      await _until(() => native.offerings.isNotEmpty);
      await native.customerInfoCallback();
      auth.switchTo(user.copyWith(id: 'b'));
      auth.switchTo(user);
      offersReply.complete();
      await offers;
      await _until(
        () =>
            native.logins.length == 2 &&
            providers.read(customerInfoProvider).valueOrNull != null,
      );
      expect(native.logins, ['u', 'u']);
      expect(native.reads, isEmpty);
      expect(providers.read(isPremiumProvider), isFalse);
      await native.customerInfoCallback();
      await _until(() => providers.read(isPremiumProvider));
      expect(native.reads, ['u']);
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

  // V1 has no subscription (V1-06): the free-plan caps apply only with
  // accounts, to a learner without premium access.
  for (final (accounts, premium, limited) in [
    (false, false, false),
    (false, true, false),
    (true, false, true),
    (true, true, false),
  ]) {
    test('commercial caps: accounts $accounts, premium $premium → '
        '$limited', () {
      final c = ProviderContainer(
        overrides: [
          accountsEnabledProvider.overrideWithValue(accounts),
          isPremiumProvider.overrideWithValue(premium),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(commercialLimitsProvider), limited);
    });
  }
}
