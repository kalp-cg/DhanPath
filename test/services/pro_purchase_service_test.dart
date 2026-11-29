import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:dhanpath/services/pro_purchase_service.dart';

void main() {
  group('pro purchase entitlement', () {
    test('grants only a completed lifetime product purchase', () {
      expect(
        grantsProEntitlement(
          ProPurchaseService.productId,
          PurchaseStatus.purchased,
        ),
        isTrue,
      );
      expect(
        grantsProEntitlement(
          ProPurchaseService.productId,
          PurchaseStatus.restored,
        ),
        isTrue,
      );
    });

    test(
      'does not grant pending, canceled, failed, or unrelated purchases',
      () {
        expect(
          grantsProEntitlement(
            ProPurchaseService.productId,
            PurchaseStatus.pending,
          ),
          isFalse,
        );
        expect(
          grantsProEntitlement(
            ProPurchaseService.productId,
            PurchaseStatus.error,
          ),
          isFalse,
        );
        expect(
          grantsProEntitlement('another_product', PurchaseStatus.purchased),
          isFalse,
        );
      },
    );
  });
}
