import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  onScreenshot: (name, bytes, [args]) async {
    if (!RegExp(r'^(en|ta)-[a-z-]+$').hasMatch(name) ||
        bytes.length < 8 ||
        bytes[0] != 137 ||
        bytes[1] != 80 ||
        bytes[2] != 78 ||
        bytes[3] != 71) {
      return false;
    }
    final directory = Platform.environment['FLUTTER_TEST_OUTPUTS_DIR'];
    if (directory == null || !Directory(directory).existsSync()) {
      return false;
    }
    await File('$directory/$name.png').writeAsBytes(bytes, flush: true);
    return true;
  },
);
