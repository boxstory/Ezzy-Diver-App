import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Takes the delivery photo and remembers which order it is for. On a phone short
/// of memory Android closes the app while its camera is open; [recover] then gets
/// the photo back when the app starts again.
class ProofCamera {
  static const _key = 'ezzy_photo_for';

  static Future<String?> take(ImageSource source, String orderId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, orderId);
    try {
      final f = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1600);
      return f?.path;
    } finally {
      await prefs.remove(_key);
    }
  }

  /// The photo Android kept from before the app was closed, or null. Asked once:
  /// it is not offered again.
  static Future<({String orderId, String path})?> recover({Future<String?> Function()? lost}) async {
    final prefs = await SharedPreferences.getInstance();
    final orderId = prefs.getString(_key);
    if (orderId == null) return null;
    await prefs.remove(_key);
    try {
      final path = await (lost ?? _lostPhoto)();
      return path == null ? null : (orderId: orderId, path: path);
    } catch (_) {
      return null; // Only Android keeps it.
    }
  }

  static Future<String?> _lostPhoto() async => (await ImagePicker().retrieveLostData()).file?.path;
}
