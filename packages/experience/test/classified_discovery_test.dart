import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_experience/src/classified_discovery_widgets.dart';
import 'package:planext4u_experience/src/classified_profile_fields.dart';

const stateId = '11111111-1111-4111-8111-111111111111',
    cityId = '22222222-2222-4222-8222-222222222222',
    areaId = '33333333-3333-4333-8333-333333333333';
Map<String, Object?> listingJson({
  String id = 'listing-1',
  String category = 'FURNITURE',
  Map<String, Object?>? job,
  Map<String, Object?>? matrimony,
}) => {
  'id': id,
  'revision': 1,
  'category': category,
  'title': 'A thoughtful local listing',
  'description': 'Useful details about this local listing.',
  'price': {'amount_minor': 0, 'currency': 'INR'},
  'locality': 'Coimbatore',
  'plan': 'STANDARD',
  'contact_masked': '******3210',
  'whatsapp_enabled': false,
  'expires_at': '2027-12-01T00:00:00Z',
  'allowed_actions': ['CONTACT', 'REPORT'],
  'registered_location': {
    'city_id': cityId,
    'city_name': 'Coimbatore',
    'state_id': stateId,
    'state_name': 'Tamil Nadu',
    'neighborhood_id': areaId,
    'neighborhood_name': 'Ondipudur',
  },
  'geography_status': 'REGISTERED',
  'job': ?job,
  'matrimony': ?matrimony,
};
void main() {
  test('money and salary periods preserve exact safe minor units', () {
    expect(classifiedMinorUnits('90071992547409.91'), 9007199254740991);
    expect(classifiedMinorUnits('90071992547409.92'), isNull);
    expect(classifiedMinorUnits('0.001'), isNull);
    expect(classifiedMinorUnits('-10'), isNull);
    expect(classifiedMinorUnits('100.05'), 10005);
    final draft = ClassifiedJobDraft();
    addTearDown(draft.dispose);
    draft.employer.text = 'Engineering Company';
    draft.minimum.text = '50000.05';
    draft.maximum.text = '70000.10';
    final json = draft.toJson();
    expect(json['salary_min_minor'], 5000005);
    expect(json['salary_max_minor'], 7000010);
    expect(json['salary_period'], 'MONTHLY');
    final profile = ClassifiedJobDetails.fromJson(json);
    expect(profile.salaryLabel('INR'), contains('50000.05'));
  });
  test(
    'matrimony drafts require explicit adult permission and reject underage JSON',
    () {
      final draft = ClassifiedMatrimonyDraft();
      addTearDown(draft.dispose);
      draft.displayName.text = 'Ananya';
      draft.age.text = '29';
      expect(draft.toJson, throwsFormatException);
      draft.consent = true;
      expect(draft.toJson()['profile_consent'], isTrue);
      draft.age.text = '17';
      expect(draft.toJson, throwsFormatException);
      expect(
        () => ClassifiedMatrimonyDetails.fromJson({
          'profile_for': 'SELF',
          'display_name': 'Ananya',
          'age_years': 17,
          'gender': 'FEMALE',
          'profile_consent': true,
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'server discovery carries the exact boundary and typed salary period through every page',
    () async {
      final transport = _Transport();
      final api = Phase5Api(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      final items = await api.discoverClassifieds(
        const ClassifiedDiscoveryFilter(
          category: 'JOBS',
          geographyKind: 'CITY',
          geographyId: cityId,
          minSalaryMinor: 5000000,
          salaryPeriod: 'MONTHLY',
          workMode: 'ONSITE',
        ),
      );
      expect(items, hasLength(2));
      expect(transport.requests, hasLength(2));
      for (final request in transport.requests) {
        expect(
          request.url.queryParameters,
          containsPair('geography_id', cityId),
        );
        expect(
          request.url.queryParameters,
          containsPair('geography_kind', 'CITY'),
        );
        expect(
          request.url.queryParameters,
          containsPair('salary_period', 'MONTHLY'),
        );
        expect(request.url.queryParameters.containsKey('locality'), isFalse);
      }
      expect(
        transport.requests.last.url.queryParameters['cursor'],
        'second-page',
      );
    },
  );
  test(
    'late old-boundary responses and read outages cannot repopulate a selected region',
    () async {
      final remote = _Remote();
      final actual = Phase5Controller(remote: remote);
      addTearDown(actual.dispose);
      final first = Completer<List<ClassifiedListing>>(),
          second = Completer<List<ClassifiedListing>>();
      remote.pending.addAll([first, second]);
      final old = actual.discoverClassifieds(
        const ClassifiedDiscoveryFilter(
          geographyKind: 'CITY',
          geographyId: 'old-city',
        ),
      );
      final latest = actual.discoverClassifieds(
        const ClassifiedDiscoveryFilter(
          geographyKind: 'CITY',
          geographyId: cityId,
        ),
      );
      second.complete([
        ClassifiedListing.fromJson(listingJson(id: 'current-city')),
      ]);
      await latest;
      first.complete([
        ClassifiedListing.fromJson(listingJson(id: 'wrong-city')),
      ]);
      await old;
      expect(actual.state.classifieds.single.id, 'current-city');
      remote.fail = true;
      await actual.discoverClassifieds(actual.classifiedFilter);
      expect(actual.state.classifieds, isEmpty);
      expect(actual.state.classifiedsError, isNotNull);
    },
  );
  test(
    'posting refreshes the selected boundary instead of inserting a pending foreign listing',
    () async {
      final remote = _Remote();
      final actual = Phase5Controller(remote: remote);
      addTearDown(actual.dispose);
      await actual.discoverClassifieds(
        const ClassifiedDiscoveryFilter(
          geographyKind: 'CITY',
          geographyId: 'another-city',
        ),
      );
      await actual.createClassified({'category': 'FURNITURE'});
      expect(actual.state.classifieds, isEmpty);
      expect(remote.filters.last.geographyId, 'another-city');
    },
  );
  testWidgets(
    'typed filters select an exact neighborhood and a comparable salary period',
    (tester) async {
      final remote = _Remote();
      ClassifiedDiscoveryFilter? selected;
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected =
                      await showModalBottomSheet<ClassifiedDiscoveryFilter>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => ClassifiedFilterSheet(
                          remote: remote,
                          filter: const ClassifiedDiscoveryFilter(
                            category: 'JOBS',
                          ),
                          currency: 'INR',
                        ),
                      );
                },
                child: const Text('Open filters'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open filters'));
      await tester.pumpAndSettle();
      await select(tester, 'Search boundary', 'Neighborhood');
      await select(tester, 'Search state', 'Tamil Nadu');
      await select(tester, 'Search city', 'Coimbatore');
      await select(tester, 'Search neighborhood', 'Ondipudur');
      await select(tester, 'Employment type', 'Full Time');
      await select(tester, 'Salary pay period', 'Monthly');
      final salary = find.widgetWithText(TextField, 'Minimum salary (INR)');
      await tester.ensureVisible(salary);
      await tester.enterText(salary, '50000.05');
      await tester.ensureVisible(find.text('Show matching listings'));
      await tester.tap(find.text('Show matching listings'));
      await tester.pumpAndSettle();
      expect(selected?.geographyKind, 'NEIGHBORHOOD');
      expect(selected?.geographyId, areaId);
      expect(selected?.salaryPeriod, 'MONTHLY');
      expect(selected?.minSalaryMinor, 5000005);
      expect(selected?.employmentType, 'FULL_TIME');
      expect(selected?.toQuery().containsKey('locality'), isFalse);
    },
  );
  testWidgets(
    'registered option pagination rejects a repeated cursor and can recover without widening scope',
    (tester) async {
      final remote = _PagedRemote();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClassifiedGeographyDropdown(
              remote: remote,
              kind: 'CITY',
              parentId: stateId,
              label: 'Registered city',
              value: '',
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('More locations'));
      await tester.pumpAndSettle();
      expect(
        find.text('Registered locations could not be loaded.'),
        findsOneWidget,
      );
      expect(remote.parents.every((id) => id == stateId), isTrue);
      remote.repeat = false;
      await tester.tap(find.text('Retry locations'));
      await tester.pumpAndSettle();
      expect(
        find.text('Registered locations could not be loaded.'),
        findsNothing,
      );
      expect(find.text('Previous locations'), findsOneWidget);
    },
  );
  testWidgets(
    'job posting uses dedicated fields and actual registered state city and neighborhood',
    (tester) async {
      final remote = _Remote();
      final actual = Phase5Controller(remote: remote);
      addTearDown(actual.dispose);
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ClassifiedPostingWizard(
            controller: actual,
            initialCategory: 'JOBS',
          ),
        ),
      );
      await next(tester, 0);
      await text(tester, 'classified-title', 'Electrical technician');
      await text(
        tester,
        'classified-description',
        'A full time local engineering opportunity.',
      );
      await text(tester, 'job-employer', 'Local Engineering');
      await text(tester, 'job-experience', '3');
      await text(tester, 'job-skills', 'Electrical systems, Safety');
      await text(tester, 'job-salary-min', '50000.05');
      await text(tester, 'job-salary-max', '70000.10');
      await next(tester, 1);
      await next(tester, 2);
      await select(tester, 'Registered state', 'Tamil Nadu');
      await select(tester, 'Registered city', 'Coimbatore');
      await select(tester, 'Registered neighborhood (optional)', 'Ondipudur');
      await text(tester, 'classified-contact', '+919876543210');
      await tester.ensureVisible(
        find.byKey(const ValueKey('submit-classified')),
      );
      await tester.tap(find.byKey(const ValueKey('submit-classified')));
      await tester.pumpAndSettle();
      expect(remote.created, hasLength(1));
      expect(remote.created.single, containsPair('city_id', cityId));
      expect(remote.created.single, containsPair('neighborhood_id', areaId));
      expect(
        remote.created.single['job'],
        containsPair('salary_min_minor', 5000005),
      );
      expect(
        remote.created.single['job'],
        containsPair('salary_period', 'MONTHLY'),
      );
      expect(remote.created.single['price'], {
        'amount_minor': 0,
        'currency': 'INR',
      });
      expect(remote.created.single.containsKey('matrimony'), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'adult matrimony publishing includes public-profile consent with masked contact',
    (tester) async {
      final remote = _Remote();
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ClassifiedPostingWizard(
            controller: controller,
            initialCategory: 'MATRIMONY',
          ),
        ),
      );
      await next(tester, 0);
      await text(
        tester,
        'classified-title',
        'A thoughtful family introduction',
      );
      await text(
        tester,
        'classified-description',
        'A consenting adult profile seeking an introduction.',
      );
      await text(tester, 'matrimony-name', 'Ananya');
      await text(tester, 'matrimony-age', '29');
      await tester.ensureVisible(
        find.byKey(const ValueKey('matrimony-consent')),
      );
      await tester.tap(find.byKey(const ValueKey('matrimony-consent')));
      await tester.pumpAndSettle();
      await next(tester, 1);
      await next(tester, 2);
      await select(tester, 'Registered state', 'Tamil Nadu');
      await select(tester, 'Registered city', 'Coimbatore');
      await text(tester, 'classified-contact', '+919876543210');
      await tester.ensureVisible(
        find.byKey(const ValueKey('submit-classified')),
      );
      await tester.tap(find.byKey(const ValueKey('submit-classified')));
      await tester.pumpAndSettle();
      expect(remote.created, hasLength(1));
      expect(
        remote.created.single['matrimony'],
        containsPair('profile_consent', true),
      );
      expect(remote.created.single['matrimony'], containsPair('age_years', 29));
      expect(remote.created.single.containsKey('job'), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

Future<void> text(WidgetTester tester, String key, String value) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
}

Future<void> next(WidgetTester tester, int index) async {
  final finder = find.byKey(ValueKey('classified-next-$index'));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> select(WidgetTester tester, String label, String value) async {
  final dropdown = find.widgetWithText(DropdownButtonFormField<String>, label);
  await tester.ensureVisible(dropdown);
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(value).last);
  await tester.pumpAndSettle();
}

final class _Remote implements Phase5Remote, ClassifiedDiscoveryRemote {
  final created = <Map<String, Object?>>[],
      filters = <ClassifiedDiscoveryFilter>[],
      pending = <Completer<List<ClassifiedListing>>>[];
  bool fail = false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<List<ClassifiedListing>> discoverClassifieds(
    ClassifiedDiscoveryFilter filter,
  ) async {
    filters.add(filter);
    if (fail) throw StateError('Authority unavailable');
    return pending.isEmpty ? [] : pending.removeAt(0).future;
  }

  @override
  Future<ClassifiedGeographyPage> classifiedGeography({
    required String kind,
    String parentId = '',
    String cursor = '',
  }) async => ClassifiedGeographyPage([
    switch (kind) {
      'STATE' => const ClassifiedGeographyOption(
        id: stateId,
        kind: 'STATE',
        name: 'Tamil Nadu',
      ),
      'CITY' => const ClassifiedGeographyOption(
        id: cityId,
        kind: 'CITY',
        name: 'Coimbatore',
        parentId: stateId,
      ),
      _ => const ClassifiedGeographyOption(
        id: areaId,
        kind: 'NEIGHBORHOOD',
        name: 'Ondipudur',
        parentId: cityId,
      ),
    },
  ]);
  @override
  Future<ClassifiedListing> createClassified(Map<String, Object?> input) async {
    created.add(input);
    return ClassifiedListing.fromJson(
      listingJson(
        category: input['category']! as String,
        job: input['job'] as Map<String, Object?>?,
        matrimony: input['matrimony'] as Map<String, Object?>?,
      ),
    );
  }
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

final class _PagedRemote extends _Remote {
  bool repeat = true;
  final parents = <String>[];
  @override
  Future<ClassifiedGeographyPage> classifiedGeography({
    required String kind,
    String parentId = '',
    String cursor = '',
  }) async {
    parents.add(parentId);
    return ClassifiedGeographyPage([
      ClassifiedGeographyOption(
        id: cityId,
        kind: 'CITY',
        name: 'Coimbatore',
        parentId: stateId,
      ),
    ], nextCursor: cursor.isEmpty || repeat ? 'page-two' : '');
  }
}

final class _Transport implements ApiTransport {
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'items': [
              listingJson(id: requests.length == 1 ? 'first' : 'second'),
            ],
            if (requests.length == 1) 'next_cursor': 'second-page',
          }),
        ),
      ),
    );
  }
}
