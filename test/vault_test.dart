import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:omega_password/vault.dart';

void main() {
  const password = 'Senha mestra ficticia #123456789';
  const secret = 'Senha-FAKE@2026-teste';
  const values = {
    'Title': 'Site fictício',
    'URL': 'https://example.invalid/',
    'UserName': 'pessoa@example.invalid',
    'Password': secret,
    'Notes': 'Observação fictícia e confidencial',
  };

  test(
    'Cofre KDBX 4.1: criação, edição, portabilidade e autenticação',
    () async {
      final dir = await Directory.systemTemp.createTemp('omega-password-test-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/MinhasSenhas.kdbx');
      final vault = await Vault.create(file, 'MinhasSenhas', password);
      expect(vault.entries, isEmpty);

      final category = vault.createGroup('Contas');
      final group = vault.createGroup('Serviços', parent: category);
      final subgroup = vault.createGroup('E-mail', parent: group);
      final empty = vault.createGroup('Vazio');
      vault.renameGroup(empty, 'Excluir');
      vault.removeEmptyGroup(empty);
      final entry = vault.add(values, group: subgroup);
      expect(vault.groupPath(entry.parent), 'Contas › Serviços › E-mail');
      expect(vault.findEntries('', group: category), [entry]);
      expect(vault.findEntries('observação', favorites: true), [entry]);
      expect(vault.findEntries(secret), isEmpty);
      expect(vault.findEntries('', favorites: true), isEmpty);
      entry.tags = ['Importado'];
      Vault.toggleFavorite(entry);
      expect(Vault.isFavorite(entry), isTrue);
      expect(entry.tags, contains('Importado'));
      expect(vault.findEntries('', favorites: true), [entry]);
      expect(() => vault.removeEmptyGroup(subgroup),
          throwsA(isA<VaultException>()));
      expect(entry.history, isEmpty);
      expect(Vault.field(entry, 'Password'), secret);
      await vault.save();

      final encrypted = await file.readAsBytes();
      expect(encrypted.take(8), [3, 217, 162, 154, 103, 251, 75, 181]);
      final header = ByteData.sublistView(encrypted);
      expect(header.getUint16(8, Endian.little), 1);
      expect(header.getUint16(10, Endian.little), 4);
      final raw = latin1.decode(encrypted);
      for (final value in [...values.values, password]) {
        expect(raw.contains(latin1.decode(utf8.encode(value))), isFalse);
      }

      final copy = File('${dir.path}/Portatil.kdbx');
      await Vault.writeCopy(copy, await vault.encryptedBytes());
      final reopened = await Vault.open(copy, password);
      expect(reopened.entries.length, 1);
      expect(reopened.groupPath(reopened.entries.single.parent),
          'Contas › Serviços › E-mail');
      expect(reopened.groups.length, vault.groups.length);
      expect(Vault.isFavorite(reopened.entries.single), isTrue);
      expect(reopened.entries.single.tags, contains('Importado'));
      reopened.update(reopened.entries.single, values);
      expect(reopened.entries.single.history, isEmpty);
      for (final field in values.entries) {
        expect(Vault.field(reopened.entries.single, field.key), field.value);
      }
      expect(
        reopened.database.header.kdfParameters!.get('M'),
        32 * 1024 * 1024,
      );
      await expectLater(Vault.open(copy, 'senha incorreta'), throwsA(anything));

      final corrupt = Uint8List.fromList(encrypted);
      corrupt[corrupt.length ~/ 2] ^= 0x01;
      final corruptFile = File('${dir.path}/Corrompido.kdbx');
      await corruptFile.writeAsBytes(corrupt);
      await expectLater(Vault.open(corruptFile, password), throwsA(anything));

      // A importação Android autentica antes de criar a cópia privada.
      final androidCopy = File('${dir.path}/Android.kdbx');
      await expectLater(
        Vault.importCopy(androidCopy, encrypted, 'errada'),
        throwsA(anything),
      );
      expect(await androidCopy.exists(), isFalse);
      final imported = await Vault.importCopy(androidCopy, encrypted, password);
      expect(Vault.field(imported.entries.single, 'Password'), secret);

      reopened.update(reopened.entries.single, {
        ...values,
        'Password': 'Mudanca ficticia',
      });
      await reopened.save();
      final edited = await Vault.open(copy, password);
      expect(
        Vault.field(edited.entries.single, 'Password'),
        'Mudanca ficticia',
      );
      expect(edited.entries.single.history.length, 1);
      expect(Vault.field(edited.entries.single.history.single, 'Password'),
          secret);
      expect(latin1.decode(await copy.readAsBytes()).contains(secret), isFalse);

      // A credencial cifrada pelo Android permite abrir um KDBX de senha única
      // sem conhecer a senha original. A autenticação de hardware é nativa.
      final hash = Vault.passwordHash(password);
      final biometric = await Vault.openWithPasswordHash(copy, hash);
      hash.fillRange(0, hash.length, 0);
      final biometricEntry = biometric.entries.single;
      expect(Vault.field(biometricEntry, 'Password'), 'Mudanca ficticia');
      expect(biometricEntry.history.length, 1);
      biometric.restorePassword(biometricEntry, biometricEntry.history.single);
      expect(Vault.field(biometricEntry, 'Password'), secret);
      expect(Vault.field(biometricEntry.history.last, 'Password'),
          'Mudanca ficticia');
      expect(Vault.field(biometricEntry, 'URL'), values['URL']);
      await biometric.save();
      final manual = await Vault.open(copy, password);
      expect(Vault.field(manual.entries.single, 'Password'), secret);
      expect(manual.entries.single.history.length, 2);
      expect(Vault.isFavorite(manual.entries.single), isTrue);
      manual.clearHistory(manual.entries.single);
      expect(manual.entries.single.history, isEmpty);
      Vault.toggleFavorite(manual.entries.single);
      expect(manual.entries.single.tags, ['Importado']);
      manual.remove(manual.entries.single);
      await manual.save();
      expect((await Vault.open(copy, password)).entries, isEmpty);

      // Nenhuma sobrescrita de um nome já existente durante a criação de cópias.
      await expectLater(
        Vault.writeCopy(copy, encrypted),
        throwsA(isA<VaultException>()),
      );
      // Evita sobrescrever o original se outro processo alterar o arquivo.
      final original = await file.readAsBytes();
      original[original.length - 1] ^= 0x01;
      await file.writeAsBytes(original);
      await expectLater(vault.save(), throwsA(isA<VaultException>()));
      expect(await file.readAsBytes(), original);
    },
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
