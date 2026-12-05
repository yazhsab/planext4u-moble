import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'account_exports_test.dart' as f;

AccountExportJob largeJob({int complete = 120}) => AccountExportJob.fromJson({
  ...f.jobJson(status: complete == 120 ? 'READY' : 'RUNNING'),
  'datasets': [
    for (var i = 0; i < 120; i++)
      {
        'id': 'identity.section_$i',
        'schema_version': '1',
        'status': i < complete ? 'COMPLETE' : 'PENDING',
        'record_count': i < complete ? 1 : 0,
        'page_count': i < complete ? 1 : 0,
      },
  ],
});
Widget host(
  AccountExportController c, {
  GlobalKey<NavigatorState>? navigatorKey,
}) => MaterialApp(
  navigatorKey: navigatorKey,
  home: AccountExportJobScreen(controller: c, jobId: f.jobId),
);

void main() {
  testWidgets(
    'expired job labels its future original expiry without offering download',
    (tester) async {
      final fixture = f.Fixture();
      fixture.remote.current = f.job(status: 'EXPIRED');
      final original = fixture.remote.current.expiresAt;
      expect(original.isAfter(fixture.now), isTrue);
      final c = fixture.controller();
      addTearDown(c.dispose);
      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AccountExportJobScreen));
      final date = formatLocalInstant(context, original);
      expect(find.text('Original expiry $date'), findsOneWidget);
      expect(date, contains(RegExp(r'\d{2}:\d{2}:\d{2} UTC[+−]\d{2}:\d{2}')));
      expect(find.textContaining('Available until'), findsNothing);
      expect(find.textContaining('This export has expired.'), findsOneWidget);
      expect(find.byKey(const ValueKey('save-data-export')), findsNothing);
      expect(c.jobFor(f.jobId)!.expiresAt, original);
      expect(fixture.remote.downloads, 0);
      expect(fixture.saver.calls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      '120 sections keep status and coverage in the first viewport at scale $scale',
      (tester) async {
        final fixture = f.Fixture();
        fixture.remote.current = largeJob();
        final c = fixture.controller();
        addTearDown(c.dispose);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(host(c));
        await tester.pumpAndSettle();
        final check = find.byKey(const ValueKey('check-export-status'));
        final coverage = find.byKey(const ValueKey('export-overall-coverage'));
        for (final item in [check, coverage]) {
          expect(tester.getRect(item).top, greaterThanOrEqualTo(0));
          expect(tester.getRect(item).bottom, lessThanOrEqualTo(844));
        }
        expect(
          tester.widget<Text>(coverage).data,
          'Sections complete: 120 of 120',
        );
        expect(fixture.remote.details, 1);
        await tester.tap(check);
        await tester.pumpAndSettle();
        expect(fixture.remote.details, 2);
        expect(fixture.remote.createKeys, isEmpty);
        expect(fixture.remote.downloads, 0);
        expect(fixture.saver.calls, 0);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('save-data-export')),
          300,
          maxScrolls: 8,
        );
        expect(find.byKey(const ValueKey('save-data-export')), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Show data sections'),
          300,
          maxScrolls: 5,
        );
        expect(find.text('Additional data section 120'), findsNothing);
        await tester.ensureVisible(find.text('Show data sections'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show data sections'));
        await tester.pumpAndSettle();
        expect(find.text('Hide data sections'), findsOneWidget);
        expect(find.text('Additional data section 120'), findsOneWidget);
        final appbar = find.byKey(const ValueKey('check-export-status-appbar'));
        expect(tester.getRect(appbar).bottom, lessThan(120));
        await tester.tap(appbar);
        await tester.pumpAndSettle();
        expect(fixture.remote.details, 3);
        expect(fixture.remote.downloads, 0);
        expect(fixture.saver.calls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'partial coverage remains visible and expanded details reset on controller replacement',
    (tester) async {
      final a = f.Fixture(), b = f.Fixture();
      a.remote.current = largeJob(complete: 64);
      b.remote.current = largeJob(complete: 65);
      final ca = a.controller(), cb = b.controller();
      addTearDown(ca.dispose);
      addTearDown(cb.dispose);
      await tester.pumpWidget(host(ca));
      await tester.pumpAndSettle();
      expect(find.text('Sections complete: 64 of 120'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Show data sections'), 300);
      await tester.tap(find.text('Show data sections'));
      await tester.pumpAndSettle();
      expect(find.text('Additional data section 120'), findsOneWidget);
      await tester.pumpWidget(host(cb));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Show data sections'), -300);
      expect(find.text('Additional data section 120'), findsNothing);
      expect(b.remote.details, 1);
      expect(b.remote.createKeys, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'covered and disposed screens cannot refresh through an old callback',
    (tester) async {
      final fixture = f.Fixture();
      fixture.remote.current = largeJob();
      final c = fixture.controller();
      addTearDown(c.dispose);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(host(c, navigatorKey: navigator));
      await tester.pumpAndSettle();
      final callback = tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('check-export-status')),
          )
          .onPressed!;
      navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Covered')),
        ),
      );
      await tester.pumpAndSettle();
      callback();
      await tester.pumpAndSettle();
      expect(fixture.remote.details, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      callback();
      await tester.pump();
      expect(fixture.remote.details, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
