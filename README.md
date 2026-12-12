# OmegaPassword

**Gerenciador de senhas offline • OmegaSoftwareBr**

Versão em desenvolvimento, baseada na
identidade visual e na estrutura multiplataforma do OmegaCollection.
Interface em português, tema escuro com vermelho e prata, sem cadastro
ou servidor. Não é uma versão final nem auditada: use dados fictícios
enquanto a segurança e a compatibilidade são validadas.

## Nesta etapa

- Criar e abrir cofres KDBX (senha mestra e confirmação na criação).
- Guardar nome, site/URL, usuário, senha e observações.
- Visualizar, editar, excluir e pesquisar globalmente por nome, usuário, URL,
  observações e categorias, sem pesquisar senhas.
- Categorias, grupos e subgrupos KDBX; mover registros e gerenciar grupos.
- Favoritos gravados nas tags do KDBX.
- Links HTTP e HTTPS clicáveis, abertos no navegador do sistema sob demanda.
- Histórico KDBX de senhas anteriores, com visualização, cópia, restauração
  e limpeza, disponível somente após desbloquear o cofre.
- Biometria opcional no Android 11 ou superior, quando houver biometria forte
  cadastrada e chave protegida por hardware com autenticação por operação.
- Ocultar/revelar a senha, copiar usuário e senha.
- Salvar cada modificação de forma criptografada e fechar/bloquear o cofre.
- Exportar uma cópia KDBX; o arquivo é independente do dispositivo.
- Identidade própria no executável Windows, janela/bundle Linux e APK/launcher Android.
- Workflow GitHub Actions para os três sistemas.

Não há arquivo-chave, TOTP, sincronização, extensões,
bloqueio por inatividade ou restrições especiais de rede nesta etapa.
A senha mestra não é recuperável; preserve o arquivo e uma cópia segura.
Não coloque cofres ou senhas reais no GitHub.

## Biometria no Android

Desbloqueie o cofre com a senha mestra e toque no ícone de digital no cabeçalho.
Confirme a senha mestra e faça a autenticação biométrica do sistema. A ativação
é individual por cofre e dispositivo. O desbloqueio segue disponível por senha
mestra. A credencial equivalente à senha é cifrada com AES-GCM por uma chave
Android Keystore que exige biometria forte para cada uso; não está no KDBX,
não é enviada a servidor e não entra no backup do aplicativo. A chave deve
ser protegida por hardware; o dispositivo pode recusar a ativação.
Se a biometria for alterada/inutilizada, abra com a senha mestra, desative
a biometria anterior e configure novamente. Windows, Linux e dispositivos
Android incompatíveis continuam usando a senha mestra. A biometria não
substitui a necessidade de guardar a senha mestra.

## Armazenamento

A biblioteca Dart **kpasslib 1.1.3** (MIT) é usada para ler e gravar
KDBX de verdade, em vez de um JSON renomeado. Novos cofres usam KDBX 4.1,
AES-256 e Argon2id (32 MiB, 3 iterações, 1 lane); o conteúdo é autenticado
pelo formato. A criptografia é local. Não existe cadastro, chave de API
nem senha mestra gravada em texto comum.

- **Windows/Linux:** escolha o local do arquivo .kdbx ao criar; o programa
  trabalha diretamente com esse arquivo.
- **Android:** cofres criados/importados ficam na área privada do aplicativo.
  Importe um KDBX externo para criar uma cópia. Use o botão de exportação para
  salvar uma cópia criptografada em Downloads, armazenamento externo ou outro
  destino escolhido pelo seletor do Android. Desinstalar pode apagar a cópia
  local; exporte antes. O Android não edita automaticamente o arquivo de origem.
  O APK inicial é uma build de teste com assinatura de desenvolvimento.
  Antes da distribuição e de upgrades, configure uma assinatura de release persistente.
  Se uma atualização exigir desinstalação, exporte o KDBX primeiro.
- **Portabilidade:** mova/copie somente o KDBX exportado e use a mesma senha
  mestra. A versão inicial usa somente senha, sem arquivo-chave.
- Se uma gravação falhar, a interface avisa e permite tentar novamente.
  A gravação usa um arquivo criptografado temporário no mesmo volume e verifica
  alterações externas. Não edite o mesmo cofre simultaneamente em dois apps.
  Bloqueios residuais `.kdbx.lock.write` podem permanecer após encerramento
  abrupto; só remova um após confirmar que nenhuma instância está gravando.

A biblioteca implementa criptografia em Dart. Os arquivos devem ser tratados
como experimentais até a revisão independente. A memória de processo, a área
de transferência e dispositivos infectados continuam sendo riscos (limpeza
automática e demais proteções avançadas ficam para commits posteriores).
Apesar do padrão KDBX, não há garantia de interoperabilidade com todas as
variantes/recursos de outros clientes.

## Compilar no GitHub

Crie um repositório **OmegaPassword** e envie o conteúdo deste projeto,
incluindo a pasta oculta `.github`. A Action gera as plataformas com Flutter
3.35.7, aplica os ícones, instala dependências, analisa, testa e compila.

Ao finalizar, os artefatos ficam em **Actions → Build OmegaPassword → Artifacts**:

- OmegaPassword-Windows.zip — extraia todos os arquivos e execute OmegaPassword.exe.
- OmegaPassword-Linux.tar.gz — extraia todos os arquivos e execute OmegaPassword.
  A imagem OmegaPassword.png também vai no bundle. O seletor de arquivos
  requer zenity, kdialog ou qarma no sistema. Arquivos TAR.GZ e APK em um
  gerenciador de arquivos podem apresentar o ícone padrão do sistema.
- OmegaPassword-Android.apk — arquivo APK para instalar.

A criação de tag iniciada por `v` prepara um release **rascunho/pré-release**
após as três compilações. A publicação final é manual.

## Desenvolvimento local

Requer Flutter 3.35.7 (Dart 3.9.2) e o ambiente nativo de cada plataforma.
Os projetos nativos já estão incluídos; o comando create abaixo é idempotente
e complementa arquivos locais gerados (ex.: Gradle wrapper).

```sh
flutter create --platforms=windows,linux,android --project-name omega_password --org br.com.omegasoftwarebr --no-pub .
python scripts/apply_branding.py
flutter pub get
flutter analyze
flutter test
flutter run -d windows  # ou linux ou dispositivo Android
```

Os testes usam exclusivamente dados fictícios e verificam formato KDBX 4.1,
ausência dos campos em texto puro, senha incorreta, alteração de bytes, cópia
portátil, importação, edição, exclusão e não sobrescrita de arquivo existente.
O utilitário `dart run tool/interop_sample.dart /caminho/novo.kdbx` cria um
cofre fictício para ensaios com outros clientes. O teste independente foi
realizado com PyKeePass, que leu os campos e a senha fictícios.

## Licença

Código do OmegaPassword licenciado sob MIT (veja LICENSE). As dependências
têm suas próprias licenças, incluindo kpasslib (MIT), cuja implementação é
independente do OmegaPassword. Veja THIRD_PARTY_NOTICES.md. KDBX é um formato
documentado publicamente. OmegaPassword é um projeto independente, sem
afiliação oficial com KeePass ou KeePassXC.

Especificação: https://keepass.info/help/kb/kdbx.html
Biblioteca: https://pub.dev/packages/kpasslib
