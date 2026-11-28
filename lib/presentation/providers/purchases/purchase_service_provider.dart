import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/purchases/purchase_service.dart';

final purchaseServiceProvider = Provider<PurchaseService>(
  (_) => PurchaseService.instance,
);
