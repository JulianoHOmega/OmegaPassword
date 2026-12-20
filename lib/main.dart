import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kpasslib/kpasslib.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:url_launcher/url_launcher.dart';

import 'biometric_store.dart';

import 'vault.dart';

const red = Color(0xFFC81024);
const silver = Color(0xFFC7CBD2);
const bg = Color(0xFF111216);
const panel = Color(0xFF1C1D22);
const cardColor = Color(0xFF22252D);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux) {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      title: 'OmegaPassword',
      size: Size(1000, 700),
      minimumSize: Size(680, 500),
      center: true,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  runApp(const OmegaPasswordApp());
}

class OmegaPasswordApp extends StatelessWidget {
  const OmegaPasswordApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'OmegaPassword',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: bg,
          colorScheme: ColorScheme.fromSeed(
            seedColor: red,
            brightness: Brightness.dark,
          ).copyWith(
            primary: red,
            onPrimary: Colors.white,
            secondary: red,
            surface: bg,
            onSurface: silver,
            surfaceContainer: panel,
            surfaceContainerHigh: const Color(0xFF25262B),
            onSurfaceVariant: silver,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: bg,
            foregroundColor: silver,
          ),
          dialogTheme: const DialogThemeData(backgroundColor: panel),
          cardTheme: const CardThemeData(color: cardColor),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: silver,
              side: const BorderSide(color: red),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: silver),
          ),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
            filled: true,
            fillColor: panel,
          ),
        ),
        home: const Home(),
      );
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.fontSize = 23});
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: fontSize,
            letterSpacing: -0.4,
          ),
          children: const [
            TextSpan(
              text: 'Omega',
              style: TextStyle(color: Colors.white),
            ),
            TextSpan(
              text: 'Password',
              style: TextStyle(color: Color(0xFFFF252B)),
            ),
          ],
        ),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Vault? _vault;
  File? _recent;
  List<File> _mobileVaults = [];
  bool _busy = false;
  bool _dirty = false;
  String _status = '';
  String _search = '';
  String _filter = '';
  final Set<String> _selected = <String>{};
  bool _bioAvailable = false;
  bool _bioEnrolled = false;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) _refreshMobileVaults();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _vault = null;
    super.dispose();
  }

  Future<Directory> _mobileDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'cofres')).create(recursive: true);
  }

  Future<void> _refreshMobileVaults() async {
    try {
      final dir = await _mobileDirectory();
      final files = await dir
          .list(followLinks: false)
          .where(
            (item) => item is File && item.path.toLowerCase().endsWith('.kdbx'),
          )
          .cast<File>()
          .toList();
      files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
      if (mounted) setState(() => _mobileVaults = files);
    } catch (_) {
      _message('Não foi possível carregar os cofres locais.');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _friendlyError(Object error, String fallback) {
    if (error is VaultException) return error.message;
    // Não mostrar erros brutos da biblioteca, caminhos ou valores sensíveis.
    return fallback;
  }

  Future<void> _perform(
    String status,
    Future<void> Function() action,
    String failure,
  ) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _status = status;
    });
    try {
      await action();
    } catch (error) {
      _message(_friendlyError(error, failure));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '';
        });
      }
    }
  }

  String _kdbxName(String name) =>
      name.toLowerCase().endsWith('.kdbx') ? name : '$name.kdbx';

  String _safeExportName(String name) =>
      name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();

  void _unlocked(Vault vault) {
    if (!mounted) return;
    setState(() {
      _vault = vault;
      _recent = vault.file;
      _dirty = false;
      _search = '';
      _searchController.clear();
      _filter = '';
      _bioAvailable = false;
      _bioEnrolled = false;
    });
    _refreshBiometrics(vault);
  }

  Future<void> _refreshBiometrics(Vault vault) async {
    final available = await BiometricStore.available();
    final enrolled = await BiometricStore.enrolled(vault.file);
    if (mounted && _vault == vault) {
      setState(() {
        _bioAvailable = available;
        _bioEnrolled = enrolled;
      });
    }
  }

  Future<void> _create() async {
    if (_busy) return;
    final request = await showDialog<CreateRequest>(
      context: context,
      builder: (_) => const CreateVaultDialog(),
    );
    if (request == null || !mounted) return;
    await _perform(
      'Criando cofre criptografado…',
      () async {
        late final File file;
        final suggested = _kdbxName(request.name);
        if (Platform.isAndroid) {
          file = File(p.join((await _mobileDirectory()).path, suggested));
        } else {
          final selected = await FilePicker.platform.saveFile(
            dialogTitle: 'Salvar novo cofre',
            fileName: suggested,
            type: FileType.custom,
            allowedExtensions: ['kdbx'],
          );
          if (selected == null) return;
          file = File(_kdbxName(selected));
        }
        final vault = await Vault.create(
          file,
          p.basenameWithoutExtension(file.path),
          request.password,
        );
        _unlocked(vault);
        if (Platform.isAndroid) await _refreshMobileVaults();
      },
      'Não foi possível criar o cofre. Verifique o local escolhido.',
    );
  }

  Future<String?> _askPassword(String name,
      {bool confirmBiometric = false}) async {
    final request = await showDialog<UnlockRequest>(
      context: context,
      builder: (_) =>
          PasswordDialog(name: name, confirmBiometric: confirmBiometric),
    );
    return request?.password;
  }

  Future<void> _openLocal(File file) async {
    if (_busy) return;
    final biometric =
        await BiometricStore.available() && await BiometricStore.enrolled(file);
    if (!mounted) return;
    final request = await showDialog<UnlockRequest>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PasswordDialog(
        name: p.basename(file.path),
        onBiometric: biometric ? () => BiometricStore.unlock(file) : null,
      ),
    );
    if (request == null) return;
    final hash = request.biometricHash;
    try {
      if (!mounted) return;
      await _perform(
        'Desbloqueando cofre…',
        () async {
          _unlocked(hash == null
              ? await Vault.open(file, request.password!)
              : await Vault.openWithPasswordHash(file, hash));
        },
        hash == null
            ? 'Não foi possível abrir o cofre. Senha incorreta, arquivo inválido ou formato não suportado.'
            : 'Não foi possível abrir com biometria. Use a senha mestra e reconfigure a biometria.',
      );
    } finally {
      hash?.fillRange(0, hash.length, 0);
    }
  }

  Future<void> _manageBiometrics() async {
    final vault = _vault;
    if (vault == null || _busy || _dirty) return;
    if (_bioEnrolled) {
      if (!await _confirm(
          'Desativar biometria?',
          'Apenas a credencial biométrica deste dispositivo será removida. Seu cofre e sua senha mestra serão preservados.',
          'Desativar')) {
        return;
      }
      if (!mounted || _vault != vault) return;
      await _perform('Desativando biometria…', () async {
        await BiometricStore.disable(vault.file);
        await _refreshBiometrics(vault);
        _message('Desbloqueio por biometria desativado.');
      }, 'Não foi possível desativar a biometria.');
      return;
    }
    if (!_bioAvailable) return;
    final password =
        await _askPassword(p.basename(vault.file.path), confirmBiometric: true);
    if (password == null || !mounted || _vault != vault) return;
    await _perform('Configurando biometria…', () async {
      // Confirma a senha mestra com o arquivo salvo antes de autorizar o dispositivo.
      await vault.encryptedBytes();
      await Vault.open(vault.file, password);
      final hash = Vault.passwordHash(password);
      try {
        await BiometricStore.enroll(vault.file, hash);
      } finally {
        hash.fillRange(0, hash.length, 0);
      }
      await _refreshBiometrics(vault);
      _message('Desbloqueio por biometria ativado neste dispositivo.');
    }, 'Não foi possível ativar. Confira a senha mestra e a biometria forte do dispositivo.');
  }

  Future<void> _chooseVault() async {
    if (_busy || !mounted) return;
    late final PlatformFile selected;
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Abrir cofre KDBX',
        type: FileType.custom,
        allowedExtensions: ['kdbx'],
        allowMultiple: false,
        withData: Platform.isAndroid,
      );
      if (result == null || !mounted) return;
      selected = result.files.single;
    } catch (_) {
      _message('Não foi possível selecionar o arquivo.');
      return;
    }
    if (!Platform.isAndroid) {
      final path = selected.path;
      if (path == null) {
        _message('O arquivo não está disponível.');
        return;
      }
      await _openLocal(File(path));
      return;
    }
    // O Android fornece frequentemente uma cópia em cache do arquivo externo.
    // O armazenamento primário é privado, e o usuário pode exportar o KDBX.
    final Uint8List? data = selected.bytes;
    if (data == null) {
      _message('Não foi possível ler o arquivo selecionado.');
      return;
    }
    final password = await _askPassword(selected.name);
    if (password == null || !mounted) return;
    final baseName = p.basenameWithoutExtension(selected.name);
    await _perform(
      'Importando cofre criptografado…',
      () async {
        final dir = await _mobileDirectory();
        var destination = File(p.join(dir.path, '$baseName.kdbx'));
        var suffix = 2;
        while (await destination.exists()) {
          destination = File(p.join(dir.path, '$baseName ($suffix).kdbx'));
          suffix++;
        }
        _unlocked(await Vault.importCopy(destination, data, password));
        await _refreshMobileVaults();
        _message('Cópia local importada. O arquivo original não foi alterado.');
      },
      'Não foi possível importar o cofre. Verifique a senha e o arquivo.',
    );
  }

  Future<void> _save() async {
    final vault = _vault;
    if (vault == null || !_dirty) return;
    await _perform(
      'Salvando dados criptografados…',
      () async {
        await vault.save();
        if (mounted) setState(() => _dirty = false);
      },
      'Não foi possível salvar. O arquivo anterior foi preservado; tente novamente.',
    );
  }

  Future<void> _changeMasterPassword() async {
    final vault = _vault;
    if (vault == null || _busy || _dirty) return;
    final request = await showDialog<MasterPasswordChangeRequest>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ChangeMasterPasswordDialog(),
    );
    if (request == null || !mounted || _vault != vault) return;

    await _perform(
      'Alterando senha do cofre…',
      () async {
        await vault.changeMasterPassword(
          request.currentPassword,
          request.newPassword,
        );
        // A credencial biométrica armazenada corresponde à senha antiga.
        // Removê-la evita manter uma chave que já não abre o KDBX.
        var biometricRemoved = true;
        if (_bioEnrolled) {
          try {
            await BiometricStore.disable(vault.file);
          } catch (_) {
            biometricRemoved = false;
          }
        }
        if (mounted && _vault == vault) {
          setState(() {
            _dirty = false;
            _bioEnrolled = !biometricRemoved && _bioEnrolled;
          });
          await _refreshBiometrics(vault);
        }
        _message(biometricRemoved
            ? 'Senha do cofre alterada com sucesso.'
            : 'Senha alterada, mas não foi possível remover a biometria antiga. Desative a biometria antes de usá-la novamente.');
      },
      'Não foi possível alterar a senha. Confira a senha atual e tente novamente.',
    );
  }

  Future<void> _edit([KdbxEntry? entry]) async {
    final vault = _vault;
    if (_busy || vault == null) return;
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => EntryDialog(
        entry: entry,
        vault: vault,
        initialGroup: entry?.parent ?? vault.groupById(_filter),
      ),
    );
    if (values == null || !mounted || _vault != vault) return;
    setState(() {
      if (entry == null) {
        vault.add(values, group: vault.groupById(values['__omegaGroup']));
      } else {
        vault.update(entry, values,
            group: vault.groupById(values['__omegaGroup']));
      }
      _dirty = true;
    });
    await _save();
  }

  Future<void> _remove(KdbxEntry entry) async {
    final vault = _vault;
    if (vault == null || _busy) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir registro?'),
        content: Text('O registro “${_title(entry)}” será removido do cofre.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || _vault != vault) return;
    setState(() {
      vault.remove(entry);
      _dirty = true;
    });
    await _save();
  }

  Future<void> _lock() async {
    if (_busy) return;
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Alterações não salvas'),
          content: const Text(
            'Tente salvar novamente ou feche o cofre descartando as mudanças pendentes. O arquivo anterior permanecerá intacto.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Descartar e fechar'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() {
      _vault = null;
      _dirty = false;
      _filter = '';
      _bioAvailable = false;
      _bioEnrolled = false;
      _searchController.clear();
      _search = '';
    });
  }

  Future<void> _export() async {
    final vault = _vault;
    if (_busy || vault == null || _dirty) return;
    await _perform('Exportando cofre criptografado…', () async {
      final bytes = await vault.encryptedBytes();
      final selected = await FilePicker.platform.saveFile(
        dialogTitle: 'Exportar cópia do cofre',
        fileName: p.basename(vault.file.path),
        type: FileType.custom,
        allowedExtensions: ['kdbx'],
        bytes: Platform.isAndroid ? bytes : null,
      );
      if (selected == null) return;
      if (!Platform.isAndroid) {
        final target = File(_kdbxName(selected));
        if (await target.exists()) {
          throw const VaultException(
            'Escolha um novo nome para não sobrescrever outro cofre.',
          );
        }
        // Nunca substituir um arquivo existente.
        await Vault.writeCopy(target, bytes);
      }
      _message('Cópia KDBX exportada.');
    }, 'Não foi possível exportar o cofre.');
  }

  Future<void> _exportSubset({KdbxGroup? group, List<KdbxEntry>? entries}) async {
    final vault = _vault;
    if (_busy || vault == null || (group == null) == (entries == null)) return;
    final suggested = _safeExportName(group?.name ?? (entries!.length == 1 ? _title(entries.first) : 'Registros selecionados'));
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => ExportPasswordDialog(initialName: suggested),
    );
    if (details == null || !mounted || _vault != vault) return;
    await _perform('Preparando arquivo KDBX independente…', () async {
      final bytes = await vault.exportSubsetBytes(
        password: details['password']!,
        name: details['name']!,
        group: group,
        selectedEntries: entries,
      );
      final selected = await FilePicker.platform.saveFile(
        dialogTitle: 'Exportar seleção para um novo cofre',
        fileName: _kdbxName(_safeExportName(details['name']!)),
        type: FileType.custom,
        allowedExtensions: ['kdbx'],
        bytes: Platform.isAndroid ? bytes : null,
      );
      if (selected == null) return;
      if (!Platform.isAndroid) {
        final target = File(_kdbxName(selected));
        if (await target.exists()) {
          throw const VaultException('Escolha outro nome para não sobrescrever um arquivo existente.');
        }
        await Vault.writeCopy(target, bytes);
      }
      _message('Novo cofre exportado. Ele possui uma senha própria e não altera o cofre original.');
    }, 'Não foi possível exportar a seleção.');
  }

  Future<void> _copy(String value) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    _message('Copiado para a área de transferência.');
  }

  Future<void> _history(KdbxEntry entry) async {
    final vault = _vault;
    if (vault == null || _busy) return;
    final action = await showDialog<Object>(
      context: context,
      builder: (_) => PasswordHistoryDialog(entry: entry, onCopy: _copy),
    );
    if (action == null || !mounted || _vault != vault) return;
    if (action == 'clear') {
      if (!await _confirm(
          'Limpar histórico?',
          'Todas as versões anteriores deste registro serão removidas do cofre atual. Cópias antigas do arquivo não serão alteradas.',
          'Limpar')) {
        return;
      }
      if (!mounted || _vault != vault) return;
      setState(() {
        vault.clearHistory(entry);
        _dirty = true;
      });
    } else if (action is KdbxEntry) {
      if (!await _confirm(
          'Restaurar senha?',
          'A senha anterior substituirá a atual. A senha atual será mantida no histórico.',
          'Restaurar')) {
        return;
      }
      if (!mounted || _vault != vault) return;
      setState(() {
        vault.restorePassword(entry, action);
        _dirty = true;
      });
    } else {
      return;
    }
    await _save();
  }
  
  String _title(KdbxEntry entry) {
    final title = Vault.field(entry, 'Title').trim();
    return title.isEmpty ? 'Sem título' : title;
  }

  Future<void> _details(KdbxEntry entry) => showDialog<void>(
        context: context,
        builder: (_) => EntryDetailsDialog(
            entry: entry, onCopy: _copy, onOpenUrl: _openUrl),
      );

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action)),
          ],
        ),
      ) ==
      true;

  Future<void> _openUrl(String value) async {
    final uri = websiteUri(value);
    if (uri == null) {
      _message('Informe um endereço HTTP ou HTTPS válido.');
      return;
    }
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _message('Não foi possível abrir o navegador.');
      }
    } catch (_) {
      _message('Não foi possível abrir o navegador.');
    }
  }

  Future<void> _favorite(KdbxEntry entry) async {
    if (_busy || _vault == null) return;
    setState(() {
      Vault.toggleFavorite(entry);
      _dirty = true;
    });
    await _save();
  }

  Future<void> _manageGroup(String action) async {
    final vault = _vault;
    if (vault == null || _busy) return;
    final selected = vault.groupById(_filter);
    if (action == 'delete') {
      if (selected == vault.database.root) return;
      int countEntries(KdbxGroup group) => group.entries.length +
          group.groups.fold<int>(0, (sum, child) => sum + countEntries(child));
      int countGroups(KdbxGroup group) => group.groups.length +
          group.groups.fold<int>(0, (sum, child) => sum + countGroups(child));
      final entryCount = countEntries(selected);
      final groupCount = countGroups(selected);
      final details = entryCount == 0 && groupCount == 0
          ? 'O grupo “${selected.name}” será excluído.'
          : 'O grupo “${selected.name}” e todo o seu conteúdo serão enviados para a lixeira do cofre. Isso inclui $entryCount registro(s) e $groupCount subgrupo(s).';
      if (!await _confirm('Excluir grupo e conteúdo?', '$details\n\nDeseja continuar?', 'Excluir tudo')) {
        return;
      }
      if (!mounted || _vault != vault) return;
      setState(() {
        vault.removeGroup(selected);
        _filter = '';
        _selected.clear();
        _searchController.clear();
        _search = '';
        _dirty = true;
      });
      await _save();
      return;
    }
    final parent = action == 'category' ? vault.database.root : selected;
    if (action == 'rename' && selected == vault.database.root) return;
    final controller =
        TextEditingController(text: action == 'rename' ? selected.name : '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(action == 'rename'
            ? 'Renomear'
            : action == 'category'
                ? 'Nova categoria'
                : 'Novo grupo / subgrupo'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Nome'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Salvar')),
        ],
      ),
    );
    // Aguarde o fechamento visual da rota antes de descartar o controlador.
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
    if (name == null || name.isEmpty || !mounted || _vault != vault) return;
    setState(() {
      if (action == 'rename') {
        vault.renameGroup(selected, name);
      } else {
        _filter = vault.createGroup(name, parent: parent).uuid.string;
      }
      _searchController.clear();
      _search = '';
      _dirty = true;
    });
    await _save();
  }


  Widget _welcome() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'assets/branding/omega_icon.png',
                      width: 174,
                      height: 174,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Center(child: BrandTitle(fontSize: 31)),
                const SizedBox(height: 7),
                const Text(
                  'Gerenciador de senhas offline',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: silver, fontSize: 16),
                ),
                const SizedBox(height: 26),
                FilledButton.icon(
                  onPressed: _busy ? null : _create,
                  icon: const Icon(Icons.add),
                  label: const Text('Criar novo cofre'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _chooseVault,
                  icon: const Icon(Icons.folder_open),
                  label: Text(
                    Platform.isAndroid
                        ? 'Importar cofre existente'
                        : 'Abrir cofre existente',
                  ),
                ),
                if (Platform.isAndroid) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'Cofres neste dispositivo',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_mobileVaults.isEmpty) const Text('Nenhum cofre local.'),
                  for (final file in _mobileVaults)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.lock_outline, color: red),
                        title: Text(p.basename(file.path)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _busy ? null : () => _openLocal(file),
                      ),
                    ),
                ] else if (_recent != null) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.lock_outline, color: red),
                      title: Text(p.basename(_recent!.path)),
                      subtitle: const Text('Último cofre nesta sessão'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy ? null : () => _openLocal(_recent!),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );


  Future<KdbxGroup?> _chooseTarget(Vault vault) async {
    String target = '';
    return showDialog<KdbxGroup>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, setDialog) =>
        AlertDialog(
          title: const Text('Destino'),
          content: DropdownButtonFormField<String>(
            initialValue: target,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Grupo'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Sem grupo')),
              for (final g in vault.groups)
                DropdownMenuItem(value: g.uuid.string, child: Text(vault.groupPath(g))),
            ],
            onChanged: (v) => setDialog(() => target = v ?? ''),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(context, vault.groupById(target)), child: const Text('Confirmar')),
          ],
        )),
    );
  }

  Future<void> _bulkAction(String action, Vault vault) async {
    final items = vault.entries.where((e) => _selected.contains(e.uuid.string)).toList();
    if (items.isEmpty) return;
    if (action == 'delete') {
      if (!await _confirm('Excluir registros?', 'Serão excluídos ${items.length} registros selecionados.', 'Excluir')) return;
      for (final e in items) { vault.remove(e); }
    } else {
      final target = await _chooseTarget(vault);
      if (target == null || !mounted || _vault != vault) return;
      if (action == 'move') {
        vault.moveEntries(items, target);
      } else {
        for (final e in items) { vault.copyEntry(e, target); }
      }
    }
    if (!mounted) return;
    setState(() { _selected.clear(); _dirty = true; });
    await _save();
  }

  Future<void> _singleTransfer(KdbxEntry entry, String action, Vault vault) async {
    final target = await _chooseTarget(vault);
    if (target == null || !mounted || _vault != vault) return;
    setState(() {
      if (action == 'move') { vault.moveEntries([entry], target); }
      else { vault.copyEntry(entry, target); }
      _dirty = true;
    });
    await _save();
  }

  Future<void> _newGroup({KdbxGroup? parent}) async {
    final vault = _vault;
    if (vault == null || _busy) return;
    final c = TextEditingController();
    final name = await showDialog<String>(context: context, builder: (context) =>
      AlertDialog(title: const Text('Novo grupo'), content: TextField(controller: c, autofocus: true, maxLength: 100, decoration: const InputDecoration(labelText: 'Nome')),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('Criar'))]));
    c.dispose();
    if (name == null || name.isEmpty || !mounted || _vault != vault) return;
    setState(() { final g = vault.createGroup(name, parent: parent); _filter = g.uuid.string; _search = ''; _searchController.clear(); _dirty = true; });
    await _save();
  }

  Widget _records(Vault vault) {
    final root = vault.database.root;
    final selectedGroup = _filter.isEmpty ? root : vault.groupById(_filter);
    final inGroup = selectedGroup != root;
    final query = _search.trim().toLowerCase();
    final childGroups = vault.childGroups(selectedGroup);
    final direct = vault.directEntries(selectedGroup).where((e) {
      if (_filter == '@favorites' && !Vault.isFavorite(e)) return false;
      if (query.isEmpty) return true;
      return ['Title', 'UserName', 'URL', 'Notes'].any((k) =>
          Vault.field(e, k).toLowerCase().contains(query));
    }).toList();
    final showGroups = _filter != '@favorites' && query.isEmpty;
    final allGroups = _filter.isEmpty ? vault.childGroups(root) : childGroups;
    final visibleEntries = _filter == '@favorites'
      ? vault.entries.where((e) => Vault.isFavorite(e) && (query.isEmpty || ['Title','UserName','URL','Notes'].any((k)=>Vault.field(e,k).toLowerCase().contains(query)))).toList()
      : _filter.isEmpty
        ? (query.isEmpty ? vault.entries.where((e) => e.parent == root).toList() : vault.entries.where((e) => ['Title','UserName','URL','Notes'].any((k)=>Vault.field(e,k).toLowerCase().contains(query))).toList())
        : query.isEmpty
          ? direct
          : vault.entries.where((e) => vault.inGroup(e, selectedGroup) && ['Title','UserName','URL','Notes'].any((k)=>Vault.field(e,k).toLowerCase().contains(query))).toList();
    return Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1050),
        child: Padding(padding: const EdgeInsets.fromLTRB(16,10,16,0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
              const Icon(Icons.lock_open, color: red, size: 28), const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.basename(vault.file.path), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold,fontSize:16)),
                Text('${vault.entries.length} registros • ${inGroup ? vault.groupPath(selectedGroup) : 'Cofre desbloqueado'}', maxLines:1, overflow:TextOverflow.ellipsis, style: const TextStyle(color:silver,fontSize:12)),
              ])),
              if (_bioAvailable || _bioEnrolled) IconButton(tooltip:_bioEnrolled?'Desativar biometria':'Ativar biometria', onPressed:_busy||_dirty?null:_manageBiometrics, icon:Icon(Icons.fingerprint,color:_bioEnrolled?Colors.greenAccent:silver)),
              IconButton(tooltip:'Alterar senha do cofre', onPressed:_busy||_dirty?null:_changeMasterPassword, icon:const Icon(Icons.key_outlined)),
              IconButton(tooltip:'Exportar cópia KDBX', onPressed:_busy||_dirty?null:_export, icon:const Icon(Icons.file_download_outlined)),
              IconButton(tooltip:'Bloquear cofre',onPressed:_busy?null:_lock,icon:const Icon(Icons.lock_outline,color:red)),
            ]))),
            if (_dirty) Row(children:[const Expanded(child:Text('Alterações não salvas',style:TextStyle(color:Colors.orangeAccent))),TextButton(onPressed:_busy?null:_save,child:const Text('Salvar novamente'))]),
            if (inGroup) Padding(padding:const EdgeInsets.only(bottom:8),child:Row(children:[
              IconButton(tooltip:'Voltar aos grupos',onPressed:()=>setState(() {_filter=selectedGroup.parent?.uuid.string ?? '';_selected.clear();_searchController.clear();_search='';}),icon:const Icon(Icons.arrow_back)),
              Expanded(child:Text(vault.groupPath(selectedGroup),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17),overflow:TextOverflow.ellipsis)),
              PopupMenuButton<String>(onSelected:(v){if(v=='child')_newGroup(parent:selectedGroup);if(v=='rename')_manageGroup('rename');if(v=='delete')_manageGroup('delete');if(v=='export')_exportSubset(group:selectedGroup);},itemBuilder:(_)=>const [
                PopupMenuItem(value:'child',child:Text('Novo subgrupo')),
                PopupMenuItem(value:'rename',child:Text('Renomear grupo')),
                PopupMenuItem(value:'delete',child:Text('Excluir grupo e conteúdo')),
                PopupMenuItem(value:'export',child:Text('Exportar grupo para novo cofre')),
              ]),
            ])),
            LayoutBuilder(builder:(context,limits){
              final search=TextField(controller:_searchController,enabled:!_busy,decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:inGroup?'Pesquisar neste grupo':'Pesquisar no cofre',isDense:true),onChanged:(v)=>setState(()=>_search=v));
              final add=FilledButton.icon(onPressed:_busy?null:()=>_edit(),icon:const Icon(Icons.add),label:const Text('Novo registro'));
              final newGroup=OutlinedButton.icon(onPressed:_busy?null:()=>_newGroup(parent:inGroup?selectedGroup:null),icon:const Icon(Icons.create_new_folder_outlined),label:const Text('Novo grupo'));
              return limits.maxWidth<520 ? Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[search,const SizedBox(height:8),Row(children:[Expanded(child:add),const SizedBox(width:8),Expanded(child:newGroup)])])
                : Row(children:[Expanded(child:search),const SizedBox(width:8),add,const SizedBox(width:8),newGroup]);
            }),
            if (_selected.isNotEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Wrap(spacing:8,runSpacing:6, crossAxisAlignment:WrapCrossAlignment.center,children:[
              Text('${_selected.length} selecionados'),
              TextButton(onPressed:()=>setState(()=>_selected.clear()),child:const Text('Cancelar seleção')),
              TextButton(onPressed:()=>setState(()=>_selected.addAll(visibleEntries.map((e)=>e.uuid.string)),),child:const Text('Selecionar todos')),
              OutlinedButton(onPressed:_busy?null:()=>_bulkAction('move',vault),child:const Text('Mover')),
              OutlinedButton(onPressed:_busy?null:()=>_bulkAction('copy',vault),child:const Text('Copiar')),
              OutlinedButton(onPressed:_busy?null:()=>_exportSubset(entries:vault.entries.where((e)=>_selected.contains(e.uuid.string)).toList()),child:const Text('Exportar selecionados')),
              OutlinedButton(onPressed:_busy?null:()=>_bulkAction('delete',vault),child:const Text('Excluir')),
            ])),
            if (_selected.isEmpty) Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()=>setState(()=>_selected.addAll(visibleEntries.map((e)=>e.uuid.string)),),child:const Text('Selecionar registros'))),
            Expanded(child:ListView(padding:const EdgeInsets.only(bottom:18),children:[
              if (showGroups)
                ...allGroups.map((g) => Card(
                      key: ValueKey(g.uuid.string),
                      child: ListTile(
                        leading: const Icon(Icons.folder, color: red),
                        title: Text(g.name,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                            '${g.entries.length} registros • ${g.groups.length} subgrupos'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            final siblings = selectedGroup.groups;
                            final idx = siblings.indexOf(g);
                            if (v == 'up' || v == 'down') {
                              setState(() => vault.reorderGroups(
                                  selectedGroup, idx, idx + (v == 'up' ? -1 : 2)));
                              _dirty = true;
                              _save();
                            }
                            if (v == 'rename') {
                              setState(() {
                                _filter = g.uuid.string;
                                _selected.clear();
                              });
                              _manageGroup('rename');
                            }
                            if (v == 'child') _newGroup(parent: g);
                            if (v == 'export') _exportSubset(group: g);
                            if (v == 'delete') {
                              setState(() {
                                _filter = g.uuid.string;
                                _selected.clear();
                              });
                              _manageGroup('delete');
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'up', child: Text('Mover para cima')),
                            PopupMenuItem(value: 'down', child: Text('Mover para baixo')),
                            PopupMenuItem(value: 'rename', child: Text('Renomear')),
                            PopupMenuItem(value: 'child', child: Text('Novo subgrupo')),
                            PopupMenuItem(value: 'export', child: Text('Exportar grupo para novo cofre')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Excluir grupo e conteúdo')),
                          ],
                        ),
                        onTap: () => setState(() {
                          _filter = g.uuid.string;
                          _selected.clear();
                          _searchController.clear();
                          _search = '';
                        }),
                      ),
                    )),
              if (visibleEntries.isNotEmpty) ...visibleEntries.map((entry){
                final user=Vault.field(entry,'UserName'); final url=Vault.field(entry,'URL'); final checked=_selected.contains(entry.uuid.string);
                return Card(key:ValueKey(entry.uuid.string),child:ListTile(
                  leading:_selected.isNotEmpty ? Checkbox(value:checked,onChanged:(v)=>setState(()=>v==true?_selected.add(entry.uuid.string):_selected.remove(entry.uuid.string))) : const CircleAvatar(backgroundColor:Color(0xFF49141C),foregroundColor:Color(0xFFFF5858),child:Icon(Icons.vpn_key_outlined)),
                  title:Text(_title(entry),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)),
                  subtitle:Text([url,user].where((s)=>s.isNotEmpty).join(' • '),maxLines:1,overflow:TextOverflow.ellipsis),
                  onLongPress:()=>setState(()=>_selected.add(entry.uuid.string)),
                  onTap:()=>_selected.isNotEmpty?setState(()=>checked?_selected.remove(entry.uuid.string):_selected.add(entry.uuid.string)):_details(entry),
                  trailing:Row(mainAxisSize:MainAxisSize.min,children:[
                    IconButton(tooltip: 'Editar registro',icon: const Icon(Icons.edit_outlined),onPressed: _busy ? null : () => _edit(entry),),
                    IconButton(tooltip:Vault.isFavorite(entry)?'Remover favorito':'Favoritar',color:Vault.isFavorite(entry)?Colors.amber:silver,icon:Icon(Vault.isFavorite(entry)?Icons.star:Icons.star_border),onPressed:_busy?null:()=>_favorite(entry)),
                    PopupMenuButton<String>(enabled:!_busy,onSelected:(v){
                      if(v=='edit')_edit(entry); if(v=='delete')_remove(entry); if (v == 'history') _history(entry); if(v=='move'||v=='copy')_singleTransfer(entry,v,vault); if(v=='select')setState(()=>_selected.add(entry.uuid.string));
                      if(v=='up'||v=='down'){final idx=visibleEntries.indexOf(entry);setState(()=>vault.reorderEntries(selectedGroup,idx,idx+(v=='up'?-1:2)));_dirty=true;_save();}
                    },itemBuilder:(_)=>const [
                      PopupMenuItem(value:'edit',child:Text('Editar')),
                      PopupMenuItem(value:'move',child:Text('Mover para grupo')),
                      PopupMenuItem(value:'copy',child:Text('Copiar para grupo')),
                      PopupMenuItem(value:'select',child:Text('Selecionar')),
                      PopupMenuItem(value:'up',child:Text('Mover para cima')),
                      PopupMenuItem(value:'down',child:Text('Mover para baixo')),
                      PopupMenuItem(value:'delete',child:Text('Excluir')),
                      PopupMenuItem(value: 'history',child: Text('Histórico de senhas'),),
                    ]),
                  ]),
                ));
              }),
              if (visibleEntries.isEmpty && allGroups.isEmpty) Padding(padding:const EdgeInsets.all(30),child:Center(child:Text(query.isNotEmpty?'Nenhum registro encontrado.':'Nenhum registro neste grupo.'))),
            ])),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vault = _vault;
    return Scaffold(
      appBar: AppBar(
        leading: _vault != null && _filter.isNotEmpty && _filter != '@favorites'
            ? IconButton(
                tooltip: 'Voltar aos grupos',
                icon: const Icon(Icons.arrow_back),
                onPressed: _busy ? null : () => setState(() {
                  _filter = _vault!.groupById(_filter).parent?.uuid.string ?? '';
                  _search = '';
                  _searchController.clear();
                }),
              )
            : null,
        title: const BrandTitle(),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: red),
        ),
      ),
      body: Stack(
        children: [
          IgnorePointer(
            ignoring: _busy,
            child: vault == null ? _welcome() : _records(vault),
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .72),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(25),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: red),
                          const SizedBox(height: 18),
                          Text(_status),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MasterPasswordChangeRequest {
  const MasterPasswordChangeRequest(this.currentPassword, this.newPassword);
  final String currentPassword;
  final String newPassword;
}

class ChangeMasterPasswordDialog extends StatefulWidget {
  const ChangeMasterPasswordDialog({super.key});

  @override
  State<ChangeMasterPasswordDialog> createState() =>
      _ChangeMasterPasswordDialogState();
}

class _ChangeMasterPasswordDialogState
    extends State<ChangeMasterPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _current.clear();
    _current.dispose();
    _newPassword.clear();
    _newPassword.dispose();
    _confirm.clear();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(
        context,
        MasterPasswordChangeRequest(_current.text, _newPassword.text),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Alterar senha do cofre'),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _current,
                    autofocus: true,
                    obscureText: _hidden,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Senha atual',
                    ),
                    validator: (value) => (value ?? '').isEmpty
                        ? 'Informe a senha atual.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _newPassword,
                    obscureText: _hidden,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Nova senha',
                      suffixIcon: IconButton(
                        tooltip: _hidden ? 'Mostrar senhas' : 'Ocultar senhas',
                        onPressed: () => setState(() => _hidden = !_hidden),
                        icon: Icon(_hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: (value) => (value ?? '').length < 12
                        ? 'Use pelo menos 12 caracteres.'
                        : value == _current.text
                            ? 'A nova senha deve ser diferente da atual.'
                            : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _hidden,
                    enableSuggestions: false,
                    autocorrect: false,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Redigite a nova senha',
                    ),
                    validator: (value) => value != _newPassword.text
                        ? 'As novas senhas não coincidem.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'A senha antiga deixará de funcionar. Guarde a nova senha: não é possível recuperá-la caso seja esquecida.',
                    style: TextStyle(color: silver, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _submit,
            child: const Text('Alterar senha'),
          ),
        ],
      );
}

class CreateRequest {
  const CreateRequest(this.name, this.password);
  final String name;
  final String password;
}

class CreateVaultDialog extends StatefulWidget {
  const CreateVaultDialog({super.key});
  @override
  State<CreateVaultDialog> createState() => _CreateVaultDialogState();
}

class _CreateVaultDialogState extends State<CreateVaultDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(text: 'MinhasSenhas');
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _name.dispose();
    _password.clear();
    _password.dispose();
    _confirm.clear();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, CreateRequest(_name.text.trim(), _password.text));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Criar cofre'),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Nome do cofre',
                      suffixText: '.kdbx',
                    ),
                    validator: (value) {
                      final name = value?.trim() ?? '';
                      if (name.isEmpty ||
                          name == '.' ||
                          name == '..' ||
                          name.endsWith('.') ||
                          RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(name) ||
                          RegExp(
                            r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
                            caseSensitive: false,
                          ).hasMatch(name)) {
                        return 'Informe um nome de arquivo válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: _hidden,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Senha mestra',
                      suffixIcon: IconButton(
                        tooltip: _hidden
                            ? 'Mostrar senha mestra'
                            : 'Ocultar senha mestra',
                        icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _hidden = !_hidden),
                      ),
                    ),
                    validator: (value) => (value ?? '').length < 12
                        ? 'Use pelo menos 12 caracteres.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _hidden,
                    enableSuggestions: false,
                    autocorrect: false,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Confirmar senha mestra',
                    ),
                    validator: (value) => value != _password.text
                        ? 'As senhas não coincidem.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Use uma senha longa e exclusiva. Não é possível recuperar uma senha mestra esquecida.',
                    style: TextStyle(color: silver, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Criar cofre')),
        ],
      );
}

class UnlockRequest {
  const UnlockRequest({this.password, this.biometricHash});
  final String? password;
  final Uint8List? biometricHash;
}

class PasswordDialog extends StatefulWidget {
  const PasswordDialog(
      {super.key,
      required this.name,
      this.onBiometric,
      this.confirmBiometric = false});
  final String name;
  final Future<Uint8List> Function()? onBiometric;
  final bool confirmBiometric;

  @override
  State<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<PasswordDialog> {
  final _password = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  bool _authenticating = false;
  String? _error;

  void _submit() {
    if (!_authenticating) {
      Navigator.pop(context, UnlockRequest(password: _password.text));
    }
  }

  Future<void> _biometric() async {
    setState(() {
      _authenticating = true;
      _error = null;
    });
    try {
      final hash = await widget.onBiometric!();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
        hash.fillRange(0, hash.length, 0);
        return;
      }
      Navigator.pop(context, UnlockRequest(biometricHash: hash));
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Biometria indisponível ou cancelada. Use a senha mestra.';
          _authenticating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.confirmBiometric
            ? 'Confirmar senha mestra'
            : 'Desbloquear cofre'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.lock, color: red, size: 45),
                const SizedBox(height: 10),
                Text(
                  widget.name,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 18),
                if (widget.confirmBiometric)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                        'A biometria será ativada apenas neste dispositivo. Continue guardando sua senha mestra.'),
                  ),
                TextField(
                  controller: _password,
                  enabled: !_authenticating,
                  autofocus: true,
                  obscureText: _hidden,
                  enableSuggestions: false,
                  autocorrect: false,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Senha mestra',
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Mostrar senha' : 'Ocultar senha',
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                if (widget.onBiometric != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _authenticating ? null : _biometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Usar biometria'),
                  ),
                  if (_error != null)
                    Text(_error!,
                        style: const TextStyle(color: Colors.orangeAccent)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _authenticating ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
              onPressed: _authenticating ? null : _submit,
              child:
                  Text(widget.confirmBiometric ? 'Confirmar' : 'Desbloquear')),
        ],
      );
}

const fields = <String, String>{
  'Title': 'Nome',
  'URL': 'Site / URL',
  'UserName': 'Usuário',
  'Password': 'Senha',
  'Notes': 'Observações',
};

class EntryDialog extends StatefulWidget {
  const EntryDialog({super.key, this.entry, this.vault, this.initialGroup});
  final KdbxEntry? entry;
  final Vault? vault;
  final KdbxGroup? initialGroup;

  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  final _form = GlobalKey<FormState>();
  late String _groupId = widget.initialGroup?.uuid.string ??
      widget.vault?.database.root.uuid.string ??
      '';
  late final Map<String, TextEditingController> _controllers = {
    for (final key in fields.keys)
      key: TextEditingController(
        text: widget.entry == null ? '' : Vault.field(widget.entry!, key),
      ),
  };
  bool _hidden = true;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.clear();
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, <String, String>{
      for (final entry in _controllers.entries) entry.key: entry.value.text,
      if (widget.vault != null) '__omegaGroup': _groupId,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.entry == null ? 'Novo registro' : 'Editar registro'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.vault != null) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _groupId,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Categoria / grupo'),
                      items: [
                        DropdownMenuItem(
                            value: widget.vault!.database.root.uuid.string,
                            child: const Text('Sem categoria')),
                        for (final group in widget.vault!.groups)
                          DropdownMenuItem(
                              value: group.uuid.string,
                              child: Text(widget.vault!.groupPath(group),
                                  overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (value) => setState(() => _groupId = value!),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final field in fields.entries) ...[
                    TextFormField(
                      controller: _controllers[field.key],
                      autofocus: field.key == 'Title',
                      obscureText: field.key == 'Password' && _hidden,
                      enableSuggestions: false,
                      autocorrect: false,
                      maxLines: field.key == 'Notes' ? 3 : 1,
                      keyboardType: field.key == 'URL'
                          ? TextInputType.url
                          : TextInputType.text,
                      decoration: InputDecoration(
                        labelText: field.value,
                        suffixIcon: field.key == 'Password'
                            ? IconButton(
                                tooltip:
                                    _hidden ? 'Mostrar senha' : 'Ocultar senha',
                                onPressed: () =>
                                    setState(() => _hidden = !_hidden),
                                icon: Icon(
                                  _hidden
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              )
                            : null,
                      ),
                      validator: field.key == 'Title'
                          ? (_) => _controllers.values.every(
                                (controller) => controller.text.trim().isEmpty,
                              )
                                  ? 'Preencha pelo menos um campo.'
                                  : null
                          : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Salvar')),
        ],
      );
}

class EntryDetailsDialog extends StatefulWidget {
  const EntryDetailsDialog({
    super.key,
    required this.entry,
    required this.onCopy,
    this.onOpenUrl,
  });
  final KdbxEntry entry;
  final Future<void> Function(String) onCopy;
  final Future<void> Function(String)? onOpenUrl;

  @override
  State<EntryDetailsDialog> createState() => _EntryDetailsDialogState();
}

class _EntryDetailsDialogState extends State<EntryDetailsDialog> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final title = Vault.field(widget.entry, 'Title');
    return AlertDialog(
      title: Text(title.trim().isEmpty ? 'Registro' : title),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in fields.entries.where(
                (item) => item.key != 'Title',
              ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _field(field.key, field.value),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }

  Widget _field(String key, String label) {
    final value = Vault.field(widget.entry, key);
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Row(
        children: [
          Expanded(
            child: key == 'URL' &&
                    websiteUri(value) != null &&
                    widget.onOpenUrl != null
                ? InkWell(
                    onTap: () => widget.onOpenUrl!(value),
                    child: Text(value,
                        style: const TextStyle(
                            color: Colors.lightBlueAccent,
                            decoration: TextDecoration.underline)),
                  )
                : Text(
                    value.isEmpty
                        ? '—'
                        : key == 'Password' && _hidden
                            ? '••••••••••••'
                            : value,
                  ),
          ),
          if (key == 'Password' && value.isNotEmpty)
            IconButton(
              tooltip: _hidden ? 'Mostrar senha' : 'Ocultar senha',
              icon: Icon(
                _hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          if (value.isNotEmpty)
            IconButton(
              tooltip: 'Copiar',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => widget.onCopy(value),
            ),
        ],
      ),
    );
  }
}

/// Apenas URLs da web; nunca inicia protocolos de sistema, arquivos ou scripts.
Uri? websiteUri(String value) {
  final text = value.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s')) || text.contains('\\')) {
    return null;
  }
  var uri = Uri.tryParse(text);
  if (uri == null) return null;
  if (!uri.hasScheme) uri = Uri.tryParse('https://$text');
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme.toLowerCase()) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

class ExportPasswordDialog extends StatefulWidget {
  const ExportPasswordDialog({super.key, required this.initialName});
  final String initialName;

  @override
  State<ExportPasswordDialog> createState() => _ExportPasswordDialogState();
}

class _ExportPasswordDialogState extends State<ExportPasswordDialog> {
  late final TextEditingController _name;
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final password = _password.text;
    if (name.isEmpty) return;
    if (password.length < 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A senha do novo cofre deve ter pelo menos 12 caracteres.')),
      );
      return;
    }
    if (password != _confirm.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('As senhas não coincidem.')),
      );
      return;
    }
    Navigator.pop(context, {'name': name, 'password': password});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Exportar para novo cofre'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _name, autofocus: true, decoration: const InputDecoration(labelText: 'Nome do novo cofre')),
      const SizedBox(height: 12),
      TextField(controller: _password, obscureText: _obscure, decoration: InputDecoration(labelText: 'Nova senha (mínimo 12 caracteres)', suffixIcon: IconButton(onPressed: ()=>setState(()=>_obscure=!_obscure), icon: Icon(_obscure?Icons.visibility:Icons.visibility_off)))),
      const SizedBox(height: 12),
      TextField(controller: _confirm, obscureText: _obscure, decoration: const InputDecoration(labelText: 'Confirmar nova senha'), onSubmitted: (_) => _submit()),
      const SizedBox(height: 8),
      const Text('O arquivo exportado será independente. A senha do cofre original não será alterada.', style: TextStyle(color: silver, fontSize: 12)),
    ])),
    actions: [
      TextButton(onPressed: ()=>Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _submit, child: const Text('Exportar')),
    ],
  );
}

class PasswordHistoryDialog extends StatefulWidget {
  const PasswordHistoryDialog(
      {super.key, required this.entry, required this.onCopy});
  final KdbxEntry entry;
  final Future<void> Function(String) onCopy;

  @override
  State<PasswordHistoryDialog> createState() => _PasswordHistoryDialogState();
}

class _PasswordHistoryDialogState extends State<PasswordHistoryDialog> {
  final _revealed = <KdbxEntry>{};

  String _date(KdbxEntry entry) {
    final time = entry.times.modification.time?.toLocal();
    if (time == null) return 'Data não disponível';
    String two(int part) => part.toString().padLeft(2, '0');
    return '${two(time.day)}/${two(time.month)}/${time.year} às ${two(time.hour)}:${two(time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final versions = widget.entry.history.reversed
        .where((entry) => Vault.field(entry, 'Password').isNotEmpty)
        .toList();
    return AlertDialog(
      title: const Text('Histórico de senhas'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (versions.isEmpty)
                const Text('Nenhuma senha anterior registrada.'),
              for (final version in versions)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Versão de ${_date(version)}',
                            style: const TextStyle(fontSize: 12)),
                        Row(
                          children: [
                            Expanded(
                                child: Text(_revealed.contains(version)
                                    ? Vault.field(version, 'Password')
                                    : '••••••••••••')),
                            IconButton(
                              tooltip: _revealed.contains(version)
                                  ? 'Ocultar senha anterior'
                                  : 'Mostrar senha anterior',
                              icon: Icon(_revealed.contains(version)
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined),
                              onPressed: () => setState(() =>
                                  _revealed.contains(version)
                                      ? _revealed.remove(version)
                                      : _revealed.add(version)),
                            ),
                            IconButton(
                              tooltip: 'Copiar senha anterior',
                              icon: const Icon(Icons.copy_outlined),
                              onPressed: () => widget
                                  .onCopy(Vault.field(version, 'Password')),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: Vault.field(version, 'Password') ==
                                  Vault.field(widget.entry, 'Password')
                              ? null
                              : () => Navigator.pop(context, version),
                          icon: const Icon(Icons.restore, size: 18),
                          label: const Text('Restaurar senha'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.entry.history.isNotEmpty)
          TextButton(
              onPressed: () => Navigator.pop(context, 'clear'),
              child: const Text('Limpar histórico')),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar')),
      ],
    );
  }
}
