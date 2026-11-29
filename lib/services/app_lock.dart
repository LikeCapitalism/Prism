import 'dart:io';

import 'package:local_auth/local_auth.dart';

enum BiometricKind { face, fingerprint, generic }

abstract final class AppLock {
  static final _auth = LocalAuthentication();

  static bool get platformSupported => Platform.isIOS || Platform.isAndroid;

  static Future<BiometricKind?> available() async {
    if (!platformSupported) return null;
    try {
      if (!await _auth.isDeviceSupported()) return null;
      if (!await _auth.canCheckBiometrics) return null;
      final types = await _auth.getAvailableBiometrics();
      if (types.isEmpty) return null;
      if (types.contains(BiometricType.face)) return BiometricKind.face;
      if (types.contains(BiometricType.fingerprint)) {
        return BiometricKind.fingerprint;
      }
      return BiometricKind.generic;
    } catch (_) {
      return null;
    }
  }

  static String label(BiometricKind kind) => switch (kind) {
    BiometricKind.face => Platform.isIOS ? 'Face ID' : 'Face Unlock',
    BiometricKind.fingerprint => Platform.isIOS ? 'Touch ID' : 'Fingerprint',
    BiometricKind.generic => 'Biometrics',
  };

  static Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
