import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'account_export_viewport_test.dart' as viewport;
import 'account_exports_test.dart' as f;

const _privateDetail = 'PRIVATE_EXPORT_OWNER_DETAIL';
const _offline = ApiDependencyFailure(
  code: 'EXPORT_UNAVAILABLE',
  message: _privateDetail,
  correlationId: 'private-export-correlation',
  retryable: true,
  statusCode: 503,
);
const _rejected = ApiAuthenticationFailure(
  code: 'SESSION_EXPIRED',
  message: _privateDetail,
  correlationId: 'private-export-correlation',
  statusCode: 401,
);

void main() {
  for (final failure in <ApiFailure>[
    _rejected,
    const ApiAuthorizationFailure(
      code: 'SESSION_REVOKED',
      message: _privateDetail,
      correlationId: 'test',
      statusCode: 403,
    ),
    const ApiUnknownFailure(
      code: 'UNKNOWN_AUTH',
      message: _privateDetail,
      correlationId: 'test',
      retryable: false,
      statusCode: 401,
    ),
    const ApiUnknownFailure(
      code: 'UNKNOWN_ACCESS',
      message: _privateDetail,
      correlationId: 'test',
      retryable: false,
      statusCode: 403,
    ),
  ]) {
    test(
      'rejected ${failure.code} hides metadata and preserves original key',
      () async {
        final fixture = f.Fixture();
        fixture.remote.pages.add(AccountExportJobPage(items: [f.job()]));
        final c = fixture.controller();
        addTearDown(c.dispose);
        await c.loadJobs();
        expect(c.jobs, hasLength(1));
        fixture.remote.loseCreate = true;
        await c.create();
        final original = (await fixture.store().readCommand())!;
        fixture.remote.listError = failure;
        await c.loadJobs();
        expect(c.jobs, isEmpty);
        expect(c.jobFor(f.jobId), isNull);
        expect(c.loaded, isFalse);
        expect(c.hasMore, isFalse);
        expect(c.canCreate, isFalse);
        expect(c.hasPendingRequest, isTrue);
        expect(c.notice, AccountExportNotice.reauthRequired);
        expect((await fixture.store().readCommand())!.key, original.key);
        expect(await c.create(), isNull);
        expect(fixture.remote.createKeys, [original.key]);
        fixture.remote.listError = null;
        fixture.remote.loseCreate = false;
        await c.recoverRequest();
        expect(fixture.remote.createKeys, [original.key, original.key]);
        expect(await fixture.store().readCommand(), isNull);
        expect(fixture.remote.downloads, 0);
        expect(fixture.saver.calls, 0);
      },
    );
  }

  test(
    'failed discovery blocks a new request until successful refresh',
    () async {
      final fixture = f.Fixture();
      final c = fixture.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      expect(c.canCreate, isTrue);
      fixture.remote.listError = _offline;
      await c.loadJobs();
      expect(c.canCreate, isFalse);
      expect(await c.create(), isNull);
      expect(fixture.remote.createKeys, isEmpty);
      fixture.remote.listError = null;
      await c.loadJobs();
      expect(c.canCreate, isTrue);
    },
  );

  for (final locale in Planext4uLocalizations.supportedLocales) {
    final strings = Planext4uLocalizations(locale);
    final copy = strings.accountExport;
    test('${locale.languageCode} has complete export notice resources', () {
      expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
      for (final key in AccountExportText.values) {
        final text = copy(key, value: '123');
        expect(text, isNotEmpty);
        expect(text, isNot(contains('{value}')));
        if (locale.languageCode != 'en') {
          expect(
            text,
            isNot(
              const Planext4uLocalizations(
                Locale('en'),
              ).accountExport(key, value: '123'),
            ),
          );
        }
      }
    });

    testWidgets('${locale.languageCode} shows translated live progress', (
      tester,
    ) async {
      _smallView(tester);
      final fixture = f.Fixture();
      fixture.remote.detailWait = Completer<AccountExportJob>();
      final c = fixture.controller();
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c, locale, detail: true));
      await tester.pump();
      expect(c.progress, AccountExportProgress.checkStatus);
      expect(
        find.text(copy(AccountExportText.progressCheckStatus)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      fixture.remote.detailWait!.complete(fixture.remote.current);
      await tester.pumpAndSettle();
      expect(c.progress, isNull);
      expect(
        find.text(copy(AccountExportText.progressCheckStatus)),
        findsNothing,
      );
      expect(fixture.remote.downloads, 0);
      expect(fixture.saver.calls, 0);
    });

    testWidgets(
      '${locale.languageCode} recovers lost request without another key',
      (tester) async {
        _smallView(tester);
        final fixture = f.Fixture();
        fixture.remote.loseCreate = true;
        final c = fixture.controller();
        addTearDown(c.dispose);
        await tester.pumpWidget(_app(c, locale));
        await tester.pumpAndSettle();
        final request = find.byKey(const ValueKey('create-data-export'));
        await tester.scrollUntilVisible(request, 350, maxScrolls: 30);
        await tester.pumpAndSettle();
        await tester.tap(request);
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountExportText.requestUnconfirmed)),
          findsOneWidget,
        );
        _noticeVisible(tester);
        final original = (await fixture.store().readCommand())!;
        fixture.remote.loseCreate = false;
        final recover = find.byKey(const ValueKey('recover-export-request'));
        await tester.scrollUntilVisible(recover, 350, maxScrolls: 30);
        await tester.pumpAndSettle();
        await tester.ensureVisible(recover);
        await tester.pumpAndSettle();
        await tester.tap(recover);
        await tester.pumpAndSettle();
        expect(fixture.remote.createKeys, [original.key, original.key]);
        expect(await fixture.store().readCommand(), isNull);
        expect(find.byType(AccountExportJobScreen), findsOneWidget);
        expect(fixture.remote.downloads, 0);
        expect(fixture.saver.calls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    for (final rejected in [false, true]) {
      testWidgets(
        '${locale.languageCode} reveals scrolled ${rejected ? 'authority rejection' : 'temporary failure'}',
        (tester) async {
          _smallView(tester);
          final fixture = f.Fixture();
          fixture.remote.current = viewport.largeJob();
          final c = fixture.controller();
          addTearDown(c.dispose);
          await tester.pumpWidget(_app(c, locale, detail: true));
          await tester.pumpAndSettle();
          final sections = find.text(strings.showDataSections);
          await tester.scrollUntilVisible(sections, 350, maxScrolls: 30);
          await tester.pumpAndSettle();
          await tester.tap(sections);
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView), const Offset(0, -4000));
          await tester.pumpAndSettle();
          final scroll = tester
              .widget<ListView>(find.byType(ListView))
              .controller!;
          expect(scroll.offset, greaterThan(1000));
          fixture.remote.detailError = rejected ? _rejected : _offline;
          await tester.tap(
            find.byKey(const ValueKey('check-export-status-appbar')),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(
              copy(
                rejected
                    ? AccountExportText.reauthRequired
                    : AccountExportText.detailFailed,
              ),
            ),
            findsOneWidget,
          );
          _noticeVisible(tester);
          expect(find.textContaining(_privateDetail), findsNothing);
          expect(c.jobFor(f.jobId), rejected ? isNull : isNotNull);
          if (rejected) {
            expect(
              find.byKey(const ValueKey('save-data-export')),
              findsNothing,
            );
          }
          expect(fixture.remote.downloads, 0);
          expect(fixture.saver.calls, 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

Widget _app(AccountExportController c, Locale locale, {bool detail = false}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: Planext4uLocalizations.supportedLocales,
      localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
      home: detail
          ? AccountExportJobScreen(controller: c, jobId: f.jobId)
          : AccountExportsScreen(controller: c),
    );

void _smallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 960);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void _noticeVisible(WidgetTester tester) {
  final notice = find
      .byKey(const ValueKey('account-export-notice'))
      .hitTestable();
  expect(notice, findsOneWidget);
  expect(tester.getTopLeft(notice).dy, greaterThanOrEqualTo(0));
  expect(tester.getBottomRight(notice).dy, lessThanOrEqualTo(960));
  expect(tester.takeException(), isNull);
}
