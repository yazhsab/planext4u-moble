import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test('account privacy controller fails closed and can retry', () async {
    final remote = _AccountPrivacyRemote()..fail = true;
    final controller = AccountPrivacyController(remote);

    expect(await controller.exportAccountData(), isNull);
    expect(controller.state.status, AccountPrivacyStatus.failure);
    expect(controller.state.message, contains('could not be generated'));
    expect(controller.state.summaryNotice, AccountSummaryNotice.unavailable);

    remote.fail = false;
    expect(await controller.exportAccountData(), isNotNull);
    expect(controller.state.status, AccountPrivacyStatus.ready);
    expect(controller.state.summaryNotice, AccountSummaryNotice.generated);
    expect(remote.exportCalls, 2);
  });

  test(
    'summary failures distinguish authentication without exposing server text',
    () async {
      final remote = _LifecycleRemote();
      final controller = AccountPrivacyController(remote);
      addTearDown(controller.dispose);
      await controller.loadDeletionStatus();
      for (final failure in <ApiFailure>[
        const ApiAuthenticationFailure(
          code: 'SESSION_EXPIRED',
          message: 'private backend detail',
          correlationId: 'test',
        ),
        const ApiUnknownFailure(
          code: 'EXPIRED',
          message: 'private backend detail',
          correlationId: 'test',
          retryable: false,
          statusCode: 401,
        ),
        const ApiAuthorizationFailure(
          code: 'FORBIDDEN',
          message: 'private backend detail',
          correlationId: 'test',
          statusCode: 403,
        ),
        const ApiDependencyFailure(
          code: 'UNAVAILABLE',
          message: 'private backend detail',
          correlationId: 'test',
          retryable: true,
        ),
      ]) {
        remote.exportError = failure;
        expect(await controller.exportAccountData(), isNull);
        expect(
          controller.state.summaryNotice,
          failure is ApiAuthenticationFailure || failure.statusCode == 401
              ? AccountSummaryNotice.signInRequired
              : AccountSummaryNotice.unavailable,
        );
        expect(
          controller.state.message,
          isNot(contains('private backend detail')),
        );
        expect(controller.state.deletionStatusLoaded, isTrue);
        controller.clearMessage();
        expect(controller.state.message, isNull);
        expect(controller.state.summaryNotice, isNull);
      }
    },
  );

  test(
    'an unknown deletion outcome requires a fresh status before retry',
    () async {
      final remote = _LifecycleRemote();
      final controller = AccountPrivacyController(
        remote,
        clock: () => remote.now,
      );
      addTearDown(controller.dispose);

      await controller.loadDeletionStatus();
      expect(controller.canRequestDeletion, isTrue);
      remote.statusUnavailable = true;
      await controller.loadDeletionStatus();
      expect(controller.canRequestDeletion, isFalse);
      expect(await controller.requestAccountDeletion(''), isNull);
      expect(remote.deletionReasons, isEmpty);

      remote.statusUnavailable = false;
      await controller.loadDeletionStatus();
      remote.loseScheduleAcknowledgement = true;
      expect(await controller.requestAccountDeletion('optional'), isNull);
      expect(
        controller.state.deletionNotice,
        AccountDeletionNotice.scheduleUnconfirmed,
      );
      expect(controller.canRequestDeletion, isFalse);
      expect(await controller.requestAccountDeletion('optional'), isNull);
      expect(remote.deletionReasons, ['optional']);

      await controller.loadDeletionStatus();
      expect(controller.state.deletionRequest?.id, remote.current?.id);
      expect(controller.canCancelDeletion, isTrue);
      remote.now = remote.current!.effectiveAt;
      expect(controller.canCancelDeletion, isFalse);
      expect(
        await controller.cancelAccountDeletion(remote.current!.id),
        isNull,
      );
      expect(remote.cancelCalls, 0);
    },
  );

  testWidgets('Tamil cancellation is usable at 320 px and 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = _LifecycleRemote();
    await remote.requestAccountDeletion('');
    final controller = AccountPrivacyController(
      remote,
      clock: () => remote.now,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ta'),
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: AccountPrivacyScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('கணக்குத் தனியுரிமை'), findsOneWidget);
    final keep = find.byKey(const ValueKey('cancel-account-deletion'));
    await tester.scrollUntilVisible(keep, 240);
    await tester.ensureVisible(keep);
    await tester.pumpAndSettle();
    expect(
      find.textContaining(RegExp(r'\d{2}:\d{2}:\d{2} UTC[+−]\d{2}:\d{2}')),
      findsOneWidget,
    );
    await tester.tap(keep);
    await tester.pumpAndSettle();
    expect(find.text('உங்கள் கணக்கை வைத்திருக்கவா?'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'cancellation dialog');
    await tester.tap(
      find.byKey(const ValueKey('confirm-cancel-account-deletion')),
    );
    await tester.pumpAndSettle();
    expect(remote.cancelCalls, 1);
    expect(controller.state.deletionRequest?.status, 'CANCELLED');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'privacy screen exports and requires exact deletion confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _AccountPrivacyRemote();
      final controller = AccountPrivacyController(remote);

      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('export-account-data')),
        250,
      );
      await tester.tap(find.byKey(const ValueKey('export-account-data')));
      await tester.pumpAndSettle();
      expect(find.text('Account data summary'), findsOneWidget);
      expect(find.textContaining('private-device'), findsNothing);
      expect(find.text('Sessions: 2'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('request-account-deletion')),
        250,
      );
      await tester.tap(find.byKey(const ValueKey('request-account-deletion')));
      await tester.pumpAndSettle();
      final confirmButton = find.byKey(
        const ValueKey('confirm-account-deletion'),
      );
      expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('account-deletion-confirmation')),
        'delete my account',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('account-deletion-confirmation')),
        'DELETE MY ACCOUNT',
      );
      await tester.enterText(
        find.byKey(const ValueKey('account-deletion-reason')),
        'No longer needed',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(confirmButton).onPressed, isNotNull);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(remote.deletionReasons, ['No longer needed']);
      expect(find.textContaining('Deletion scheduled for'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in Planext4uLocalizations.supportedLocales) {
    testWidgets(
      '${locale.languageCode} privacy summary fits 320 px at 200% text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final remote = _AccountPrivacyRemote();
        final controller = AccountPrivacyController(remote);
        addTearDown(controller.dispose);
        final copy = Planext4uLocalizations(locale).accountPrivacy;
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            home: AccountPrivacyScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(copy(AccountPrivacyText.headline)), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('export-account-data')),
          200,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('export-account-data')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('export-account-data')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('export-account-data')));
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountPrivacyText.summaryTitle)),
          findsOneWidget,
        );
        expect(
          find.text(copy(AccountPrivacyText.sessions, value: '2')),
          findsOneWidget,
        );
        expect(find.textContaining('private-device'), findsNothing);
        expect(remote.exportCalls, 1);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountPrivacyText.summaryGenerated)),
          findsOneWidget,
        );
        remote.exportError = const ApiDependencyFailure(
          code: 'UNAVAILABLE',
          message: 'private backend detail',
          correlationId: 'test',
          retryable: true,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('export-account-data')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('export-account-data')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('export-account-data')));
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountPrivacyText.summaryUnavailable)),
          findsOneWidget,
        );
        expect(find.textContaining('private backend detail'), findsNothing);
        remote.exportError = const ApiAuthenticationFailure(
          code: 'EXPIRED',
          message: 'private backend detail',
          correlationId: 'test',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('export-account-data')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('export-account-data')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('export-account-data')));
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountPrivacyText.summarySignInRequired)),
          findsOneWidget,
        );
        controller.clearMessage();
        await tester.pumpAndSettle();
        expect(
          find.text(copy(AccountPrivacyText.summarySignInRequired)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('privacy screen fits a narrow device at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: AccountPrivacyScreen(
          controller: AccountPrivacyController(_AccountPrivacyRemote()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (var index = 0; index < 4; index++) {
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}

class _AccountPrivacyRemote implements AccountPrivacyRemote {
  bool fail = false;
  Object? exportError;
  int exportCalls = 0;
  final List<String> deletionReasons = [];

  @override
  Future<AccountDataExport> exportAccountData() async {
    exportCalls += 1;
    if (exportError case final error?) throw error;
    if (fail) throw StateError('offline');
    return AccountDataExport(
      generatedAt: DateTime.utc(2026, 9, 1),
      identityId: 'identity-redacted',
      sessionCount: 2,
      consentCount: 3,
    );
  }

  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) async {
    if (fail) throw StateError('offline');
    deletionReasons.add(reason);
    return AccountDeletionRequest(
      id: 'deletion-request-001',
      status: 'SCHEDULED',
      requestedAt: DateTime.utc(2026, 9, 1),
      effectiveAt: DateTime.utc(2026, 10, 1),
    );
  }
}

final class _LifecycleRemote extends _AccountPrivacyRemote
    implements AccountDeletionLifecycleRemote {
  DateTime now = DateTime.utc(2026, 9, 1, 14, 25, 36);
  AccountDeletionRequest? current;
  bool statusUnavailable = false;
  bool loseScheduleAcknowledgement = false;
  int cancelCalls = 0;

  @override
  Future<AccountDeletionRequest?> currentAccountDeletion() async {
    if (statusUnavailable) throw StateError('status unavailable');
    return current;
  }

  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) async {
    deletionReasons.add(reason);
    final result = AccountDeletionRequest(
      id: 'lifecycle-request',
      status: 'SCHEDULED',
      requestedAt: now,
      effectiveAt: now.add(const Duration(days: 30)),
    );
    current = result;
    if (loseScheduleAcknowledgement) throw StateError('lost acknowledgement');
    return result;
  }

  @override
  Future<AccountDeletionRequest> cancelAccountDeletion(String requestId) async {
    cancelCalls++;
    final cancelled = AccountDeletionRequest(
      id: requestId,
      status: 'CANCELLED',
      requestedAt: current!.requestedAt,
      effectiveAt: current!.effectiveAt,
    );
    current = cancelled;
    return cancelled;
  }
}
