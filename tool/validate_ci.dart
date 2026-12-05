import 'dart:convert';
import 'dart:io';

void main() {
  if (!File('tool/validate_toolchain.dart').existsSync() ||
      !File(
        'pubspec.yaml',
      ).readAsStringSync().contains('- dart tool/validate_toolchain.dart')) {
    stderr.writeln(
      'Workspace verification must enforce the pinned Flutter/Dart toolchain.',
    );
    exitCode = 1;
    return;
  }
  final failures = <String>[];
  // The customer-only current Ads SDK requires API37/AGP9; other apps keep
  // their previously validated toolchain. Never silently widen all roles.
  for (final app in ['customer', 'vendor', 'rider']) {
    final settings = _read('apps/$app/android/settings.gradle.kts');
    final wrapper = _read(
      'apps/$app/android/gradle/wrapper/gradle-wrapper.properties',
    );
    _expect(
      failures,
      settings,
      app == 'customer' ? 'version "9.1.1"' : 'version "8.11.1"',
      '$app AGP exact compatibility pin',
    );
    _expect(
      failures,
      wrapper,
      app == 'customer' ? 'gradle-9.3.1-all.zip' : 'gradle-8.14-all.zip',
      '$app Gradle exact compatibility pin',
    );
  }
  final mobile = _read('.github/workflows/mobile-ci.yml');
  final smoke = _read('.github/workflows/staging-smoke.yml');
  final security = _read('.github/workflows/mobile-security.yml');
  final release = _read('.github/workflows/mobile-release.yml');
  final version =
      (jsonDecode(_read('.fvmrc')) as Map<String, Object?>)['flutter'];
  for (final workflow in [mobile, security, release]) {
    _expect(failures, workflow, 'FLUTTER_VERSION: $version', 'Flutter SDK pin');
  }
  _expect(
    failures,
    smoke,
    'flutter-version: $version',
    'staging Flutter SDK pin',
  );
  final integration = _read(
    'apps/customer/integration_test/customer_vertical_slice_test.dart',
  );
  final vendorIntegration = _read(
    'apps/vendor/integration_test/vendor_phase4_test.dart',
  );
  final riderIntegration = _read(
    'apps/rider/integration_test/rider_phase4_test.dart',
  );
  final root = _read('pubspec.yaml');

  for (final required in [
    'FLUTTER_VERSION: 3.41.4',
    'dart run melos run verify',
    'app: [customer, vendor, rider]',
    '--flavor development',
    '--flavor staging',
    '--flavor production',
    'flutter clean',
    'app-production-debug.apk',
    'runs-on: macos-26',
    'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1',
    'MOB-E2E-001/002/003/004/005/006/007/008 Android emulator (2 GB)',
    'Enable KVM acceleration',
    'test -r /dev/kvm && test -w /dev/kvm',
    'customer_vertical_slice_test.dart',
    'vendor_phase4_test.dart',
    'rider_phase4_test.dart',
    '-memory 2048',
  ]) {
    _expect(failures, mobile, required, 'mobile CI');
  }
  for (final required in [
    'environment: staging',
    'customer, vendor and rider staging readiness',
    'tool/staging_smoke.dart',
    'vars.STAGING_API_BASE_URL',
    'vars.STAGING_FIREBASE_API_KEY',
    'secrets.STAGING_CUSTOMER_FIREBASE_REFRESH_TOKEN',
    'secrets.STAGING_VENDOR_FIREBASE_REFRESH_TOKEN',
    'secrets.STAGING_RIDER_FIREBASE_REFRESH_TOKEN',
  ]) {
    _expect(failures, smoke, required, 'staging smoke');
  }
  for (final required in [
    'tool/security_audit.dart',
    'tool/validate_phase3_release.dart',
    'google/osv-scanner-action/osv-scanner-action@baa4139e56d6312335d899e6ba045fa16d1d3d0b',
    'gitleaks/gitleaks-action@e0c47f4f8be36e29cdc102c57e68cb5cbf0e8d1e',
  ]) {
    _expect(failures, security, required, 'mobile security');
  }
  for (final required in [
    'environment: production',
    'dart run tool/prepare_admob_release.dart',
    'P4U_ADMOB_ANDROID_APP_ID',
    'P4U_ADMOB_ANDROID_APPROVED_APP_ID',
    'P4U_ADMOB_IOS_APP_ID',
    'P4U_ADMOB_IOS_APPROVED_APP_ID',
    'AdMob-Protected.xcconfig',
    'flutter build appbundle',
    'flutter build ipa',
    'actions/attest-build-provenance@977bb373ede98d70efdf65b84cb5f73e068dcc2a',
    'Store promotion is deliberately manual',
  ]) {
    _expect(failures, release, required, 'protected mobile release');
  }
  for (final required in [
    'MOB-P2-XROLE-001',
    "role: 'customer'",
    "role: 'vendor'",
    "role: 'rider'",
    '/v1/vendor/queue',
    '/v1/rider/offers',
  ]) {
    _expect(
      failures,
      _read('tool/staging_smoke.dart'),
      required,
      'Phase 2 staging smoke',
    );
  }
  for (final stage in ['consent', 'login', 'location', 'home', 'catalog']) {
    _expect(failures, integration, stage, 'MOB-E2E-001');
  }
  for (final required in [
    'MOB-E2E-002',
    'MOB-E2E-003',
    'successes / 100',
    'walletValue.reconciles',
  ]) {
    _expect(failures, integration, required, 'Phase 3 mobile E2E');
  }
  for (final required in [
    'MOB-E2E-004',
    'slot_lock',
    'payment',
    'reschedule',
    'START_OTP_REQUIRED',
    'completion_evidence',
    'confirm_completion',
  ]) {
    _expect(failures, integration, required, 'Phase 4 service booking E2E');
  }
  for (final required in [
    'MOB-E2E-005',
    'server_price',
    'restaurant_READY',
    'dispatch_RIDER_ASSIGNED',
    'timeout_refund',
    'chatExpiresAfterDelivery',
  ]) {
    _expect(failures, integration, required, 'Phase 4 food E2E');
  }
  for (final required in [
    'MOB-E2E-006',
    'private_documents',
    'field_visit_passed',
    'admin_approval',
    'inventory_revision',
    'settlement-v1',
  ]) {
    _expect(failures, vendorIntegration, required, 'Phase 4 vendor E2E');
  }
  for (final required in [
    'MOB-E2E-007',
    'atomic_accept_conflict',
    'pickup_response_lost',
    'pickup_original_request_replayed',
    'pod_photo_otp',
    'chat_redaction',
    'rider-commission-v1',
  ]) {
    _expect(failures, riderIntegration, required, 'Phase 4 rider E2E');
  }
  for (final required in [
    'MOB-E2E-008',
    'ranked_feed',
    'revisioned_like',
    'nested_comment_guard',
    'moderation_report',
    'pending_review',
  ]) {
    _expect(failures, integration, required, 'Phase 5 Socio trust E2E');
  }
  _expect(failures, root, 'dart run tool/validate_ci.dart', 'root gate');
  _expect(
    failures,
    root,
    'dart run tool/security_audit.dart',
    'root security gate',
  );
  _expect(
    failures,
    root,
    'dart run tool/validate_phase3_release.dart',
    'root Phase 3 gate',
  );

  for (final workflow in {
    'mobile CI': mobile,
    'staging smoke': smoke,
    'mobile security': security,
    'protected mobile release': release,
  }.entries) {
    for (final line in workflow.value.split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('- uses:') && !trimmed.startsWith('uses:')) {
        continue;
      }
      final reference = trimmed
          .substring(trimmed.indexOf('uses:') + 'uses:'.length)
          .trim()
          .split(RegExp(r'\s+'))
          .first;
      final revision = reference.split('@').last;
      if (!RegExp(r'^[a-f0-9]{40}$').hasMatch(revision)) {
        failures.add('${workflow.key} action is not commit-pinned: $reference');
      }
    }
  }

  final combined = '$mobile\n$smoke\n$security\n$release';
  for (final prohibited in [
    'admin@planext4u.com',
    'Planext@2026',
    'BEGIN PRIVATE KEY',
  ]) {
    if (combined.contains(prohibited)) {
      failures.add('CI contains prohibited credential material.');
    }
  }
  if (failures.isNotEmpty) {
    failures.forEach(stderr.writeln);
    exitCode = 1;
    return;
  }
  stdout.writeln('Validated clean-checkout mobile CI and staging smoke gates.');
}

String _read(String path) {
  final file = File(path);
  return file.existsSync() ? file.readAsStringSync() : '';
}

void _expect(
  List<String> failures,
  String content,
  String expected,
  String context,
) {
  if (!content.contains(expected)) failures.add('$context missing: $expected');
}
