// Gera um cofre fictício para validar em um cliente independente de KDBX.
import 'dart:io';
import 'package:omega_password/vault.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Uso: dart run tool/interop_sample.dart caminho.kdbx');
    exitCode = 2;
    return;
  }
  final vault = await Vault.create(
    File(args.single),
    'Teste OmegaPassword',
    'OmegaTeste-Ficticio-2026!',
  );
  vault.add({
    'Title': 'Teste de compatibilidade',
    'URL': 'https://example.invalid/',
    'UserName': 'usuario-ficticio',
    'Password': 'Ficticia-apenas-para-teste!',
    'Notes': 'Não contém dados reais.',
  });
  await vault.save();
}
