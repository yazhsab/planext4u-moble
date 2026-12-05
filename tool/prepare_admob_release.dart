import 'dart:io';

const customerAdMobReleaseKeys = [
  'P4U_ADMOB_ANDROID_APP_ID',
  'P4U_ADMOB_ANDROID_APPROVED_APP_ID',
  'P4U_ADMOB_IOS_APP_ID',
  'P4U_ADMOB_IOS_APPROVED_APP_ID',
];

bool _productionAppId(String value) {
  final match = RegExp(r'^ca-app-pub-[0-9]{16}~[0-9]{10}$').firstMatch(value);
  return match != null &&
      match.end == value.length &&
      !value.startsWith('ca-app-pub-3940256099942544');
}

/// These are protected CI environment approvals, not publisher ownership proof.
/// The backend independently verifies the actual account/app/unit association.
List<String> validateCustomerAdMobReleaseInputs(Map<String, String> values) {
  final role = values['RELEASE_APP'];
  if (role == 'vendor' || role == 'rider') return const [];
  if (role != 'customer') {
    return const ['RELEASE_APP must select customer, vendor or rider.'];
  }
  final errors = <String>[];
  for (final platform in ['ANDROID', 'IOS']) {
    final actualKey = 'P4U_ADMOB_${platform}_APP_ID';
    final approvedKey = 'P4U_ADMOB_${platform}_APPROVED_APP_ID';
    final actual = values[actualKey] ?? '';
    final approved = values[approvedKey] ?? '';
    if (!_productionAppId(actual)) {
      errors.add(
        '$actualKey must contain a production app ID; samples are denied.',
      );
    }
    if (!_productionAppId(approved) || approved != actual) {
      errors.add(
        '$approvedKey must independently match the approved production app ID.',
      );
    }
  }
  return errors;
}

/// Write only validated public iOS identifiers. No default production IDs,
/// approval flags, signing secrets, provider credentials or remote side effects.
Future<File?> prepareCustomerAdMobRelease(
  Map<String, String> values, {
  Directory? workspaceRoot,
}) async {
  final errors = validateCustomerAdMobReleaseInputs(values);
  if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
  if (values['RELEASE_APP'] != 'customer') return null;
  final root = workspaceRoot ?? Directory.current;
  final target = File(
    '${root.path}/apps/customer/ios/Flutter/AdMob-Protected.xcconfig',
  );
  if (!target.parent.existsSync()) {
    throw StateError('Customer native configuration directory is unavailable.');
  }
  final temporary = File(
    '${target.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    await temporary.writeAsString(
      '// Generated only from the protected production-customer environment.\n'
      'P4U_ADMOB_APP_ID = ${values['P4U_ADMOB_IOS_APP_ID']}\n'
      'P4U_ADMOB_APPROVED = YES\n'
      'P4U_ADMOB_APPROVED_APP_ID = ${values['P4U_ADMOB_IOS_APPROVED_APP_ID']}\n',
      flush: true,
    );
    return await temporary.rename(target.path);
  } finally {
    if (temporary.existsSync()) await temporary.delete();
  }
}

Future<void> main() async {
  final errors = validateCustomerAdMobReleaseInputs(Platform.environment);
  if (errors.isNotEmpty) {
    errors.forEach(stderr.writeln);
    exitCode = 1;
    return;
  }
  try {
    final prepared = await prepareCustomerAdMobRelease(Platform.environment);
    stdout.writeln(
      prepared == null
          ? 'Advertising release configuration is not required for this role.'
          : 'Prepared validated customer advertising release configuration.',
    );
  } catch (_) {
    stderr.writeln(
      'Customer advertising release configuration could not be prepared.',
    );
    exitCode = 1;
  }
}
