import 'dart:async';

import 'package:purchases_flutter/purchases_flutter.dart';

typedef SessionCustomerInfo = ({
  String userId,
  Object token,
  CustomerInfo info,
});
typedef _PurchaseSession = ({
  String? userId,
  Object token,
  bool Function() isCurrent,
});

class PurchaseService {
  PurchaseService();
  static final instance = PurchaseService();

  static const _premiumEntitlement = 'premium';

  final _updates = StreamController<SessionCustomerInfo?>.broadcast(sync: true);
  SessionCustomerInfo? _info;
  _PurchaseSession? _session;
  _PurchaseSession? _nativeSession;
  Future<void> _nativeWork = Future.value();
  bool _configured = false;
  bool _busy = false;
  bool _refreshQueued = false;

  Stream<SessionCustomerInfo?> get customerInfoStream => Stream.multi((sink) {
    sink.addSync(_info);
    final subscription = _updates.stream.listen(sink.addSync);
    sink.onCancel = subscription.cancel;
  });

  Future<void> configure(String apiKey) async {
    await Purchases.configure(PurchasesConfiguration(apiKey));
    _configured = true;
    Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdated);
    if (_session case final session?) await _activate(session);
  }

  Future<void> dispose() async {
    if (_configured) {
      Purchases.removeCustomerInfoUpdateListener(_onCustomerInfoUpdated);
    }
    _configured = false;
    _session = null;
    await _updates.close();
  }

  void setSession(
    String? userId,
    Object token, {
    required bool Function() isCurrent,
  }) {
    if (_session?.userId == userId && identical(_session?.token, token)) return;
    final session = (userId: userId, token: token, isCurrent: isCurrent);
    _session = session;
    _info = null;
    _updates.add(null);
    if (_configured) unawaited(_activate(session));
  }

  bool _owns(_PurchaseSession session) =>
      _session == session && session.isCurrent();

  Future<void> _activate(_PurchaseSession session) async {
    try {
      await _serial(() async {
        final userId = session.userId;
        if (userId == null) {
          _nativeSession = null;
          if (!await Purchases.isAnonymous) await Purchases.logOut();
          return;
        }
        if (!_owns(session)) return;
        _nativeSession = null;
        final result = await Purchases.logIn(userId);
        if (!_owns(session) || await Purchases.appUserID != userId) return;
        if (!_owns(session)) return;
        _nativeSession = session;
        _publish(session, result.customerInfo);
      });
    } catch (_) {
      // A failed association leaves entitlements unavailable for the session.
    }
  }

  void _publish(_PurchaseSession session, CustomerInfo info) {
    if (!_owns(session) || _nativeSession != session) return;
    _info = (userId: session.userId!, token: session.token, info: info);
    _updates.add(_info);
  }

  void _onCustomerInfoUpdated(CustomerInfo _) {
    // The callback can replay an old account's info without naming the active
    // App User ID. Use it only as a request to reread the confirmed SDK user.
    if (_busy ||
        _refreshQueued ||
        _nativeSession == null ||
        _session != _nativeSession) {
      return;
    }
    _refreshQueued = true;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      await _withSession(Purchases.getCustomerInfo, publishInfo: true);
    } catch (_) {
      // The existing snapshot still belongs to the same confirmed session.
    } finally {
      _refreshQueued = false;
    }
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _nativeWork.then((_) async {
      _busy = true;
      try {
        return await action();
      } finally {
        _busy = false;
      }
    });
    _nativeWork = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<T> _withSession<T>(
    Future<T> Function() action, {
    bool publishInfo = false,
  }) async {
    final session = _session;
    if (!_configured || session == null || session.userId == null) {
      throw StateError('No purchase session');
    }
    return _serial(() async {
      bool stillCurrent() => _nativeSession == session && _owns(session);
      if (!stillCurrent() ||
          await Purchases.appUserID != session.userId ||
          !stillCurrent()) {
        throw StateError('Purchase session changed');
      }
      final result = await action();
      if (!stillCurrent() ||
          await Purchases.appUserID != session.userId ||
          !stillCurrent()) {
        throw StateError('Purchase session changed');
      }
      if (publishInfo && result is CustomerInfo) _publish(session, result);
      return result;
    });
  }

  Future<Offerings> getOfferings() => _withSession(Purchases.getOfferings);

  Future<CustomerInfo> purchasePackage(Package package) =>
      _withSession(() => Purchases.purchasePackage(package), publishInfo: true);

  Future<CustomerInfo> restorePurchases() =>
      _withSession(Purchases.restorePurchases, publishInfo: true);

  static bool hasPremium(CustomerInfo info) =>
      info.entitlements.active.containsKey(_premiumEntitlement);
}
