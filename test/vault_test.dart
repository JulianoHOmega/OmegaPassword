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

      final entry = vault.add(values);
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
      edited.remove(edited.entries.single);
      await edited.save();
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
