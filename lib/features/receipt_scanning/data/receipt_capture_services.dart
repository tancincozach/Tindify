import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

enum ReceiptImageSource { camera, gallery }

/// Capture abstraction so widget tests fake the system picker without
/// platform channels.
abstract interface class ReceiptImagePicker {
  Future<String?> pickReceiptImage(ReceiptImageSource source);

  /// Recovers a capture when Android killed the activity.
  Future<String?> retrieveLostImage();
}

class ImagePickerReceiptPicker implements ReceiptImagePicker {
  ImagePickerReceiptPicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> pickReceiptImage(ReceiptImageSource source) async {
    final file = await _picker.pickImage(
      source: source == ReceiptImageSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    return file?.path;
  }

  @override
  Future<String?> retrieveLostImage() async {
    final response = await _picker.retrieveLostData();
    if (response.isEmpty) return null;
    final files = response.files;
    if (files != null && files.isNotEmpty) {
      return files.first.path;
    }
    return null;
  }
}

/// Crop/rotate abstraction so tests fake the native cropper.
abstract interface class ReceiptImageCropper {
  Future<String?> cropAndRotate(String sourcePath);
}

class ImageCropperReceiptCropper implements ReceiptImageCropper {
  const ImageCropperReceiptCropper();

  @override
  Future<String?> cropAndRotate(String sourcePath) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 100,
      uiSettings: [AndroidUiSettings(lockAspectRatio: false), IOSUiSettings()],
    );
    return cropped?.path;
  }
}
