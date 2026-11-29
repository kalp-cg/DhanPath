import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Unlocks Pro without a purchase, for demo builds only:
/// flutter run --dart-define=DHANPATH_UNLOCK_PRO=true
const bool kUnlockPro = bool.fromEnvironment('DHANPATH_UNLOCK_PRO');

bool grantsProEntitlement(String productId, PurchaseStatus status) {
  return productId == ProPurchaseService.productId &&
      (status == PurchaseStatus.purchased || status == PurchaseStatus.restored);
}

class ProPurchaseService extends ChangeNotifier {
  ProPurchaseService._();

  static final ProPurchaseService instance = ProPurchaseService._();
  static const productId = 'dhanpath_pro_lifetime';
  static const _entitlementKey = 'dhanpath_pro_lifetime_entitled';

  final InAppPurchase _store = InAppPurchase.instance;
  Future<void>? _initialization;
  bool _restorePending = false;
  bool _restoreEventReceived = false;

  ProductDetails? product;
  bool isAvailable = false;
  bool isLoading = true;
  bool isPro = false;
  bool isProcessingPurchase = false;
  String? message;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _store.purchaseStream.listen(
      _handlePurchaseUpdates,
      onError: (Object error) {
        message = 'Google Play purchase updates failed: $error';
        isProcessingPurchase = false;
        notifyListeners();
      },
    );

    try {
      final preferences = await SharedPreferences.getInstance();
      isPro = preferences.getBool(_entitlementKey) ?? false;
      isAvailable = await _store.isAvailable();
      if (isAvailable) {
        final response = await _store.queryProductDetails({productId});
        product = response.productDetails
            .where((item) => item.id == productId)
            .firstOrNull;
        if (product == null) {
          message =
              response.error?.message ??
              'DhanPath Pro is not available in the store yet.';
        }
      } else {
        message = 'The app store is unavailable on this device.';
      }
    } catch (error) {
      message = 'Could not load store details: $error';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> buyPro() async {
    final storeProduct = product;
    if (!isAvailable || storeProduct == null || isProcessingPurchase) {
      message ??= 'DhanPath Pro is not available in the store yet.';
      notifyListeners();
      return;
    }

    isProcessingPurchase = true;
    message = null;
    notifyListeners();
    try {
      final started = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: storeProduct),
      );
      if (!started) {
        isProcessingPurchase = false;
        message = 'The store could not start the purchase. Please try again.';
        notifyListeners();
      }
    } catch (error) {
      isProcessingPurchase = false;
      message = 'Purchase could not start: $error';
      notifyListeners();
    }
  }

  Future<void> restorePurchases() async {
    if (!isAvailable || isProcessingPurchase) {
      message = 'The app store is unavailable. Try again when connected.';
      notifyListeners();
      return;
    }

    isProcessingPurchase = true;
    _restorePending = true;
    _restoreEventReceived = false;
    message = null;
    notifyListeners();
    try {
      await _store.restorePurchases();
      isProcessingPurchase = false;
      if (!_restoreEventReceived) {
        _restorePending = false;
        message =
            'The store did not return a restore result. Please try again.';
      }
      notifyListeners();
    } catch (error) {
      isProcessingPurchase = false;
      _restorePending = false;
      message = 'Could not restore purchases: $error';
      notifyListeners();
    }
  }

  void _handlePurchaseUpdates(List<PurchaseDetails> purchases) {
    if (_restorePending) _restoreEventReceived = true;
    unawaited(_processPurchaseUpdates(purchases));
  }

  Future<void> _processPurchaseUpdates(List<PurchaseDetails> purchases) async {
    if (_restorePending) {
      _restorePending = false;
      final hasRestoredPro = purchases.any(
        (purchase) => grantsProEntitlement(purchase.productID, purchase.status),
      );
      if (!hasRestoredPro) {
        isPro = false;
        message = 'No DhanPath Pro purchase was found for this store account.';
        try {
          final preferences = await SharedPreferences.getInstance();
          await preferences.setBool(_entitlementKey, false);
        } catch (error) {
          debugPrint('Could not clear DhanPath Pro entitlement: $error');
        }
      }
    }

    for (final purchase in purchases) {
      if (grantsProEntitlement(purchase.productID, purchase.status)) {
        // This offline-first app stores the store response locally. It does not
        // perform server-side receipt verification, so a modified client could
        // tamper with this entitlement.
        isPro = true;
        message = purchase.status == PurchaseStatus.restored
            ? 'DhanPath Pro access restored.'
            : 'DhanPath Pro is active.';
        try {
          final preferences = await SharedPreferences.getInstance();
          await preferences.setBool(_entitlementKey, true);
        } catch (error) {
          debugPrint('Could not save DhanPath Pro entitlement: $error');
        }
      } else if (purchase.status == PurchaseStatus.pending) {
        isProcessingPurchase = true;
        message = 'Your purchase is pending store confirmation.';
      } else if (purchase.status == PurchaseStatus.error) {
        isProcessingPurchase = false;
        message = purchase.error?.message ?? 'The purchase did not complete.';
      } else if (purchase.status == PurchaseStatus.canceled) {
        isProcessingPurchase = false;
        message = 'Purchase canceled.';
      }

      if (purchase.status != PurchaseStatus.pending) {
        isProcessingPurchase = false;
      }

      if (purchase.pendingCompletePurchase) {
        try {
          await _store.completePurchase(purchase);
        } catch (error) {
          message = 'The store could not finish the purchase: $error';
        }
      }
    }
    notifyListeners();
  }
}
