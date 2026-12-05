import 'package:flutter_test/flutter_test.dart';
import '../../../tool/validate_toolchain.dart';

void main() {
  test('golden acceptance requires the pinned Flutter and matching Dart', () {
    expect(
      validateToolchain(
        expectedFlutter: '3.41.4',
        actualFlutter: '3.41.4',
        flutterDart: '3.11.1',
        executingDart: '3.11.1 (stable)',
      ),
      isEmpty,
    );
    expect(
      validateToolchain(
        expectedFlutter: '3.41.4',
        actualFlutter: '3.47.9',
        flutterDart: '3.13.7',
        executingDart: '3.13.7 (stable)',
      ),
      hasLength(1),
    );
    expect(
      validateToolchain(
        expectedFlutter: '3.41.4',
        actualFlutter: '3.41.4',
        flutterDart: '3.11.1',
        executingDart: '3.13.7 (stable)',
      ),
      hasLength(1),
    );
  });
}
