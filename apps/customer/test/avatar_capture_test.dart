import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:planext4u_customer/avatar_capture.dart';

Future<Uint8List> _photo() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xff225588), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(3, 2);
  try {
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    return Uint8List.fromList(
      encoded!.buffer.asUint8List(encoded.offsetInBytes, encoded.lengthInBytes),
    );
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'actual decoded photo supplies dimensions and normalized PNG bytes',
    () async {
      final bytes = await _photo();
      final source = ImagePickerSocialAvatarCapture(
        takePhoto: () async =>
            XFile.fromData(bytes, name: 'avatar.png', mimeType: 'image/png'),
      );
      final captured = await source.capture();
      expect(captured, isNotNull);
      expect(captured!.width, 3);
      expect(captured.height, 2);
      expect(captured.contentType, 'image/png');
      final codec = await ui.instantiateImageCodec(captured.bytes);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 3);
      expect(frame.image.height, 2);
      frame.image.dispose();
      codec.dispose();
    },
  );
  test('cancelled capture returns no file or fabricated avatar', () async {
    final source = ImagePickerSocialAvatarCapture(takePhoto: () async => null);
    expect(await source.capture(), isNull);
  });
  test('invalid camera bytes fail before upload', () async {
    final source = ImagePickerSocialAvatarCapture(
      takePhoto: () async =>
          XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'bad.png'),
    );
    await expectLater(source.capture(), throwsStateError);
  });
  test('owned temporary camera bytes are removed after decoding', () async {
    final directory = await Directory.systemTemp.createTemp(
      'p4u-avatar-capture-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/capture.png');
    await file.writeAsBytes(await _photo());
    final source = ImagePickerSocialAvatarCapture(
      takePhoto: () async => XFile(file.path),
    );
    expect(await source.capture(), isNotNull);
    expect(await file.exists(), isFalse);
  });
}
