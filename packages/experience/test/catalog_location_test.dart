import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'catalog_test.dart' show homeJson;

const _first = SavedDiscoveryLocation(
  addressId: '11111111-1111-4111-8111-111111111111',
  label: 'Home',
  locality: 'Chennai',
  postalCode: '600001',
);
const _second = SavedDiscoveryLocation(
  addressId: '22222222-2222-4222-8222-222222222222',
  label: 'Office',
  locality: 'Bengaluru',
  postalCode: '560001',
);
const _choices = SavedDiscoveryLocationPage(
  requiresLocation: true,
  items: [_first, _second],
);

void main() {
  testWidgets(
    'an open location picker owns selection after its opener rebuilds',
    (tester) async {
      final locations = await _locations(_Remote());
      locations.select(_first.addressId);
      final showControl = ValueNotifier(true);
      addTearDown(showControl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: showControl,
              builder: (_, visible, _) => visible
                  ? CatalogLocationControl(controller: locations)
                  : const Text('Rechecking Home eligibility'),
            ),
          ),
        ),
      );
      final opener = tester.element(
        find.byKey(const ValueKey('choose-catalog-location')),
      );
      await tester.tap(find.byKey(const ValueKey('choose-catalog-location')));
      await tester.pumpAndSettle();
      showControl.value = false;
      await tester.pump();
      expect(opener.mounted, isFalse);
      await tester.tap(
        find.byKey(ValueKey('catalog-location-${_second.addressId}')),
      );
      await tester.pumpAndSettle();
      expect(locations.scope.location?.addressId, _second.addressId);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a retained picker cannot select through a disposed account controller',
    (tester) async {
      final locations = CatalogLocationController(remote: _Remote());
      await locations.load();
      locations.select(_first.addressId);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CatalogLocationControl(controller: locations)),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('choose-catalog-location')));
      await tester.pumpAndSettle();
      locations.dispose();
      await tester.tap(
        find.byKey(ValueKey('catalog-location-${_second.addressId}')),
      );
      await tester.pumpAndSettle();
      expect(locations.scope.location?.addressId, _first.addressId);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'saved discovery contract rejects duplicate and unrestricted choices',
    () {
      final location = {
        'address_id': _first.addressId,
        'label': 'Home',
        'locality': 'Chennai',
        'postal_code': '600001',
      };
      for (final page in [
        {
          'required': true,
          'items': [location, location],
        },
        {
          'required': false,
          'items': [location],
        },
        {'required': true, 'items': <Object?>[], 'next_cursor': 'untrusted'},
      ]) {
        expect(
          () => SavedDiscoveryLocationPage.fromJson(page),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'synchronous location failure clears in-flight state and retry recovers',
    () async {
      final remote = _Remote()..choices = (_) => throw StateError('offline');
      final locations = CatalogLocationController(remote: remote);
      addTearDown(locations.dispose);
      final pending = locations.load();
      expect(locations.busy, isTrue);
      expect(await pending, isFalse);
      expect(locations.busy, isFalse);
      expect(locations.scope.blocked, isTrue);
      remote.choices = (_) async => _choices;
      expect(await locations.load(), isTrue);
      expect(locations.scope.blocked, isFalse);
      locations.select(_second.addressId);
      expect(locations.scope.location, _second);
    },
  );

  test(
    'required mode never downgrades and removed choices clear selection',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      remote.choices = (_) async => SavedDiscoveryLocationPage(
        requiresLocation: true,
        items: const [_second],
        nextCursor: _second.addressId,
      );
      expect(await locations.load(), isTrue);
      expect(locations.scope.location, isNull);
      remote.choices = (_) async =>
          const SavedDiscoveryLocationPage(requiresLocation: false, items: []);
      expect(await locations.load(), isFalse);
      expect(locations.scope.requiresLocation, isTrue);
      expect(locations.scope.blocked, isTrue);
    },
  );

  test(
    'repeated cursor or duplicate choices block browsing until refresh',
    () async {
      final remote = _Remote()
        ..choices = (_) async => SavedDiscoveryLocationPage(
          requiresLocation: true,
          items: const [_first],
          nextCursor: _first.addressId,
        );
      final locations = await _locations(remote);
      expect(await locations.load(more: true), isFalse);
      expect(locations.scope.blocked, isTrue);
      expect(locations.items, [_first]);
    },
  );

  test(
    'all scoped Catalog requests send exact address and Home postal code',
    () async {
      final transport = _Transport((request) async {
        final path = request.url.path;
        return _response(
          path == '/v1/home'
              ? homeJson()
              : path.endsWith('/questions')
              ? _question
              : path.endsWith('/suggestions')
              ? {'items': <Object?>[]}
              : path == '/v1/catalog/items/item'
              ? _itemJson('item')
              : _pageJson(),
        );
      });
      final api = CatalogApi(
        _client(transport),
        postalCodeProvider: () => '999999',
        locationScopeProvider: () => const CatalogBrowseScope(
          revision: 7,
          requiresLocation: true,
          location: _second,
        ),
      );
      await api.home();
      await api.items();
      await api.search(query: 'rice');
      await api.item('item');
      await api.suggestions('rice');
      await api.askQuestion(itemId: 'item', question: 'Is it in stock?');
      expect(transport.requests, hasLength(6));
      for (final request in transport.requests) {
        expect(
          request.url.queryParameters['viewer_address_id'],
          _second.addressId,
        );
        expect(request.url.queryParameters.containsKey('latitude'), isFalse);
      }
      expect(
        transport.requests.first.url.queryParameters['postal_code'],
        _second.postalCode,
      );
    },
  );

  test(
    'only initial absent route permits legacy capability fallback',
    () async {
      var status = 404;
      final api = CatalogApi(
        _client(_Transport((_) async => _response({}, status: status))),
      );
      expect((await api.locations()).requiresLocation, isFalse);
      await expectLater(
        api.locations(cursor: _first.addressId),
        throwsA(isA<ApiFailure>()),
      );
      status = 403;
      await expectLater(api.locations(), throwsA(isA<ApiFailure>()));
      status = 503;
      await expectLater(api.locations(), throwsA(isA<ApiFailure>()));
    },
  );

  test(
    'API discards detail returned after its location revision changes',
    () async {
      final pending = Completer<TransportResponse>();
      var scope = const CatalogBrowseScope(
        revision: 1,
        requiresLocation: true,
        location: _first,
      );
      final api = CatalogApi(
        _client(_Transport((_) => pending.future)),
        locationScopeProvider: () => scope,
      );
      final result = expectLater(
        api.item('old'),
        throwsA(isA<ApiCancellationFailure>()),
      );
      await _drain();
      scope = const CatalogBrowseScope(
        revision: 2,
        requiresLocation: true,
        location: _second,
      );
      pending.complete(_response(_itemJson('old')));
      await result;
    },
  );

  test(
    'Home immediately clears old cards and ignores the old pending address',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final pending = Completer<CustomerHomeProjection>();
      remote.homeResult = () => pending.future;
      final home = CatalogController(
        remote: remote,
        cache: MemoryCustomerHomeCache(),
        locations: locations,
      );
      addTearDown(home.dispose);
      final oldRequest = home.loadHome();
      await _drain();
      remote.homeResult = () async => _home('office-item');
      locations.select(_second.addressId);
      expect(home.state.home, isNull);
      await _drain();
      expect(home.state.home!.featuredItems.single.id, 'office-item');
      pending.complete(_home('home-item'));
      await oldRequest;
      expect(home.state.home!.featuredItems.single.id, 'office-item');
    },
  );

  test(
    'required Home cannot serve an old cache during transport failure',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final cache = MemoryCustomerHomeCache()
        ..value = _home('unrestricted-cache');
      final home = CatalogController(
        remote: remote,
        cache: cache,
        locations: locations,
      );
      addTearDown(home.dispose);
      await home.loadHome();
      expect(cache.value!.featuredItems.single.id, 'unrestricted-cache');
      remote.homeResult = () =>
          Future.error(const ApiTransportFailure(correlationId: 'offline'));
      await home.loadHome();
      expect(home.state.status, CatalogStatus.failure);
      expect(home.state.home, isNull);
    },
  );

  test(
    'late Home callback after disposal cannot notify or overwrite state',
    () async {
      final pending = Completer<CustomerHomeProjection>();
      final remote = _Remote()..homeResult = () => pending.future;
      final home = CatalogController(
        remote: remote,
        cache: MemoryCustomerHomeCache(),
      );
      final request = home.loadHome();
      home.dispose();
      pending.complete(_home('late'));
      await request;
      expect(home.state.home, isNull);
    },
  );

  test('newer query wins over an earlier result', () async {
    final remote = _Remote();
    final old = Completer<CatalogPage<CatalogItem>>();
    remote.listResult = (query, _) =>
        query == 'old' ? old.future : Future.value(_page('new'));
    final market = MarketplaceController(remote: remote);
    addTearDown(market.dispose);
    final request = market.discover('old');
    await _drain();
    await market.discover('new');
    old.complete(_page('old'));
    await request;
    expect(market.state.query, 'new');
    expect(market.state.results.single.id, 'new');
  });

  test(
    'address change rejects late pagination details and suggestions together',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final market = MarketplaceController(
        remote: remote,
        locations: locations,
      );
      addTearDown(market.dispose);
      remote.listResult = (_, _) async => _page('first', more: true);
      await market.discover();
      final page = Completer<CatalogPage<CatalogItem>>();
      final detail = Completer<CatalogItem>();
      final suggestion = Completer<List<DiscoverySuggestion>>();
      remote.listResult = (_, cursor) =>
          cursor != null ? page.future : Future.value(_page('second'));
      remote.itemResult = (_) => detail.future;
      remote.suggestionResult = (_) => suggestion.future;
      final oldPage = market.loadMore();
      final oldDetail = market.openItem('first');
      final oldSuggestions = market.suggest('first');
      await _drain();
      locations.select(_second.addressId);
      expect(market.state.results, isEmpty);
      expect(market.state.selectedItem, isNull);
      expect(market.state.suggestions, isEmpty);
      await _drain();
      page.complete(_page('old-page'));
      detail.complete(CatalogItem.fromJson(_itemJson('first')));
      suggestion.complete(const [
        DiscoverySuggestion(
          type: DiscoverySuggestionType.product,
          id: 'first',
          label: 'old',
        ),
      ]);
      await Future.wait([oldPage, oldDetail, oldSuggestions]);
      expect(market.state.results.single.id, 'second');
      expect(market.state.selectedItem, isNull);
      expect(market.state.suggestions, isEmpty);
      expect(market.state.hasMore, isFalse);
    },
  );

  test(
    'stale question cannot send and late success cannot reopen old product',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final market = MarketplaceController(
        remote: remote,
        locations: locations,
      );
      addTearDown(market.dispose);
      await market.openItem('first');
      final revision = market.locationRevision;
      final acknowledgement = Completer<CatalogQuestion>();
      remote.questionResult = () => acknowledgement.future;
      final sent = market.askQuestion(
        'first',
        'Is it available?',
        expectedLocationRevision: revision,
      );
      await _drain();
      locations.select(_second.addressId);
      await expectLater(
        market.askQuestion(
          'first',
          'Still available?',
          expectedLocationRevision: revision,
        ),
        throwsStateError,
      );
      acknowledgement.complete(CatalogQuestion.fromJson(_question));
      await sent;
      expect(remote.questionCalls, 1);
      expect(market.state.selectedItem, isNull);
    },
  );

  test(
    'refresh reauthorizes unchanged address metadata and clears old cards',
    () async {
      final remote = _Remote();
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final home = CatalogController(
        remote: remote,
        cache: MemoryCustomerHomeCache(),
        locations: locations,
      );
      addTearDown(home.dispose);
      await home.loadHome();
      final revision = locations.scope.revision;
      final pending = Completer<CustomerHomeProjection>();
      remote.homeResult = () => pending.future;
      expect(await locations.load(), isTrue);
      expect(locations.scope.revision, greaterThan(revision));
      expect(home.state.home, isNull);
      pending.complete(_home('reauthorized'));
      await _drain();
      expect(home.state.home!.featuredItems.single.id, 'reauthorized');
    },
  );

  testWidgets('seller dialog cannot submit after its location changes', (
    tester,
  ) async {
    final remote = _Remote();
    final locations = await _locations(remote);
    locations.select(_first.addressId);
    final market = MarketplaceController(remote: remote, locations: locations);
    final cart = CartController(
      remote: CartApi(
        _client(_Transport((_) => throw StateError('Cart must not be called'))),
      ),
    );
    addTearDown(market.dispose);
    addTearDown(cart.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          itemId: 'first',
          marketplace: market,
          cart: cart,
          onViewCart: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final details = find.byType(Scrollable).first;
    final questions = find.text('Q&A').hitTestable();
    await tester.scrollUntilVisible(questions, 160, scrollable: details);
    await tester.tap(questions);
    await tester.pumpAndSettle();
    final ask = find.text('Ask a question').hitTestable();
    await tester.scrollUntilVisible(ask, 140, scrollable: details);
    await tester.tap(ask);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Can you deliver it here?');
    locations.select(_second.addressId);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit question'));
    await tester.pumpAndSettle();
    expect(remote.questionCalls, 0);
    expect(market.state.selectedItem, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'late Buy now acknowledgement cannot navigate after an address change',
    (tester) async {
      final remote = _Remote()
        ..itemResult = (id) async => CatalogItem.fromJson(
          _itemJson(id)
            ..['variants'] = [
              {
                'id': 'variant-500ml',
                'label': '500 ml',
                'price': {'amount_minor': 13000, 'currency': 'INR'},
                'available': true,
                'stock_quantity': 20,
                'max_per_order': 5,
              },
            ],
        );
      final locations = await _locations(remote);
      locations.select(_first.addressId);
      final market = MarketplaceController(
        remote: remote,
        locations: locations,
      );
      final pending = Completer<TransportResponse>();
      var root = Directory.current;
      while (!File(
        '${root.path}/packages/api_client/contracts/commerce_cart.fixture.json',
      ).existsSync()) {
        if (root.parent.path == root.path) {
          throw StateError('Cart fixture is missing.');
        }
        root = root.parent;
      }
      final fixture = jsonDecode(
        File(
          '${root.path}/packages/api_client/contracts/commerce_cart.fixture.json',
        ).readAsStringSync(),
      );
      final transport = _Transport(
        (request) => request.method == 'GET'
            ? Future.value(_response(fixture as Object))
            : pending.future,
      );
      final cart = CartController(remote: CartApi(_client(transport)));
      addTearDown(cart.dispose);
      addTearDown(market.dispose);
      var navigations = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ProductDetailScreen(
            itemId: 'first',
            marketplace: market,
            cart: cart,
            onViewCart: () => navigations++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buy now'));
      await tester.pump();
      expect(transport.requests, hasLength(2));
      locations.select(_second.addressId);
      pending.complete(_response(fixture as Object));
      await tester.pumpAndSettle();
      expect(navigations, 0);
      expect(cart.state.status, CartStatus.ready);
      expect(tester.takeException(), isNull);
    },
  );

  for (final surface in ['home', 'explore']) {
    testWidgets(
      'Tamil $surface location picker fits 320px at 200 percent text',
      (tester) async {
        tester.view.reset();
        tester.view.physicalSize = const Size(320, 896);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final remote = _Remote();
        final locations = await _locations(remote);
        final home = CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
          locations: locations,
        );
        final market = MarketplaceController(
          remote: remote,
          locations: locations,
        );
        addTearDown(home.dispose);
        addTearDown(market.dispose);
        await home.loadHome();
        await market.discover();
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ta'),
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: surface == 'home'
                ? CustomerHomeScreen(controller: home)
                : Scaffold(
                    body: MarketplaceExploreScreen(
                      controller: market,
                      onItemSelected: (_) {},
                    ),
                  ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('choose-catalog-location')),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('choose-catalog-location')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('choose-catalog-location')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('catalog-location-${_first.addressId}')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(ValueKey('catalog-location-${_first.addressId}')),
        );
        await tester.pumpAndSettle();
        expect(locations.scope.location!.addressId, _first.addressId);
        remote.homeResult = () =>
            Future.error(StateError('source unavailable'));
        await home.loadHome();
        if (surface == 'home') {
          await tester.pumpAndSettle();
          expect(home.state.home, isNull);
          expect(
            find.byKey(const ValueKey('choose-catalog-location')),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<CatalogLocationController> _locations(_Remote remote) async {
  final result = CatalogLocationController(remote: remote);
  addTearDown(result.dispose);
  expect(await result.load(), isTrue);
  return result;
}

Future<void> _drain() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Map<String, Object?> _itemJson(String id) => Map<String, Object?>.from(
  (homeJson()['featured_items']! as List).first as Map<String, Object?>,
)..['id'] = id;
CustomerHomeProjection _home(String id) => CustomerHomeProjection.fromJson(
  homeJson()..['featured_items'] = [_itemJson(id)],
);
CatalogPage<CatalogItem> _page(String id, {bool more = false}) => CatalogPage(
  items: [CatalogItem.fromJson(_itemJson(id))],
  hasMore: more,
  nextCursor: more ? 'next-page' : null,
  projectionStatus: ProjectionStatus.fresh,
  generatedAt: DateTime.utc(2026, 11, 7),
);
Map<String, Object?> _pageJson() => {
  'items': <Object?>[],
  'has_more': false,
  'projection_status': 'FRESH',
  'generated_at': '2026-11-07T00:00:00Z',
};
const _question = {
  'id': 'question',
  'question': 'Is it available?',
  'asked_by': 'customer',
  'asked_at': '2026-11-07T00:00:00Z',
};

final class _Remote
    implements
        CatalogRemote,
        CatalogLocationRemote,
        DiscoverySuggestionRemote,
        CatalogQuestionRemote {
  Future<SavedDiscoveryLocationPage> Function(String) choices = (_) async =>
      _choices;
  Future<CustomerHomeProjection> Function() homeResult = () async =>
      _home('current');
  Future<CatalogPage<CatalogItem>> Function(String, String?) listResult =
      (_, _) async => _page('current');
  Future<CatalogItem> Function(String) itemResult = (id) async =>
      CatalogItem.fromJson(_itemJson(id));
  Future<List<DiscoverySuggestion>> Function(String) suggestionResult =
      (_) async => [];
  Future<CatalogQuestion> Function() questionResult = () async =>
      CatalogQuestion.fromJson(_question);
  int questionCalls = 0;
  @override
  Future<SavedDiscoveryLocationPage> locations({String cursor = ''}) =>
      choices(cursor);
  @override
  Future<CustomerHomeProjection> home() => homeResult();
  @override
  Future<CatalogPage<CatalogCategory>> categories() async => CatalogPage(
    items: [],
    hasMore: false,
    projectionStatus: ProjectionStatus.fresh,
    generatedAt: DateTime.utc(2026),
  );
  @override
  Future<CatalogPage<CatalogItem>> items({
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) => listResult('', cursor);
  @override
  Future<CatalogPage<CatalogItem>> search({
    required String query,
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) => listResult(query, cursor);
  @override
  Future<CatalogItem> item(String id) => itemResult(id);
  @override
  Future<List<DiscoverySuggestion>> suggestions(String query) =>
      suggestionResult(query);
  @override
  Future<CatalogQuestion> askQuestion({
    required String itemId,
    required String question,
  }) {
    questionCalls++;
    return questionResult();
  }
}

ApiClient _client(ApiTransport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
  correlationIdFactory: () => 'catalog-location-test',
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-test-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  _Transport(this.respond);
  final Future<TransportResponse> Function(TransportRequest) respond;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) {
    requests.add(request);
    return respond(request);
  }
}

TransportResponse _response(Object body, {int status = 200}) =>
    TransportResponse(
      statusCode: status,
      headers: const {'Content-Type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    );
