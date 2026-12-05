import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/prepare_admob_release.dart';

Map<String, String> approvedSyntheticInputs() => {
  'RELEASE_APP': 'customer',
  'P4U_ADMOB_ANDROID_APP_ID': 'ca-app-pub-1234567890123456~1234567890',
  'P4U_ADMOB_ANDROID_APPROVED_APP_ID': 'ca-app-pub-1234567890123456~1234567890',
  'P4U_ADMOB_IOS_APP_ID': 'ca-app-pub-1234567890123456~1234567891',
  'P4U_ADMOB_IOS_APPROVED_APP_ID': 'ca-app-pub-1234567890123456~1234567891',
};

void main() {
  test('customer requires both actual and independent approved native IDs', () {
    expect(
      validateCustomerAdMobReleaseInputs(approvedSyntheticInputs()),
      isEmpty,
    );
    for (final key in customerAdMobReleaseKeys) {
      final errors = validateCustomerAdMobReleaseInputs(
        approvedSyntheticInputs()..remove(key),
      );
      expect(errors.join(), contains(key));
      expect(errors.join(), isNot(contains('ca-app-pub-1234567890123456')));
    }
    for (final platform in ['ANDROID', 'IOS']) {
      final values = approvedSyntheticInputs()
        ..['P4U_ADMOB_${platform}_APPROVED_APP_ID'] =
            'ca-app-pub-1234567890123456~9999999999';
      expect(validateCustomerAdMobReleaseInputs(values), isNotEmpty);
    }
  });
  test('samples, malformed IDs and configuration injection fail closed', () {
    for (final value in [
      'ca-app-pub-3940256099942544~3347511713',
      'ca-app-pub-3940256099942544~1458002511',
      'ca-app-pub-1~1234567890',
      'ca-app-pub-1234567890123456/1234567890',
      'ca-app-pub-1234567890123456~1234567890\nP4U_ADMOB_APPROVED = YES',
      'ca-app-pub-1234567890123456~1234567890\n',
      r'$(MALICIOUS_SETTING)',
    ]) {
      final values = approvedSyntheticInputs()
        ..['P4U_ADMOB_IOS_APP_ID'] = value
        ..['P4U_ADMOB_IOS_APPROVED_APP_ID'] = value;
      expect(
        validateCustomerAdMobReleaseInputs(values),
        isNotEmpty,
        reason: value,
      );
    }
  });
  test(
    'vendor and rider require no advertising config and create no files',
    () async {
      final temp = await Directory.systemTemp.createTemp('p4u-admob-role-');
      addTearDown(() => temp.delete(recursive: true));
      for (final role in ['vendor', 'rider']) {
        expect(
          validateCustomerAdMobReleaseInputs({'RELEASE_APP': role}),
          isEmpty,
        );
        expect(
          await prepareCustomerAdMobRelease({
            'RELEASE_APP': role,
          }, workspaceRoot: temp),
          isNull,
        );
      }
      expect(temp.listSync(), isEmpty);
      expect(
        validateCustomerAdMobReleaseInputs({'RELEASE_APP': '../customer'}),
        isNotEmpty,
      );
    },
  );
  test(
    'validated synthetic preparation is atomic, exact and contains no signing material',
    () async {
      final temp = await Directory.systemTemp.createTemp('p4u-admob-prep-');
      addTearDown(() => temp.delete(recursive: true));
      final directory = await Directory(
        '${temp.path}/apps/customer/ios/Flutter',
      ).create(recursive: true);
      final values = approvedSyntheticInputs()
        ..['ANDROID_KEYSTORE_PASSWORD'] = 'synthetic-private-must-not-copy';
      final file = await prepareCustomerAdMobRelease(
        values,
        workspaceRoot: temp,
      );
      final content = await file!.readAsString();
      expect(
        content,
        contains('P4U_ADMOB_APP_ID = ${values['P4U_ADMOB_IOS_APP_ID']}'),
      );
      expect(content, contains('P4U_ADMOB_APPROVED = YES'));
      expect(
        content,
        contains(
          'P4U_ADMOB_APPROVED_APP_ID = ${values['P4U_ADMOB_IOS_APPROVED_APP_ID']}',
        ),
      );
      expect(content, isNot(contains('synthetic-private-must-not-copy')));
      expect(
        directory.listSync().where((v) => v.path.contains('.tmp-')),
        isEmpty,
      );
      final invalid = approvedSyntheticInputs()
        ..remove('P4U_ADMOB_ANDROID_APPROVED_APP_ID');
      await expectLater(
        prepareCustomerAdMobRelease(invalid, workspaceRoot: temp),
        throwsArgumentError,
      );
      expect(await file.readAsString(), content);
    },
  );
}
