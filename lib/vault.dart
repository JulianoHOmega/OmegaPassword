import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:kpasslib/kpasslib.dart';
// API de parâmetros não exportada; versão da dependência fixada no pubspec.
// ignore: implementation_imports
import 'package:kpasslib/src/utils/parameters_map.dart';

/// A sessão usa diretamente registros padrão KDBX. Nenhuma senha é salva em
/// preferências, JSON, banco secundário ou arquivo temporário descriptografado.
class Vault {
  Vault._(this.file, this.database, this._lastDigest);

  final File file;
  final KdbxDatabase database;
  Digest _lastDigest;

  static KdbxCredentials _credentials(String masterPassword) =>
      KdbxCredentials(password: ProtectedData.fromString(masterPassword));

  static Future<Vault> create(File file, String name, String password) =>
      Isolate.run(() => _create(file, name, password));

  static Future<Vault> _create(File file, String name, String password) async {
    if (password.length < 12) {
      throw const VaultException(
        'Use pelo menos 12 caracteres na senha mestra.',
      );
    }
    final db = KdbxDatabase.create(
      credentials: _credentials(password),
      name: name,
    );
    db.version = (4, 1);
    db.kdf = KdfId.argon2id;
    // O padrão da biblioteca usa apenas 1 MiB. Aumentamos para 32 MiB,
    // três passes, uma lane, com Argon2 v1.3 e sal aleatório da biblioteca.
    db.header.kdfParameters!.addAll([
      ('M', ParameterType.uInt64, 32 * 1024 * 1024),
      ('I', ParameterType.uInt64, 3),
      ('P', ParameterType.uInt32, 1),
    ]);
    final data = Uint8List.fromList(await db.save());
    // A criação nunca substitui um cofre existente.
    await _writeEncrypted(file, data, expected: null);
    return Vault._(file, db, sha256.convert(data));
  }

  static Future<Vault> open(File file, String password) async {
    final data = await file.readAsBytes();
    return Isolate.run(() => _decode(file, data, password));
  }

  /// A cópia local Android só é persistida após autenticar o arquivo original.
  static Future<Vault> importCopy(
    File destination,
    Uint8List bytes,
    String password,
  ) async {
    final vault = await Isolate.run(
      () => _decode(destination, bytes, password),
    );
    await _writeEncrypted(destination, bytes, expected: null);
    return vault;
  }

  static Future<Vault> _decode(
    File file,
    Uint8List bytes,
    String password,
  ) async {
    final db = await KdbxDatabase.fromBytes(
      data: bytes,
      credentials: _credentials(password),
    );
    return Vault._(file, db, sha256.convert(bytes));
  }

  /// Não apresenta itens já removidos para a lixeira de outro cliente KDBX.
  List<KdbxEntry> get entries {
    final items = <KdbxEntry>[];
    final bin = database.recycleBin;
    void visit(KdbxGroup group) {
      if (bin != null && group.uuid == bin.uuid) return;
      items.addAll(group.entries);
      for (final child in group.groups) {
        visit(child);
      }
    }

    visit(database.root);
    return items;
  }

  static String field(KdbxEntry entry, String key) =>
      entry.fields[key]?.text ?? '';

  KdbxEntry add(Map<String, String> values) {
    final entry = database.createEntry(parent: database.root);
    update(entry, values);
    return entry;
  }

  void update(KdbxEntry entry, Map<String, String> values) {
    for (final key in const ['Title', 'URL', 'UserName', 'Password', 'Notes']) {
      entry.fields[key] = KdbxTextField.fromText(
        text: values[key] ?? '',
        protected: key == 'Password',
      );
    }
    entry.times.touch();
  }

  /// Exclusão simples, sem interface de lixeira nesta versão.
  void remove(KdbxEntry entry) => database.move(item: entry);

  Future<void> save() async {
    final data = Uint8List.fromList(await Isolate.run(database.save));
    await _writeEncrypted(file, data, expected: _lastDigest);
    _lastDigest = sha256.convert(data);
  }

  static Future<void> writeCopy(File destination, Uint8List bytes) =>
      _writeEncrypted(destination, bytes, expected: null);

  /// Retorna somente o arquivo criptografado que foi efetivamente salvo.
  Future<Uint8List> encryptedBytes() async {
    final data = await file.readAsBytes();
    if (sha256.convert(data) != _lastDigest) {
      throw const VaultException(
        'O arquivo mudou fora do OmegaPassword. Feche e reabra o cofre.',
      );
    }
    return data;
  }

  /// Exclusão mútua entre instâncias cooperantes; verifica alterações externas.
  /// O conteúdo temporário é KDBX criptografado, no mesmo volume do destino.
  /// Não apaga o arquivo original antes da substituição.
  static Future<void> _writeEncrypted(
    File file,
    Uint8List data, {
    required Digest? expected,
  }) async {
    await file.parent.create(recursive: true);
    // A criação exclusiva impede duas gravações concorrentes no mesmo caminho.
    final lockFile = File('${file.path}.lock.write');
    try {
      await lockFile.create(exclusive: true);
    } on FileSystemException {
      throw const VaultException(
        'O cofre está em uso ou existe um bloqueio de gravação. Verifique o arquivo antes de tentar novamente.',
      );
    }
    Directory? staging;
    try {
      final exists = await file.exists();
      if (expected == null) {
        if (exists) {
          throw const VaultException(
            'Já existe um cofre nesse local. Escolha outro nome.',
          );
        }
      } else if (!exists ||
          sha256.convert(await file.readAsBytes()) != expected) {
        throw const VaultException(
          'O arquivo mudou fora do OmegaPassword. Reabra o cofre para evitar sobrescrever dados.',
        );
      }
      staging = await file.parent.createTemp('.omegapassword-');
      final temp = File('${staging.path}/vault.kdbx');
      await temp.writeAsBytes(data, flush: true);
      // Confere se o arquivo não sofreu alteração durante a gravação.
      if (expected == null
          ? await file.exists()
          : !await file.exists() ||
                sha256.convert(await file.readAsBytes()) != expected) {
        throw const VaultException(
          'O arquivo foi alterado durante a gravação.',
        );
      }
      await temp.rename(file.path);
    } finally {
      try {
        if (staging != null && await staging.exists()) {
          await staging.delete(recursive: true);
        }
      } on FileSystemException {
        // Restos são apenas KDBX criptografados; não ocultar a gravação bem-sucedida.
      }
      try {
        await lockFile.delete();
      } on FileSystemException {
        // Bloqueio residual deve ser removido manualmente após verificar processos.
      }
    }
  }
}

class VaultException implements Exception {
  const VaultException(this.message);
  final String message;
  @override
  String toString() => message;
}
