import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_experience/src/vendor_promotion_review_panel.dart';

const draftId = '8a75775c-58d8-4b8a-8aa4-6797957a18b1';
const secondId = 'd478cd1f-a58e-4d9b-a4b3-2c501073493e';

Map<String, Object?> row({
  String id = draftId,
  String status = 'DRAFT',
  int revision = 1,
  String? kind,
}) => {
  'id': id,
  'title': 'Weekend local shopping proposal',
  'kind': ?kind,
  'budget': {'amount_minor': 1750, 'currency': 'NGN'},
  'status': status,
  'revision': revision,
  'starts_at': '2030-01-01T00:00:00Z',
  'ends_at': '2030-01-08T00:00:00Z',
};

const _firstPlacement = 'CATEGORY_FEATURED';
const _secondPlacement = 'SEARCH_SPOTLIGHT';

VendorSavedPromotion _approvedBoost({int revision = 3}) =>
    VendorSavedPromotion.fromJson(
      row(kind: 'BOOST', status: 'REVIEW_APPROVED', revision: revision),
    );

Map<String, Object?> _placements({
  List<String> codes = const [_firstPlacement],
  String? cursor,
  int revision = 3,
}) => {
  'promotion_id': draftId,
  'promotion_revision': revision,
  'placements': codes,
  'next_cursor': ?cursor,
};

Map<String, Object?> _quote({
  String placement = _secondPlacement,
  String currency = 'NGN',
  bool available = true,
  String validUntil = '2029-12-31T23:59:30Z',
}) => {
  'promotion_id': draftId,
  'promotion_revision': 3,
  'placement_code': placement,
  'available': available,
  if (available)
    'terms': {
      'rate_id': secondId,
      'rate_revision': 4,
      'price': {'amount_minor': 1234, 'currency': currency},
      'starts_at': '2030-01-01T00:00:00Z',
      'ends_at': '2030-01-08T00:00:00Z',
      'valid_until': validUntil,
    },
};

void main() {
  test(
    'all nine locales supply every Vendor promotion phrase and template',
    () {
      const english = Planext4uLocalizations(Locale('en'));
      const values = {
        'title': 'FIXTURE TITLE',
        'amount': 'NGN 12.34',
        'days': '17',
        'value': 'FIXTURE VALUE',
      };
      expect(Planext4uLocalizations.supportedLocales, hasLength(9));
      for (final locale in Planext4uLocalizations.supportedLocales) {
        expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
        final l10n = Planext4uLocalizations(locale);
        for (final key in VendorPromotionText.values) {
          final phrase = l10n.vendorPromotion(key, values: values);
          final reference = english.vendorPromotion(key, values: values);
          expect(phrase, isNotEmpty, reason: '$locale $key');
          expect(phrase, isNot(contains(RegExp(r'\{[a-z]+\}'))));
          if (locale.languageCode != 'en') {
            expect(phrase, isNot(reference), reason: '$locale $key');
          }
          for (final value in values.values.where(reference.contains)) {
            expect(phrase, contains(value), reason: '$locale $key');
          }
        }
      }
    },
  );

  test(
    'BOOST discovery and exact quote use scoped read-only GET requests',
    () async {
      final approved = _approvedBoost();
      final transport = _Transport(
        responses: [
          _placements(cursor: _firstPlacement),
          _placements(codes: [_secondPlacement]),
          _quote(),
          _quote(available: false),
          _placements(revision: 4),
          _placements(codes: [_firstPlacement]),
          _quote(placement: _firstPlacement),
          _quote(currency: 'INR'),
        ],
      );
      final api = VendorOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: _Auth(),
        ),
      );
      final first = await api.boostPlacements(approved);
      expect(first.nextCursor, _firstPlacement);
      final second = await api.boostPlacements(
        approved,
        after: first.nextCursor,
      );
      expect(second.placements, [_secondPlacement]);
      final priced = await api.boostQuote(approved, _secondPlacement);
      expect(priced.terms?.amountMinor, 1234);
      expect(priced.terms?.currency, 'NGN');
      expect(priced.terms?.validUntil, DateTime.utc(2029, 12, 31, 23, 59, 30));
      expect((await api.boostQuote(approved, _secondPlacement)).terms, isNull);

      final invalid = throwsA(isA<ApiContractFailure>());
      await expectLater(api.boostPlacements(approved), invalid);
      await expectLater(
        api.boostPlacements(approved, after: _firstPlacement),
        invalid,
      );
      await expectLater(api.boostQuote(approved, _secondPlacement), invalid);
      await expectLater(api.boostQuote(approved, _secondPlacement), invalid);
      for (final promotion in [
        VendorSavedPromotion.fromJson(
          row(status: 'REVIEW_APPROVED', revision: 3),
        ),
        VendorSavedPromotion.fromJson(row(kind: 'BOOST')),
        VendorSavedPromotion.fromJson(
          row(kind: 'DISCOUNT', status: 'REVIEW_APPROVED'),
        ),
      ]) {
        await expectLater(
          api.boostPlacements(promotion),
          throwsFormatException,
        );
      }
      await expectLater(
        api.boostQuote(approved, 'search_spotlight'),
        throwsFormatException,
      );

      expect(transport.requests, hasLength(8));
      for (final request in transport.requests) {
        expect(request.method, 'GET');
        expect(request.body, isNull);
        expect(
          request.headers.keys.map((key) => key.toLowerCase()),
          isNot(contains('idempotency-key')),
        );
        expect(request.url.queryParameters['revision'], '3');
      }
      expect(
        transport.requests[0].url.path,
        '/v1/vendor/promotions/$draftId/boost-placements',
      );
      expect(transport.requests[0].url.queryParameters, {'revision': '3'});
      expect(transport.requests[1].url.queryParameters, {
        'revision': '3',
        'after': _firstPlacement,
      });
      expect(
        transport.requests[2].url.path,
        '/v1/vendor/promotions/$draftId/boost-quote',
      );
      expect(transport.requests[2].url.queryParameters, {
        'revision': '3',
        'placement_code': _secondPlacement,
      });
    },
  );

  test(
    'BOOST parses only canonical ordered pages and effective quote terms',
    () {
      for (final page in [
        _placements(codes: [_firstPlacement, _firstPlacement]),
        _placements(codes: [_secondPlacement, _firstPlacement]),
        _placements(codes: ['search_spotlight']),
        _placements(codes: [], cursor: _secondPlacement),
        _placements(codes: [_firstPlacement], cursor: _secondPlacement),
        _placements(
          codes: List.generate(
            21,
            (i) => 'CODE_${i.toString().padLeft(2, '0')}',
          ),
        ),
      ]) {
        expect(
          () => VendorBoostPlacements.fromJson(page),
          throwsFormatException,
        );
      }
      expect(
        () => VendorBoostQuote.fromJson({..._quote(), 'available': false}),
        throwsFormatException,
      );
      final badDates = _quote();
      (badDates['terms']! as Map<String, Object?>)['valid_until'] =
          '2029-11-31T23:59:30Z';
      expect(() => VendorBoostQuote.fromJson(badDates), throwsFormatException);
    },
  );

  test(
    'BOOST clears delayed quote results when the authoritative revision refreshes',
    () async {
      final remote = _BoostRemote()..current = _approvedBoost();
      final c = VendorPromotionReviewController(remote);
      addTearDown(c.dispose);
      await c.refresh();
      final old = c.items.single;
      await c.discoverBoost(old);
      await c.selectBoostPlacement(old, _secondPlacement);
      expect(remote.selections, isEmpty);
      await c.loadMoreBoostPlacements(old);
      expect(remote.cursors, [null, _firstPlacement]);
      remote.waiting = Completer<VendorBoostQuote>();
      final request = c.selectBoostPlacement(old, _secondPlacement);
      remote.current = _approvedBoost(revision: 4);
      await c.refresh();
      remote.waiting!.complete(VendorBoostQuote.fromJson(_quote()));
      await request;
      expect(c.items.single.revision, 4);
      expect(c.boostTerms, isNull);
      expect(c.boostPlacements, isEmpty);
      expect(c.boostMessage, isNull);
      await c.discoverBoost(old);
      expect(remote.cursors, [null, _firstPlacement]);
    },
  );

  test('BOOST empty discovery leaves no default placement or price', () async {
    final remote = _BoostRemote()
      ..current = _approvedBoost()
      ..placementsAvailable = false;
    final c = VendorPromotionReviewController(remote);
    addTearDown(c.dispose);
    await c.refresh();
    final current = c.items.single;
    await c.discoverBoost(current);
    expect(c.boostPlacements, isEmpty);
    expect(c.hasMoreBoostPlacements, isFalse);
    expect(c.boostTerms, isNull);
    expect(c.boostMessage, VendorPromotionText.boostEmpty);
    await c.selectBoostPlacement(current, _firstPlacement);
    expect(remote.selections, isEmpty);
  });

  testWidgets(
    'Tamil BOOST shows exact localized terms and expires at 320 pixels and 200 percent',
    (tester) async {
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var now = DateTime.utc(2029, 12, 31, 23, 59);
      final remote = _BoostRemote()
        ..current = _approvedBoost()
        ..validUntil = '2029-12-31T23:59:30.123456Z';
      final c = VendorPromotionReviewController(remote, clock: () => now);
      final replacement = VendorPromotionReviewController(_ReviewRemote());
      addTearDown(c.dispose);
      addTearDown(replacement.dispose);
      Widget panel(
        VendorPromotionReviewController controller, {
        Locale locale = const Locale('ta'),
      }) => MaterialApp(
        locale: locale,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        supportedLocales: Planext4uLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: VendorPromotionReviewPanel(controller: controller),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(panel(c));
      await tester.pumpAndSettle();
      expect(remote.cursors, isEmpty);
      expect(find.text('சேமித்த விளம்பரச் சலுகைகள்'), findsOneWidget);
      expect(find.text('திட்டமிட ஒப்புதல் கிடைத்தது'), findsOneWidget);
      await tap(find.text('Boost விலையைப் பார்க்கவும்'));
      expect(remote.selections, isEmpty);
      await tap(find.text('மேலும் விளம்பர இடங்களைப் பார்க்கவும்'));
      final choice = find.byKey(
        const ValueKey('vendor-boost-placement-$_secondPlacement'),
      );
      await tap(choice);
      expect(remote.selections, [_secondPlacement]);
      expect(find.text('விளம்பர இட விலை NGN 12.34'), findsOneWidget);
      expect(find.textContaining('தொடக்கம் '), findsOneWidget);
      expect(find.textContaining('முடிவு '), findsOneWidget);
      final expiry = find.textContaining('வரை செல்லுபடியாகும்');
      expect(expiry, findsOneWidget);
      final expiryText = tester.widget<Text>(expiry).data!;
      final context = tester.element(expiry);
      final instant = DateTime.parse('2029-12-31T23:59:30.123456Z');
      expect(
        expiryText,
        contains(
          MaterialLocalizations.of(context).formatFullDate(instant.toLocal()),
        ),
      );
      expect(
        expiryText,
        contains(RegExp(r'\d{2}:\d{2}:30\.123456 UTC[+−]\d{2}:\d{2}')),
      );
      expect(c.boostTerms!.validUntil, instant);
      expect(find.textContaining(RegExp(r'Buy|Reserve|Pay now')), findsNothing);
      now = instant.subtract(const Duration(microseconds: 1));
      expect(c.boostTerms, isNotNull);
      now = instant;
      expect(c.boostTerms, isNull);
      await tester.pump(const Duration(seconds: 31));
      expect(find.text('விளம்பர இட விலை NGN 12.34'), findsNothing);
      expect(
        find.textContaining('இந்த விலையின் காலம் முடிந்தது'),
        findsOneWidget,
      );
      remote.available = false;
      await tap(choice);
      expect(
        find.text('இந்த விளம்பர இடம் இப்போது கிடைக்கவில்லை.'),
        findsOneWidget,
      );
      expect(find.text('விளம்பர இட விலை NGN 12.34'), findsNothing);
      final discoveryCalls = remote.cursors.length;
      await tester.pumpWidget(panel(c, locale: const Locale('hi')));
      await tester.pumpAndSettle();
      expect(find.text('यह स्थान फ़िलहाल उपलब्ध नहीं है।'), findsOneWidget);
      expect(remote.cursors, hasLength(discoveryCalls));
      await tester.pumpWidget(panel(replacement));
      await tester.pumpAndSettle();
      expect(find.text('Boost விளம்பர இட விலைகள்'), findsNothing);
      expect(find.text('Boost விலையைப் பார்க்கவும்'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'API binds pages, detail and exact review commands to the server contract',
    () async {
      final transport = _Transport();
      final api = VendorOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: _Auth(),
        ),
      );
      final first = await api.savedPromotions();
      expect(first.nextCursor, draftId);
      final second = await api.savedPromotions(after: draftId);
      expect(second.items.single.id, secondId);
      final current = await api.savedPromotion(draftId);
      expect(current.amountMinor, 1750);
      final submitted = await api.submitSavedPromotion(
        current,
        idempotencyKey: 'promotion-submit-key',
      );
      expect(submitted.status, 'PENDING_REVIEW');
      expect(submitted.revision, 2);
      expect(transport.requests[1].url.queryParameters['after'], draftId);
      expect(transport.requests[2].url.path, '/v1/vendor/promotions/$draftId');
      final command = transport.requests[3];
      expect(command.url.path, '/v1/vendor/promotions/$draftId/submit');
      expect(command.method, 'POST');
      String? header(String key) => command.headers.entries
          .singleWhere((h) => h.key.toLowerCase() == key)
          .value;
      expect(header('if-match'), '"1"');
      expect(header('idempotency-key'), 'promotion-submit-key');
    },
  );

  test(
    'lost submit acknowledgement checks current owner state and retries the exact revision key',
    () async {
      final remote = _ReviewRemote();
      final c = VendorPromotionReviewController(remote);
      addTearDown(c.dispose);
      await c.refresh();
      await c.submit(c.items.single);
      expect(remote.checks, 1);
      expect(c.items.single.status, 'DRAFT');
      expect(c.message, VendorPromotionText.reviewUnconfirmed);
      await c.submit(c.items.single);
      expect(remote.keys, [
        'promotion-submit-$draftId-1',
        'promotion-submit-$draftId-1',
      ]);
      expect(c.items.single.status, 'PENDING_REVIEW');
      remote.current = VendorSavedPromotion.fromJson(
        row(status: 'REVIEW_APPROVED', revision: 3),
      );
      await c.check(c.items.single);
      expect(c.items.single.status, 'REVIEW_APPROVED');
      await c.submit(c.items.single);
      expect(remote.keys, hasLength(2));
    },
  );

  test(
    'late results after owner controller disposal cannot publish rows or submit again',
    () async {
      final remote = _ReviewRemote();
      final c = VendorPromotionReviewController(remote);
      final wait = Completer<VendorPromotionPage>();
      remote.loading = wait;
      final refreshing = c.refresh();
      c.dispose();
      wait.complete(VendorPromotionPage([remote.current], null));
      await refreshing;
      expect(c.items, isEmpty);
      await c.submit(remote.current);
      expect(remote.keys, isEmpty);
    },
  );

  test(
    'save retry keeps the original key and timestamps while the account stays open',
    () async {
      final remote = _SaveRemote();
      final controller = VendorOperationsController(remote);
      addTearDown(controller.dispose);
      controller.savePromotionDraft(
        title: 'Weekend offer',
        budgetMinor: 1750,
        durationDays: 7,
      );
      await controller.publishPromotionDraft();
      expect(controller.promotionSaveOutcomeUnknown, isTrue);
      expect(controller.canPreparePromotion, isFalse);
      expect(
        () => controller.savePromotionDraft(
          title: 'Different offer',
          budgetMinor: 5000,
          durationDays: 1,
        ),
        throwsStateError,
      );
      await controller.publishPromotionDraft();
      expect(remote.keys, hasLength(2));
      expect(remote.keys.toSet(), hasLength(1));
      expect(remote.payloads.toSet(), hasLength(1));
      expect(controller.promotionSaveOutcomeUnknown, isFalse);
      expect(controller.state.promotionReceipt!.id, draftId);
    },
  );

  testWidgets(
    'Tamil planning-review confirmation stays accessible at 320 pixels and 200 percent',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _ReviewRemote();
      final c = VendorPromotionReviewController(remote);
      addTearDown(c.dispose);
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
            body: SingleChildScrollView(
              child: VendorPromotionReviewPanel(controller: c),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(
        const ValueKey('vendor-promotion-submit-$draftId'),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      expect(
        find.textContaining('திட்ட மதிப்பாய்வுக்கு மட்டும்'),
        findsOneWidget,
      );
      final dialog = find.byType(AlertDialog);
      expect(find.text('மதிப்பாய்வுக்கு அனுப்பவா?'), findsOneWidget);
      final cancel = MaterialLocalizations.of(
        tester.element(dialog),
      ).cancelButtonLabel;
      await tester.tap(find.text(cancel));
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ReviewRemote implements VendorPromotionReviewRemote {
  VendorSavedPromotion current = VendorSavedPromotion.fromJson(row());
  Completer<VendorPromotionPage>? loading;
  final keys = <String>[];
  int checks = 0;

  @override
  Future<VendorPromotionPage> savedPromotions({String? after}) async =>
      loading == null
      ? VendorPromotionPage([current], null)
      : await loading!.future;
  @override
  Future<VendorSavedPromotion> savedPromotion(String id) async {
    checks++;
    return current;
  }

  @override
  Future<VendorSavedPromotion> submitSavedPromotion(
    VendorSavedPromotion draft, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (keys.length == 1) throw const ApiTimeoutFailure(correlationId: 'test');
    return current = VendorSavedPromotion.fromJson(
      row(status: 'PENDING_REVIEW', revision: 2),
    );
  }
}

class _BoostRemote extends _ReviewRemote implements VendorPromotionBoostRemote {
  final cursors = <String?>[];
  final selections = <String>[];
  Completer<VendorBoostQuote>? waiting;
  bool available = true;
  String validUntil = '2029-12-31T23:59:30Z';
  bool placementsAvailable = true;

  @override
  Future<VendorBoostPlacements> boostPlacements(
    VendorSavedPromotion row, {
    String? after,
  }) async {
    cursors.add(after);
    return VendorBoostPlacements.fromJson(
      !placementsAvailable
          ? _placements(codes: [])
          : after == null
          ? _placements(cursor: _firstPlacement)
          : _placements(codes: [_secondPlacement]),
    );
  }

  @override
  Future<VendorBoostQuote> boostQuote(
    VendorSavedPromotion row,
    String placement,
  ) async {
    selections.add(placement);
    return waiting == null
        ? VendorBoostQuote.fromJson(
            _quote(
              placement: placement,
              available: available,
              validUntil: validUntil,
            ),
          )
        : await waiting!.future;
  }
}

class _SaveRemote
    implements VendorOperationsRemote, VendorPromotionSaveRetryRemote {
  final keys = <String>[], payloads = <String>[];
  @override
  Future<VendorPromotionReceipt> savePromotionWithKey(
    Map<String, Object?> value, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    payloads.add(jsonEncode(value));
    if (keys.length == 1) throw const ApiTimeoutFailure(correlationId: 'test');
    return const VendorPromotionReceipt(id: draftId, status: 'DRAFT');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

class _Transport implements ApiTransport {
  _Transport({this.responses});

  final List<Map<String, Object?>>? responses;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    final value =
        responses?[requests.length - 1] ??
        switch (requests.length) {
          1 => {
            'items': [row()],
            'next_cursor': draftId,
          },
          2 => {
            'items': [row(id: secondId)],
          },
          3 => row(),
          _ => row(status: 'PENDING_REVIEW', revision: 2),
        };
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(value))),
    );
  }
}
