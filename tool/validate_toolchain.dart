import 'dart:convert';
import 'dart:io';

List<String> validateToolchain({
  required String expectedFlutter,
  required String actualFlutter,
  required String flutterDart,
  required String executingDart,
}) {
  final failures = <String>[];
  if (actualFlutter != expectedFlutter) {
    failures.add(
      'Flutter $expectedFlutter is required; found $actualFlutter. '
      'Use the SDK pinned by .fvmrc before validating or updating goldens.',
    );
  }
  String version(String text) => text.trim().split(RegExp(r'\s+')).first;
  if (version(flutterDart) != version(executingDart)) {
    failures.add(
      'Dart and Flutter come from different SDKs. Put the pinned Flutter bin '
      'directory first in PATH and rerun verification.',
    );
  }
  return failures;
}

void main() {
  try {
    final pin =
        jsonDecode(File('.fvmrc').readAsStringSync()) as Map<String, Object?>;
    final expected = pin['flutter'];
    if (expected is! String || expected.trim().isEmpty) {
      throw const FormatException('Missing Flutter pin.');
    }
    final result = Process.runSync('flutter', ['--version', '--machine']);
    if (result.exitCode != 0) {
      throw const ProcessException('flutter', ['--version', '--machine']);
    }
    final actual = jsonDecode(result.stdout as String) as Map<String, Object?>;
    final failures = validateToolchain(
      expectedFlutter: expected,
      actualFlutter: actual['frameworkVersion']! as String,
      flutterDart: actual['dartSdkVersion']! as String,
      executingDart: Platform.version,
    );
    if (failures.isNotEmpty) {
      failures.forEach(stderr.writeln);
      exitCode = 1;
      return;
    }
    stdout.writeln('Validated pinned Flutter/Dart toolchain ($expected).');
  } catch (_) {
    stderr.writeln(
      'Cannot validate the Flutter toolchain. Run from the workspace root '
      'with the pinned SDK on PATH and a valid .fvmrc.',
    );
    exitCode = 1;
  }
}
