import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'account_exports_test.dart' as f;

const _unknown = 'future._internal_reference_87';
const _examples = <String, (String, String)>{
  'en': ('transaction.bank_verification', 'Bank account verification'),
  'ta': ('identity.profile', 'கணக்குச் சுயவிவரம்'),
  'hi': ('transaction.food_orders', 'खाने के ऑर्डर'),
  'te': ('transaction.bookings', 'సేవా బుకింగ్‌లు'),
  'kn': ('transaction.cash_accounts', 'ವಾಲೆಟ್ ಹಣದ ಬಾಕಿ'),
  'ml': ('media.uploads', 'മീഡിയ അപ്‌ലോഡ് ചരിത്രം'),
  'mr': ('administration.franchise_earnings', 'फ्रँचायझीची कमाई'),
  'bn': ('transaction.social_profile', 'Socio প্রোফাইল'),
  'gu': ('transaction.rider_attendance', 'રાઇડરની હાજરીના રેકોર્ડ'),
};

Map<String, Object?> _identityContract() {
  const name = 'contracts/identity.openapi.json';
  final sibling = File('../api_client/$name');
  final file = sibling.existsSync()
      ? sibling
      : File('packages/api_client/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

void main() {
  final contract = _identityContract();
  final ids = (contract['x-planext4u-account-export-dataset-ids']! as List)
      .cast<String>();
  test(
    'the published inventory is distinct and does not close the wire schema',
    () {
      expect(ids, containsAll(_examples.values.map((example) => example.$1)));
      expect(ids.toSet(), hasLength(ids.length));
      final components = contract['components']! as Map<String, Object?>;
      final schemas = components['schemas']! as Map<String, Object?>;
      final dataset =
          schemas['AccountExportDatasetProgress']! as Map<String, Object?>;
      final properties = dataset['properties']! as Map<String, Object?>;
      expect(properties['id'], {'type': 'string'});
    },
  );

  final english = const Planext4uLocalizations(Locale('en'));
  for (final locale in Planext4uLocalizations.supportedLocales) {
    final code = locale.languageCode;
    final copy = Planext4uLocalizations(locale);
    test('$code gives every published dataset a distinct translated name', () {
      expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
      final unnamed = copy.accountExport(
        AccountExportText.additionalSection,
        value: '1',
      );
      final labels = <String>{};
      for (final id in ids) {
        final label = copy.accountExportDatasetLabel(id, sectionNumber: 1);
        expect(label.trim(), isNotEmpty, reason: id);
        expect(label, isNot(anyOf(unnamed, id)), reason: id);
        if (code != 'en') {
          expect(
            label,
            isNot(english.accountExportDatasetLabel(id, sectionNumber: 1)),
            reason: id,
          );
        }
        expect(labels.add(label), isTrue, reason: '$id repeats $label');
      }
    });

    testWidgets(
      '$code displays real and future dataset progress at large text',
      (tester) async {
        final fixture = f.Fixture();
        final (exampleId, exampleLabel) = _examples[code]!;
        fixture.remote.current = AccountExportJob.fromJson({
          ...f.jobJson(status: 'RUNNING'),
          'datasets': [
            for (final id in [...ids, _unknown])
              {
                'id': id,
                'schema_version': '1',
                'status': id == _unknown ? 'COLLECTING' : 'COMPLETE',
                'record_count': id == exampleId ? 37 : 0,
                'page_count': id == _unknown ? 0 : 1,
              },
          ],
        });
        final controller = fixture.controller();
        addTearDown(controller.dispose);
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            home: AccountExportJobScreen(
              controller: controller,
              jobId: f.jobId,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(copy.sectionsComplete(ids.length, ids.length + 1)),
          findsOneWidget,
        );
        final toggle = find.text(copy.showDataSections);
        await tester.scrollUntilVisible(toggle, 300, maxScrolls: 24);
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        final example = find.text(exampleLabel);
        await tester.ensureVisible(example);
        await tester.pumpAndSettle();
        expect(example.hitTestable(), findsOneWidget);
        final tile = find.byKey(
          ValueKey(('account-export-section', exampleId)),
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.text(
              copy.accountExport(AccountExportText.records, value: '37'),
            ),
          ),
          findsOneWidget,
        );

        final future = find.byKey(
          const ValueKey(('account-export-section', _unknown)),
        );
        final unnamed = find.text(
          copy.accountExport(
            AccountExportText.additionalSection,
            value: '${ids.length + 1}',
          ),
        );
        await tester.ensureVisible(unnamed);
        await tester.pumpAndSettle();
        expect(unnamed.hitTestable(), findsOneWidget);
        expect(
          find.descendant(
            of: future,
            matching: find.text(copy.accountExport(AccountExportText.running)),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('_internal_reference_87'), findsNothing);
        expect(fixture.remote.createKeys, isEmpty);
        expect(fixture.remote.downloads, 0);
        expect(fixture.saver.calls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
