import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

SocialAvatarUploader createNativeSocialAvatarUploader({
  required PrivateMediaUploads uploads,
  required OnboardingDocumentStore pendingAvatars,
  ImagePicker? picker,
}) => ApiSocialAvatarUploader(
  uploads: uploads,
  captureSource: ImagePickerSocialAvatarCapture(picker: picker),
  pendingAvatars: pendingAvatars,
);

final class ImagePickerSocialAvatarCapture
    implements SocialAvatarCaptureSource {
  ImagePickerSocialAvatarCapture({
    ImagePicker? picker,
    Future<XFile?> Function()? takePhoto,
  }) : _picker = picker ?? ImagePicker(),
       _takePhoto = takePhoto;
  final ImagePicker _picker;
  final Future<XFile?> Function()? _takePhoto;
  @override
  Future<SocialAvatarCapture?> capture() async {
    ui.Codec? codec;
    ui.Image? image;
    XFile? captured;
    try {
      // An interrupted capture has no purpose-bound byte receipt. Request a
      // new explicit photo rather than reusing another flow's lost picker file.
      final file = _takePhoto != null
          ? await _takePhoto()
          : await _picker.pickImage(
              source: ImageSource.camera,
              preferredCameraDevice: CameraDevice.front,
              imageQuality: 85,
              maxWidth: 512,
              maxHeight: 512,
              requestFullMetadata: false,
            );
      if (file == null) return null;
      captured = file;
      final input = await file.readAsBytes();
      if (input.isEmpty || input.length > 5 << 20) {
        throw const FormatException('Invalid avatar image.');
      }
      codec = await ui.instantiateImageCodec(input);
      final frame = await codec.getNextFrame();
      image = frame.image;
      if (image.width < 1 ||
          image.height < 1 ||
          image.width > 4096 ||
          image.height > 4096) {
        throw const FormatException('Invalid avatar dimensions.');
      }
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null || bytes.lengthInBytes > 5 << 20) {
        throw const FormatException('Invalid avatar image.');
      }
      return SocialAvatarCapture(
        bytes: Uint8List.fromList(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        ),
        contentType: 'image/png',
        width: image.width,
        height: image.height,
      );
    } on PlatformException {
      throw StateError(
        'Camera permission is required to take a profile photo.',
      );
    } catch (_) {
      throw StateError(
        'The profile photo could not be read. Take another photo.',
      );
    } finally {
      image?.dispose();
      codec?.dispose();
      // Camera output belongs to this capture. Remove only an owned temporary
      // file; never delete a library/original path returned outside app cache.
      if (!kIsWeb && captured != null && captured.path.isNotEmpty) {
        try {
          final file = File(captured.path);
          if (await file.exists()) {
            final root = await Directory.systemTemp.resolveSymbolicLinks();
            final path = await file.resolveSymbolicLinks();
            if (path.startsWith('$root${Platform.pathSeparator}')) {
              await file.delete();
            }
          }
        } catch (_) {}
      }
    }
  }
}
