import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_experience/src/vendor_money_input.dart';

void main() {
  test('vendor money is exact with two decimals and safe positive bounds', () {
    for (final entry in {
      '1': 100,
      '0.01': 1,
      '12.3': 1230,
      '12.34': 1234,
      ' 0012.34 ': 1234,
      '90071992547409.91': 9007199254740991,
    }.entries) {
      expect(VendorMoneyInput.parse(entry.key), entry.value);
      expect(
        VendorMoneyInput.parse(VendorMoneyInput.format(entry.value)),
        entry.value,
      );
    }
    expect(VendorMoneyInput.parse('0.00', allowZero: true), 0);
    for (final value in [
      '',
      '0',
      '-1',
      '+1',
      '.5',
      '1.',
      '1.001',
      '1,000',
      '1e2',
      'NaN',
      '90071992547409.92',
      '99999999999999999999',
    ]) {
      expect(
        () => VendorMoneyInput.parse(value),
        throwsFormatException,
        reason: value,
      );
    }
  });
  test(
    'catalog and promotion payloads retain country currency and require explicit submission',
    () async {
      final remote = _Remote();
      final controller = VendorOperationsController(
        remote,
        catalogCurrency: 'NGN',
      );
      controller.saveCatalogDraft(
        kind: 'PRODUCT',
        name: 'Handmade soap',
        description: 'Unscented soap bar',
        sku: 'SOAP-001',
        amountMinor: 1234,
      );
      controller.savePromotionDraft(
        title: 'Weekend offer',
        budgetMinor: 5678,
        durationDays: 7,
      );
      expect(controller.state.catalogDraft!.currency, 'NGN');
      expect(controller.state.promotionDraft!.currency, 'NGN');
      expect(remote.catalogPayload, isNull);
      expect(remote.promotionPayload, isNull);
      await controller.publishCatalogDraft();
      await controller.publishPromotionDraft();
      expect(remote.catalogPayload!['price'], {
        'amount_minor': 1234,
        'currency': 'NGN',
      });
      expect(remote.promotionPayload!['budget'], {
        'amount_minor': 5678,
        'currency': 'NGN',
      });
      expect(
        () => controller.savePromotionDraft(
          title: 'Too large',
          budgetMinor: 9007199254740992,
          durationDays: 7,
        ),
        throwsFormatException,
      );
      expect(
        () => controller.saveCatalogDraft(
          kind: 'PRODUCT',
          name: 'Too large',
          amountMinor: 9007199254740992,
        ),
        throwsFormatException,
      );
      expect(
        () => VendorOperationsController(remote, catalogCurrency: 'JPY'),
        throwsFormatException,
      );
      expect(VendorOperationsController(remote).catalogCurrency, 'INR');
    },
  );
  testWidgets(
    'editing a selected listing converts major units and retains its currency',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _Remote()
        ..item = const VendorCatalogItem(
          id: 'existing-item',
          revision: 3,
          kind: 'PRODUCT',
          name: 'Saved soap',
          description: 'Unscented soap bar',
          sku: 'SOAP-OLD',
          price: CatalogMoney(amountMinor: 1234, currency: 'INR'),
          stock: 4,
          approvalStatus: 'APPROVED',
          active: true,
          schedules: [],
          allowedActions: {'EDIT'},
        );
      final controller = VendorOperationsController(
        remote,
        catalogCurrency: 'NGN',
      );
      await controller.loadAll();
      await tester.pumpWidget(_view(controller, 'catalog'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit listing'));
      await tester.tap(find.text('Edit listing'));
      await tester.pumpAndSettle();
      final price = find.byKey(const ValueKey('vendor-catalog-edit-price'));
      expect(tester.widget<TextFormField>(price).initialValue, '12.34');
      expect(find.text('Price (INR)'), findsOneWidget);
      await tester.enterText(price, '12.35');
      await tester.tap(find.byKey(const ValueKey('vendor-save-catalog-edit')));
      await tester.pumpAndSettle();
      expect(remote.catalogPayload!['price'], {
        'amount_minor': 1235,
        'currency': 'INR',
      });
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'promotion budget guidance wraps at compact phone width and large text',
    (tester) async {
      const guidance = 'Enter a planning amount with up to two decimal places.';
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final controller = VendorOperationsController(_Remote());
      addTearDown(controller.dispose);
      await controller.loadAll();

      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpWidget(_view(controller, 'promotions'));
        await tester.pumpAndSettle();
        final helper = find.text(guidance);
        await tester.ensureVisible(helper);
        await tester.pumpAndSettle();

        expect(
          MediaQuery.textScalerOf(tester.element(helper)).scale(10),
          10 * scale,
        );
        final paragraph = tester.renderObject<RenderParagraph>(helper);
        expect(paragraph.didExceedMaxLines, isFalse, reason: 'Scale $scale');
        final lines = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: guidance.length),
        );
        expect(lines.last.top, greaterThan(lines.first.top));
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'fresh drafts are empty, money saves exactly, and reopening retains drafts',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _Remote();
      final controller = VendorOperationsController(
        remote,
        catalogCurrency: 'NGN',
      );
      await controller.loadAll();
      await tester.pumpWidget(_view(controller, 'catalog'));
      await tester.pumpAndSettle();
      for (final key in [
        'vendor-catalog-name',
        'vendor-catalog-description',
        'vendor-catalog-sku',
        'vendor-catalog-price',
      ]) {
        expect(_field(tester, key).controller!.text, isEmpty);
      }
      expect(find.text('Price (NGN)'), findsOneWidget);
      for (final e in {
        'vendor-catalog-name': 'Handmade soap',
        'vendor-catalog-description': 'Unscented soap bar',
        'vendor-catalog-sku': 'SOAP-001',
        'vendor-catalog-price': '12.34',
      }.entries) {
        await tester.enterText(find.byKey(ValueKey(e.key)), e.value);
      }
      await tester.tap(find.widgetWithText(OutlinedButton, 'Save draft'));
      await tester.pumpAndSettle();
      expect(controller.state.catalogDraft!.amountMinor, 1234);
      expect(remote.catalogPayload, isNull);
      await tester.pumpWidget(_view(controller, 'promotions'));
      await tester.pumpAndSettle();
      expect(
        _field(tester, 'vendor-promotion-title').controller!.text,
        isEmpty,
      );
      expect(
        _field(tester, 'vendor-promotion-budget').controller!.text,
        isEmpty,
      );
      expect(find.text('Proposed budget (NGN)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-title')),
        'Weekend offer',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-budget')),
        '56.78',
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Prepare draft'));
      await tester.pumpAndSettle();
      expect(controller.state.promotionDraft!.budgetMinor, 5678);
      expect(remote.promotionPayload, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_view(controller, 'catalog'));
      await tester.pumpAndSettle();
      expect(
        _field(tester, 'vendor-catalog-name').controller!.text,
        'Handmade soap',
      );
      expect(_field(tester, 'vendor-catalog-price').controller!.text, '12.34');
      await tester.pumpWidget(_view(controller, 'promotions'));
      await tester.pumpAndSettle();
      expect(
        _field(tester, 'vendor-promotion-title').controller!.text,
        'Weekend offer',
      );
      expect(
        _field(tester, 'vendor-promotion-budget').controller!.text,
        '56.78',
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}

TextField _field(WidgetTester tester, String key) {
  final target = find.byKey(ValueKey(key));
  final field = find.descendant(of: target, matching: find.byType(TextField));
  return tester.widget<TextField>(
    field.evaluate().isEmpty ? target : field.first,
  );
}

Widget _view(VendorOperationsController controller, String destination) =>
    MaterialApp(
      home: Scaffold(
        body: VendorOperationsView(
          controller: controller,
          destination: RoleDestination(
            id: destination,
            label: destination,
            icon: Icons.store,
            capability: RoleCapability.vendorCatalog,
          ),
        ),
      ),
    );

final class _Remote implements VendorOperationsRemote {
  Map<String, Object?>? catalogPayload, promotionPayload;
  VendorCatalogItem? item;
  @override
  Future<VendorApplication> application() async => const VendorApplication(
    id: 'vendor-test',
    revision: 1,
    status: 'APPROVED',
    businessName: 'Test vendor',
    documents: [],
    zoneCount: 1,
    bankStatus: 'VERIFIED',
    verified: true,
    allowedActions: {},
  );
  @override
  Future<Map<String, Object?>> dashboard() async => {};
  @override
  Future<List<VendorCatalogItem>> catalog() async => [?item];
  @override
  Future<List<VendorWorkItem>> work() async => [];
  @override
  Future<VendorCatalogItem> createCatalog(Map<String, Object?> value) async {
    catalogPayload = value;
    return VendorCatalogItem(
      id: 'test-item',
      revision: 1,
      kind: value['kind']! as String,
      name: value['name']! as String,
      sku: value['sku']! as String,
      schedules: const [],
      price: CatalogMoney.fromJson(value['price']),
      stock: 0,
      approvalStatus: 'PENDING',
      active: false,
      allowedActions: const {},
    );
  }

  @override
  Future<VendorCatalogItem> updateCatalog(
    VendorCatalogItem previous,
    Map<String, Object?> value,
  ) async {
    catalogPayload = value;
    return VendorCatalogItem(
      id: previous.id,
      revision: previous.revision + 1,
      kind: value['kind']! as String,
      name: value['name']! as String,
      description: value['description']! as String,
      sku: value['sku']! as String,
      price: CatalogMoney.fromJson(value['price']),
      stock: previous.stock,
      approvalStatus: previous.approvalStatus,
      active: previous.active,
      schedules: previous.schedules,
      allowedActions: previous.allowedActions,
    );
  }

  @override
  Future<void> createPromotion(Map<String, Object?> value) async {
    promotionPayload = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
