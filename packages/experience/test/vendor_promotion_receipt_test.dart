import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'promotion API retains actual server draft reference and status',
    () async {
      final transport = _Transport();
      final api = VendorOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: _Auth(),
        ),
      );
      final receipt = await api.savePromotionReceipt({
        'title': 'Weekend offer',
        'kind': 'DISCOUNT',
        'budget': {'amount_minor': 1234, 'currency': 'NGN'},
        'starts_at': '2030-01-01T00:00:00Z',
        'ends_at': '2030-01-08T00:00:00Z',
      });
      expect(receipt.id, 'server-draft-001');
      expect(receipt.status, 'DRAFT');
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.url.path, '/v1/vendor/promotions');
    },
  );
  test(
    'legacy void remote is honest without inventing a saved reference',
    () async {
      final remote = _Legacy();
      final c = VendorOperationsController(remote);
      addTearDown(c.dispose);
      c.savePromotionDraft(
        title: 'Weekend offer',
        budgetMinor: 1234,
        durationDays: 7,
      );
      await c.publishPromotionDraft();
      expect(remote.calls, 1);
      expect(c.state.message, 'Promotion draft saved.');
      expect(c.state.promotionReceipt, isNull);
      expect(c.state.message, isNot(contains('review')));
    },
  );
  testWidgets(
    'vendor explicitly prepares then saves a DRAFT and sees actual reference',
    (tester) async {
      final remote = _Remote();
      final c = VendorOperationsController(remote, catalogCurrency: 'NGN');
      addTearDown(c.dispose);
      await c.loadAll();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VendorOperationsView(
              controller: c,
              destination: const RoleDestination(
                id: 'promotions',
                label: 'Promotions',
                icon: Icons.campaign,
                capability: RoleCapability.vendorCatalog,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Proposed budget (NGN)'), findsOneWidget);
      expect(find.text('Submit for review'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-title')),
        'Weekend offer',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-budget')),
        '12.34',
      );
      await tester.ensureVisible(find.text('Prepare draft'));
      await tester.tap(find.text('Prepare draft'));
      await tester.pumpAndSettle();
      expect(remote.calls, 0);
      expect(c.state.promotionDraft!.budgetMinor, 1234);
      await tester.ensureVisible(
        find.byKey(const ValueKey('vendor-publish-promotion')),
      );
      await tester.tap(find.byKey(const ValueKey('vendor-publish-promotion')));
      await tester.pumpAndSettle();
      expect(remote.calls, 1);
      expect(c.state.promotionReceipt!.id, 'server-draft-001');
      expect(c.state.promotionReceipt!.status, 'DRAFT');
      expect(c.state.message, 'Promotion draft saved.');
      await tester.ensureVisible(
        find.byKey(const ValueKey('vendor-promotion-saved-reference')),
      );
      expect(find.text('server-draft-001'), findsOneWidget);
      expect(find.text('Draft saved'), findsWidgets);
      expect(find.text('Draft'), findsOneWidget);
      c.savePromotionDraft(
        title: 'New draft',
        budgetMinor: 100,
        durationDays: 7,
      );
      await tester.pumpAndSettle();
      expect(c.state.promotionReceipt, isNull);
      expect(find.text('server-draft-001'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Tamil promotion editor validates and saves at 320 pixels and 200 percent',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _Remote();
      final controller = VendorOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.loadAll();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ta'),
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: VendorOperationsView(
              controller: controller,
              destination: const RoleDestination(
                id: 'promotions',
                label: 'Promotions',
                icon: Icons.campaign,
                capability: RoleCapability.vendorPromotions,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('விளம்பரச் சலுகைத் திருத்தி'), findsOneWidget);
      expect(find.text('பிரச்சாரத் தலைப்பு'), findsOneWidget);
      final prepare = find.text(
        const Planext4uLocalizations(Locale('ta')).prepareDraft,
      );
      await tester.ensureVisible(prepare);
      await tester.pumpAndSettle();
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      expect(find.textContaining('1–90 நாள் கால அளவை'), findsOneWidget);
      expect(remote.calls, 0);
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-title')),
        'தமிழ் சலுகை',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-promotion-budget')),
        '12.34',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(prepare);
      await tester.pumpAndSettle();
      await tester.tap(prepare);
      await tester.pumpAndSettle();
      expect(controller.state.promotionDraft?.budgetMinor, 1234);
      final save = find.byKey(const ValueKey('vendor-publish-promotion'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(remote.calls, 1);
      expect(controller.state.promotionReceipt?.id, 'server-draft-001');
      final scroll = find.descendant(
        of: find.byKey(const ValueKey('vendor-promotions-view')),
        matching: find.byType(Scrollable),
      );
      tester.state<ScrollableState>(scroll.first).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        find.text('விளம்பரச் சலுகையின் வரைவு சேமிக்கப்பட்டது.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _Legacy implements VendorOperationsRemote {
  int calls = 0;
  @override
  Future<void> createPromotion(Map<String, Object?> value) async {
    calls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote extends _Legacy implements VendorPromotionReceiptRemote {
  @override
  Future<VendorPromotionReceipt> savePromotionReceipt(
    Map<String, Object?> value,
  ) async {
    calls++;
    return const VendorPromotionReceipt(
      id: 'server-draft-001',
      status: 'DRAFT',
    );
  }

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
  Future<List<VendorCatalogItem>> catalog() async => [];
  @override
  Future<List<VendorWorkItem>> work() async => [];
}

class _Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

class _Transport implements ApiTransport {
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest r, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(r);
    return TransportResponse(
      statusCode: 201,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'id': 'server-draft-001',
            'vendor_id': 'vendor-test',
            'title': 'Weekend offer',
            'kind': 'DISCOUNT',
            'budget': {'amount_minor': 1234, 'currency': 'NGN'},
            'status': 'DRAFT',
            'starts_at': '2030-01-01T00:00:00Z',
            'ends_at': '2030-01-08T00:00:00Z',
            'impressions': 0,
            'conversions': 0,
          }),
        ),
      ),
    );
  }
}
