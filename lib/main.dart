import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kpasslib/kpasslib.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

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

  void _unlocked(Vault vault) {
    if (!mounted) return;
    setState(() {
      _vault = vault;
      _recent = vault.file;
      _dirty = false;
      _search = '';
      _searchController.clear();
    });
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

  Future<String?> _askPassword(String name) => showDialog<String>(
        context: context,
        builder: (_) => PasswordDialog(name: name),
      );

  Future<void> _openLocal(File file) async {
    if (_busy) return;
    final password = await _askPassword(p.basename(file.path));
    if (password == null || !mounted) return;
    await _perform(
      'Desbloqueando cofre…',
      () async {
        _unlocked(await Vault.open(file, password));
      },
      'Não foi possível abrir o cofre. Senha incorreta, arquivo inválido ou formato não suportado.',
    );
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

  Future<void> _edit([KdbxEntry? entry]) async {
    final vault = _vault;
    if (_busy || vault == null) return;
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => EntryDialog(entry: entry),
    );
    if (values == null || !mounted || _vault != vault) return;
    setState(() {
      if (entry == null) {
        vault.add(values);
      } else {
        vault.update(entry, values);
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

  Future<void> _copy(String value) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    _message('Copiado para a área de transferência.');
  }

  String _title(KdbxEntry entry) {
    final title = Vault.field(entry, 'Title').trim();
    return title.isEmpty ? 'Sem título' : title;
  }

  Future<void> _details(KdbxEntry entry) => showDialog<void>(
        context: context,
        builder: (_) => EntryDetailsDialog(entry: entry, onCopy: _copy),
      );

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
                const SizedBox(height: 24),
                const Text(
                  'OmegaSoftwareBr  •  Versão de desenvolvimento 0.1.0',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _records(Vault vault) {
    final entries = vault.entries;
    final query = _search.trim().toLowerCase();
    final visible = entries
        .where(
          (entry) =>
              query.isEmpty ||
              ['Title', 'UserName', 'URL'].any(
                (key) => Vault.field(entry, key).toLowerCase().contains(query),
              ),
        )
        .toList()
      ..sort(
        (a, b) => _title(a).toLowerCase().compareTo(_title(b).toLowerCase()),
      );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1050),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_open, color: red, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.basename(vault.file.path),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              '${entries.length} ${entries.length == 1 ? 'registro' : 'registros'} • Cofre desbloqueado',
                              style: const TextStyle(
                                color: silver,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Exportar cópia KDBX',
                        onPressed: _busy || _dirty ? null : _export,
                        icon: const Icon(Icons.file_download_outlined),
                      ),
                      IconButton(
                        tooltip: 'Bloquear e fechar cofre',
                        onPressed: _busy ? null : _lock,
                        icon: const Icon(Icons.lock_outline, color: red),
                      ),
                    ],
                  ),
                ),
              ),
              if (_dirty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Alterações não salvas',
                          style: TextStyle(color: Colors.orangeAccent),
                        ),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _save,
                        child: const Text('Salvar novamente'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, limits) {
                  final search = TextField(
                    controller: _searchController,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Pesquisar registros',
                      isDense: true,
                    ),
                    onChanged: (value) => setState(() => _search = value),
                  );
                  final add = FilledButton.icon(
                    icon: const Icon(Icons.add),
                    onPressed: _busy ? null : () => _edit(),
                    label: const Text('Novo registro'),
                  );
                  return limits.maxWidth < 520
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [search, const SizedBox(height: 10), add],
                        )
                      : Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 12),
                            add,
                          ],
                        );
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              entries.isEmpty
                                  ? Icons.key_outlined
                                  : Icons.search_off,
                              size: 48,
                              color: silver.withValues(alpha: .6),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              entries.isEmpty
                                  ? 'Seu cofre está vazio.'
                                  : 'Nenhum registro encontrado.',
                            ),
                            if (entries.isEmpty)
                              const Text(
                                'Adicione seu primeiro registro.',
                                style: TextStyle(color: Colors.grey),
                              ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: visible.length,
                        padding: const EdgeInsets.only(bottom: 16),
                        itemBuilder: (context, index) {
                          final entry = visible[index];
                          final user = Vault.field(entry, 'UserName');
                          final url = Vault.field(entry, 'URL');
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFF49141C),
                                foregroundColor: Color(0xFFFF5858),
                                child: Icon(Icons.vpn_key_outlined),
                              ),
                              title: Text(
                                _title(entry),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                [user, url]
                                    .where((value) => value.isNotEmpty)
                                    .join(' • '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: _busy ? null : () => _details(entry),
                              trailing: PopupMenuButton<String>(
                                enabled: !_busy,
                                tooltip: 'Opções do registro',
                                onSelected: (option) {
                                  switch (option) {
                                    case 'view':
                                      _details(entry);
                                      break;
                                    case 'edit':
                                      _edit(entry);
                                      break;
                                    case 'copyUser':
                                      _copy(user);
                                      break;
                                    case 'copyPassword':
                                      _copy(Vault.field(entry, 'Password'));
                                      break;
                                    case 'delete':
                                      _remove(entry);
                                      break;
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'view',
                                    child: Text('Visualizar'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Editar'),
                                  ),
                                  PopupMenuItem(
                                    value: 'copyUser',
                                    enabled: user.isNotEmpty,
                                    child: const Text('Copiar usuário'),
                                  ),
                                  PopupMenuItem(
                                    value: 'copyPassword',
                                    enabled: Vault.field(
                                      entry,
                                      'Password',
                                    ).isNotEmpty,
                                    child: const Text('Copiar senha'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Excluir'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vault = _vault;
    return Scaffold(
      appBar: AppBar(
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

class PasswordDialog extends StatefulWidget {
  const PasswordDialog({super.key, required this.name});
  final String name;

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

  void _submit() => Navigator.pop(context, _password.text);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Desbloquear cofre'),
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
                TextField(
                  controller: _password,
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
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Desbloquear')),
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
  const EntryDialog({super.key, this.entry});
  final KdbxEntry? entry;

  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  final _form = GlobalKey<FormState>();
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
  });
  final KdbxEntry entry;
  final Future<void> Function(String) onCopy;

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
            child: Text(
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
