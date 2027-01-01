import 'package:flutter/services.dart';

/// Storage for the owner key entered in-app.
///
/// The Android implementation (MainActivity) encrypts the key with an
/// AES-GCM key held in the Android Keystore and stores only the
/// ciphertext — the plaintext key never touches disk or logs. No
/// third-party secure-storage dependency is needed.
abstract class OwnerKeyStore {
  Future<String?> read();
  Future<void> write(String key);
  Future<void> clear();
}

class PlatformOwnerKeyStore implements OwnerKeyStore {
  const PlatformOwnerKeyStore();

  static const _channel = MethodChannel(
    'com.valor.invite_generator/secure_store',
  );

  @override
  Future<String?> read() async {
    try {
      return await _channel.invokeMethod<String>('readOwnerKey');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> write(String key) async {
    await _channel.invokeMethod<void>('writeOwnerKey', {'key': key});
  }

  @override
  Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clearOwnerKey');
    } on PlatformException {
      // Nothing stored / already cleared.
    } on MissingPluginException {
      // Non-Android test environment.
    }
  }
}

/// Android share sheet (ACTION_SEND) via platform channel; returns
/// false when unavailable so the UI can fall back to copy.
Future<bool> shareText(String text) async {
  const channel = MethodChannel('com.valor.invite_generator/share');
  try {
    await channel.invokeMethod<void>('shareText', {'text': text});
    return true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
