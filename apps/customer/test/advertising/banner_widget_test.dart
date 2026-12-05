import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/advertising/admission.dart';
import 'package:planext4u_customer/advertising/customer_banner.dart';
import 'admission_test.dart' show FakeSdk, placement;

void main() {
  testWidgets(
    'unconfigured ad slot adds no empty campaign or reward controls',
    (tester) async {
      final sdk = FakeSdk();
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => false,
        hasAnalyticsConsent: () => false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CustomerHomeAdvertisement(controller: c)),
        ),
      );
      expect(find.text('Advertisement'), findsNothing);
      expect(find.textContaining('points'), findsNothing);
      expect(sdk.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  testWidgets(
    'current advertisement is labeled and disposed at policy expiry',
    (tester) async {
      final sdk = FakeSdk()..privacyRequired = true;
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      await c.update(placement(), width: 320);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CustomerHomeAdvertisement(controller: c)),
        ),
      );
      expect(find.text('Advertisement'), findsOneWidget);
      expect(find.text('Advertising privacy choices'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
      expect(c.banner, isNull);
      expect(sdk.banners.single.disposals, 1);
      expect(find.text('Advertisement'), findsNothing);
      final loads = sdk.calls.where((v) => v.startsWith('load:')).length;
      await tester.tap(find.text('Advertising privacy choices'));
      await tester.pumpAndSettle();
      expect(sdk.calls.last, 'privacyForm');
      expect(sdk.calls.where((v) => v.startsWith('load:')).length, loads);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}
