import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'Flutter Catalog and Home honor signed saved-location authority',
    () async {
      final path = Platform.environment['P4U_CATALOG_MOBILE_FIXTURE'];
      if (path == null)
        throw StateError('An isolated signed fixture is required.');
      final fixture =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      final transport = IoApiTransport();
      addTearDown(transport.close);
      late final CatalogLocationController locations;
      final api = CatalogApi(
        ApiClient(
          baseUrl: Uri.parse(fixture['url'] as String),
          transport: transport,
          authSession: _FixtureSession(fixture['token'] as String),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
        locationScopeProvider: () => locations.scope,
        onLocationRequired: () => locations.observeRequired(),
      );
      locations = CatalogLocationController(remote: api);
      final home = CatalogController(
        remote: api,
        cache: MemoryCustomerHomeCache(),
        locations: locations,
      );
      final market = MarketplaceController(remote: api, locations: locations);
      addTearDown(locations.dispose);
      addTearDown(home.dispose);
      addTearDown(market.dispose);
      expect(await locations.load(), isTrue);
      expect(locations.scope.requiresLocation, isTrue);
      expect(locations.items, hasLength(4));
      await home.loadHome();
      expect(home.state.home, isNotNull);
      expect(home.state.home!.featuredItems, isEmpty);
      locations.select(fixture['near'] as String);
      await home.loadHome();
      await market.discover();
      expect(home.state.status, CatalogStatus.ready);
      expect(
        home.state.home!.featuredItems.map((v) => v.id),
        contains(fixture['local_item']),
      );
      expect(
        home
            .state
            .home!
            .serviceCollections['local-services']
            ?.items
            .single
            .serviceId,
        fixture['service'],
      );
      expect(
        market.state.results.map((v) => v.id),
        contains(fixture['local_item']),
      );
      await market.openItem(fixture['local_item'] as String);
      expect(market.state.selectedItem?.id, fixture['local_item']);
      await market.suggest('Local');
      expect(
        market.state.suggestions.any((v) => v.itemId == fixture['local_item']),
        isTrue,
      );
      final question = await api.askQuestion(
        itemId: fixture['local_item'] as String,
        question: 'Can this be delivered to my saved address?',
      );
      expect(question.id, isNotEmpty);
      locations.select(fixture['far'] as String);
      expect(home.state.home, isNull);
      expect(market.state.selectedItem, isNull);
      expect(market.state.results, isEmpty);
      await home.loadHome();
      await market.discover();
      expect(home.state.status, CatalogStatus.ready);
      expect(
        home.state.home!.featuredItems.map((v) => v.id),
        isNot(contains(fixture['local_item'])),
      );
      expect(market.state.results.map((v) => v.id), [fixture['national_item']]);
      await market.suggest('Local');
      expect(
        market.state.suggestions.any((v) => v.itemId == fixture['local_item']),
        isFalse,
      );
      await market.openItem(fixture['local_item'] as String);
      expect(market.state.selectedItem, isNull);
      expect(market.state.status, MarketplaceStatus.failure);
      await expectLater(
        api.askQuestion(
          itemId: fixture['local_item'] as String,
          question: 'Must remain unavailable here.',
        ),
        throwsA(isA<ApiFailure>()),
      );
    },
  );
}

final class _FixtureSession implements ApiAuthSession {
  const _FixtureSession(this.token);
  final String token;
  @override
  Future<String?> accessToken() async => token;
  @override
  Future<bool> refresh() async => false;
}
