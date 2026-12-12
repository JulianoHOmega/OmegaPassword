import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// O sistema Android guarda somente a credencial KDBX cifrada.
/// A chave de cifra requer autenticação biométrica forte em cada uso.
class BiometricStore {
  static const _channel = MethodChannel(
    'br.com.omegasoftwarebr.omega_password/biometrics',
  );

  static String _id(File file) =>
      sha256.convert(utf8.encode(p.normalize(file.absolute.path))).toString();

  static Future<bool> available() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enrolled(File file) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('enrolled', {'id': _id(file)}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> enroll(File file, Uint8List credential) =>
      _channel.invokeMethod<void>('enroll', {
        'id': _id(file),
        'credential': credential,
      });

  static Future<Uint8List> unlock(File file) async {
    final credential = await _channel.invokeMethod<Uint8List>(
      'unlock',
      {'id': _id(file)},
    );
    if (credential == null || credential.length != 32) {
      credential?.fillRange(0, credential.length, 0);
      throw StateError('Credencial biométrica indisponível.');
    }
    return credential;
  }

  static Future<void> disable(File file) =>
      _channel.invokeMethod<void>('disable', {'id': _id(file)});
}
