import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

import 'save.dart';

/// Product ids. Create the same ids in App Store Connect and Google Play Console.
class Pid {
  static const noAds = 'zahma_noads'; // one-time (non-consumable)
  static const vipWeek = 'zahma_vip_weekly'; // auto-renewing subscription
  static const vipMonth = 'zahma_vip_monthly'; // auto-renewing subscription
  static const all = {vipWeek, vipMonth}; // noAds returns with ads in a later update
}

class Iap {
  static final i = Iap._();
  Iap._();

  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  bool available = false;
  final products = <String, ProductDetails>{};

  /// Called when a purchase or restore goes through.
  void Function(String id, bool restored)? onGranted;
  void Function(String message)? onMessage;

  Future<void> init() async {
    try {
      _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      available = await _iap.isAvailable();
      if (!available) return;
      final r = await _iap.queryProductDetails(Pid.all);
      for (final p in r.productDetails) {
        products[p.id] = p;
      }
      // A renewed subscription: ask the store what is still active (no sign-in window, no message).
      if (Save.i.vipUntil > 0 && !Save.i.vip) await restore();
    } catch (_) {
      available = false;
    }
  }

  /// Price as the store shows it in the player's currency, or [fallback].
  String price(String id, String fallback) => products[id]?.price ?? fallback;

  bool has(String id) => products.containsKey(id);

  Future<void> buy(String id) async {
    final p = products[id];
    if (p == null) {
      onMessage?.call('المتجر مو جاهز الحين، جرّب بعد شوي');
      return;
    }
    final param = PurchaseParam(productDetails: p);
    try {
      await _iap.buyNonConsumable(purchaseParam: param);
    } catch (_) {
      onMessage?.call('ما تمت عملية الشراء');
    }
  }

  Future<void> restore() async {
    try {
      await _iap.restorePurchases();
    } catch (_) {}
  }

  void _onPurchases(List<PurchaseDetails> list) {
    for (final d in list) {
      if (d.status == PurchaseStatus.purchased || d.status == PurchaseStatus.restored) {
        onGranted?.call(d.productID, d.status == PurchaseStatus.restored);
      } else if (d.status == PurchaseStatus.error) {
        onMessage?.call('ما تمت عملية الشراء');
      }
      if (d.pendingCompletePurchase) {
        _iap.completePurchase(d);
      }
    }
  }
}
