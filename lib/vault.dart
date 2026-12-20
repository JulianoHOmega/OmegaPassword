import 'dart:convert';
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

  // O hash de 32 bytes é uma credencial equivalente à senha para KDBX.
  // Só deve ser persistido cifrado por uma chave biométrica do dispositivo.
  static Uint8List passwordHash(String password) =>
      Uint8List.fromList(sha256.convert(utf8.encode(password)).bytes);

  static Future<Vault> openWithPasswordHash(File file, Uint8List hash) async {
    if (hash.length != 32) throw const VaultException('Credencial inválida.');
    final data = await file.readAsBytes();
    // KDBX usa SHA-256 dos componentes da chave composta. Uma chave de
    // 32 bytes equivale ao componente SHA-256 da senha neste cofre.
    return Isolate.run(() async {
      final db = await KdbxDatabase.fromBytes(
        data: data,
        credentials: KdbxCredentials(keyData: hash),
      );
      return Vault._(file, db, sha256.convert(data));
    });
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

  List<KdbxGroup> get groups {
    final result = <KdbxGroup>[];
    final bin = database.recycleBin;
    void visit(KdbxGroup group) {
      for (final child in group.groups) {
        if (child.uuid == bin?.uuid) continue;
        result.add(child);
        visit(child);
      }
    }

    visit(database.root);
    return result;
  }

  KdbxGroup groupById(String? id) => groups.firstWhere(
        (group) => group.uuid.string == id,
        orElse: () => database.root,
      );

  String groupPath(KdbxGroup? group) {
    final names = <String>[];
    while (group != null && group.uuid != database.root.uuid) {
      names.insert(0, group.name);
      group = group.parent;
    }
    return names.isEmpty ? 'Sem categoria' : names.join(' › ');
  }


  List<KdbxGroup> childGroups(KdbxGroup group) =>
      group.groups.where((g) => g.uuid != database.recycleBin?.uuid).toList();

  List<KdbxEntry> directEntries(KdbxGroup group) => group.entries.toList();

  void moveEntries(Iterable<KdbxEntry> items, KdbxGroup target) {
    for (final entry in items.toList()) {
      if (entry.parent != target) database.move(item: entry, target: target);
    }
  }

  KdbxEntry copyEntry(KdbxEntry source, KdbxGroup target) {
    final copy = database.createEntry(parent: target);
    for (final item in source.fields.entries) {
      copy.fields[item.key] = KdbxTextField.fromText(
        text: item.value.text,
        protected: item.key.toLowerCase() == 'password',
      );
    }
    copy.tags = [...?source.tags];
    copy.times.touch();
    return copy;
  }

  void reorderGroups(KdbxGroup parent, int oldIndex, int newIndex) {
    final items = parent.groups;
    if (oldIndex < 0 || oldIndex >= items.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= items.length) return;
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);
  }

  void reorderEntries(KdbxGroup parent, int oldIndex, int newIndex) {
    final items = parent.entries;
    if (oldIndex < 0 || oldIndex >= items.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= items.length) return;
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);
  }

  KdbxGroup createGroup(String name, {KdbxGroup? parent}) =>
      database.createGroup(parent: parent ?? database.root, name: name.trim());

  void renameGroup(KdbxGroup group, String name) {
    group.name = name.trim();
    group.times.touch();
  }

  void removeEmptyGroup(KdbxGroup group) {
    if (group == database.root ||
        !groups.contains(group) ||
        group.entries.isNotEmpty ||
        group.groups.isNotEmpty) {
      throw const VaultException('Só é possível excluir grupos vazios.');
    }
    database.move(item: group);
  }

  /// Move the complete group tree to the KDBX recycle bin, including entries
  /// and nested groups. The content can be recovered using a KDBX client.
  void removeGroup(KdbxGroup group) {
    if (group == database.root || !groups.contains(group)) {
      throw const VaultException('Este grupo não pode ser excluído.');
    }
    database.move(item: group);
  }


  bool inGroup(KdbxEntry entry, KdbxGroup group) {
    var parent = entry.parent;
    while (parent != null) {
      if (parent.uuid == group.uuid) return true;
      parent = parent.parent;
    }
    return false;
  }

  static bool isFavorite(KdbxEntry entry) =>
      (entry.tags ?? []).any((tag) => tag.toLowerCase() == 'favorite');

  static void toggleFavorite(KdbxEntry entry) {
    final tags = [...?entry.tags];
    if (isFavorite(entry)) {
      tags.removeWhere((tag) => tag.toLowerCase() == 'favorite');
    } else {
      tags.add('Favorite');
    }
    entry.tags = tags;
    entry.times.touch();
  }

  List<KdbxEntry> findEntries(String query,
      {KdbxGroup? group, bool favorites = false}) {
    final term = query.trim().toLowerCase();
    return entries.where((entry) {
      // Uma busca digitada é global, independente do filtro de navegação.
      if (term.isNotEmpty) {
        return ['Title', 'UserName', 'URL', 'Notes'].any(
              (key) => field(entry, key).toLowerCase().contains(term),
            ) ||
            groupPath(entry.parent).toLowerCase().contains(term);
      }
      return (!favorites || isFavorite(entry)) &&
          (group == null || inGroup(entry, group));
    }).toList();
  }

  KdbxEntry add(Map<String, String> values, {KdbxGroup? group}) {
    final entry = database.createEntry(parent: group ?? database.root);
    update(entry, values);
    return entry;
  }

  void update(KdbxEntry entry, Map<String, String> values, {KdbxGroup? group}) {
    final previous = field(entry, 'Password');
    if (previous.isNotEmpty && previous != (values['Password'] ?? '')) {
      entry.pushHistory();
    }
    for (final key in const ['Title', 'URL', 'UserName', 'Password', 'Notes']) {
      entry.fields[key] = KdbxTextField.fromText(
        text: values[key] ?? '',
        protected: key == 'Password',
      );
    }
    if (group != null && entry.parent != group) {
      database.move(item: entry, target: group);
    }
    entry.times.touch();
  }

  void restorePassword(KdbxEntry entry, KdbxEntry version) {
    if (!entry.history.contains(version)) return;
    final password = field(version, 'Password');
    final current = field(entry, 'Password');
    if (password.isEmpty || password == current) return;
    if (current.isNotEmpty) entry.pushHistory();
    entry.fields['Password'] =
        KdbxTextField.fromText(text: password, protected: true);
    entry.times.touch();
  }

  void clearHistory(KdbxEntry entry) {
    entry.removeFromHistory(start: 0, end: entry.history.length);
    entry.times.touch();
  }

  /// Exclusão simples, sem interface de lixeira nesta versão.
  void remove(KdbxEntry entry) => database.move(item: entry);

  Future<void> save() async {
    final data = Uint8List.fromList(await Isolate.run(database.save));
    await _writeEncrypted(file, data, expected: _lastDigest);
    _lastDigest = sha256.convert(data);
  }

  /// Troca a senha mestra após autenticar novamente a credencial atual.
  /// O arquivo só é substituído depois que a nova versão KDBX foi gerada.
  Future<void> changeMasterPassword(String currentPassword, String newPassword) async {
    if (newPassword.length < 12) {
      throw const VaultException('Use pelo menos 12 caracteres na nova senha.');
    }
    if (currentPassword == newPassword) {
      throw const VaultException('A nova senha deve ser diferente da senha atual.');
    }

    final original = await file.readAsBytes();
    if (sha256.convert(original) != _lastDigest) {
      throw const VaultException(
        'O arquivo mudou fora do OmegaPassword. Reabra o cofre antes de alterar a senha.',
      );
    }

    // Valida a senha atual contra o arquivo persistido, mesmo que a sessão
    // tenha sido aberta anteriormente por biometria.
    try {
      await Isolate.run(() async {
        await KdbxDatabase.fromBytes(
          data: original,
          credentials: _credentials(currentPassword),
        );
      });
    } catch (_) {
      throw const VaultException('A senha atual está incorreta.');
    }

    final previousCredentials = database.header.credentials;
    database.header.credentials = _credentials(newPassword);
    try {
      await save();
    } catch (_) {
      database.header.credentials = previousCredentials;
      rethrow;
    }
  }

  /// Cria um KDBX independente contendo apenas um grupo (com seus
  /// descendentes) ou os registros selecionados. O cofre original não é alterado.
  Future<Uint8List> exportSubsetBytes({
    required String password,
    required String name,
    KdbxGroup? group,
    List<KdbxEntry>? selectedEntries,
  }) async {
    if (password.length < 12) {
      throw const VaultException('Use pelo menos 12 caracteres na senha do arquivo exportado.');
    }
    if ((group == null) == (selectedEntries == null)) {
      throw const VaultException('Selecione um grupo ou registros para exportar.');
    }

    final output = KdbxDatabase.create(
      credentials: _credentials(password),
      name: name,
    );
    output.version = (4, 1);
    output.kdf = KdfId.argon2id;
    output.header.kdfParameters!.addAll([
      ('M', ParameterType.uInt64, 32 * 1024 * 1024),
      ('I', ParameterType.uInt64, 3),
      ('P', ParameterType.uInt32, 1),
    ]);

    final groupMap = <String, KdbxGroup>{
      database.root.uuid.string: output.root,
    };

    KdbxGroup cloneGroup(KdbxGroup source, KdbxGroup parent) {
      final clone = output.createGroup(parent: parent, name: source.name);
      groupMap[source.uuid.string] = clone;
      for (final entry in source.entries) {
        output.importEntry(entry: entry, target: clone, other: database);
      }
      for (final child in source.groups) {
        if (child.uuid != database.recycleBin?.uuid) cloneGroup(child, clone);
      }
      return clone;
    }

    void ensurePath(KdbxGroup? source) {
      if (source == null || source.uuid == database.root.uuid) return;
      ensurePath(source.parent);
      if (!groupMap.containsKey(source.uuid.string)) {
        final parent = groupMap[source.parent?.uuid.string] ?? output.root;
        groupMap[source.uuid.string] = output.createGroup(parent: parent, name: source.name);
      }
    }


    if (group != null) {
      cloneGroup(group, output.root);
    } else {
      final unique = <String, KdbxEntry>{
        for (final entry in selectedEntries!) entry.uuid.string: entry,
      }.values;
      for (final entry in unique) {
        ensurePath(entry.parent);
        output.importEntry(
          entry: entry,
          target: groupMap[entry.parent?.uuid.string] ?? output.root,
          other: database,
        );
      }
    }
    return Uint8List.fromList(await output.save());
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
