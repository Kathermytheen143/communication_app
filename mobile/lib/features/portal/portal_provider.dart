import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PortalService {
  static const String _dummyUserKey = 'study_portal_username';
  static const String _dummyPinKey = 'study_portal_pin';

  /// Only these two unique PINs can unlock the secured Private Portal.
  static const Set<String> _privatePins = {'512403', '154230'};

  static bool isPrivatePin(String pin) {
    return _privatePins.contains(pin.trim());
  }

  Future<({String? username, String? pin})> loadStudyCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      username: prefs.getString(_dummyUserKey),
      pin: prefs.getString(_dummyPinKey),
    );
  }

  Future<void> saveStudyCredentials({
    required String username,
    required String pin,
  }) async {
    if (isPrivatePin(pin)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dummyUserKey, username.trim());
    await prefs.setString(_dummyPinKey, pin.trim());
  }
}

final portalServiceProvider = Provider<PortalService>((ref) => PortalService());

/// In-memory only: resets to false every time the app is closed/restarted.
final isPrivateUnlockedProvider = StateProvider<bool>((ref) => false);
