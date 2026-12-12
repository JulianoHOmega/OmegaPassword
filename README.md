<div align="center">

<img src="assets/branding/omega_icon.png" alt="Logotipo do OmegaPassword" width="160">

# OmegaPassword

### Suas senhas. Seu cofre. Seu controle.

**Gerenciador de senhas gratuito, offline e multiplataforma.**

Organize suas credenciais em um cofre criptografado, sem criar uma conta e sem depender de um servidor.

![Versão](https://img.shields.io/badge/Vers%C3%A3o-1.0-C81024?style=for-the-badge)
![KDBX](https://img.shields.io/badge/Cofre-KDBX%204.1-20232A?style=for-the-badge)
![Offline](https://img.shields.io/badge/Modo-Offline-20232A?style=for-the-badge)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Licença](https://img.shields.io/badge/Licen%C3%A7a-MIT-C81024?style=for-the-badge)

[![Windows](https://img.shields.io/badge/Windows-Baixar-C81024?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-windows.zip)
[![Linux](https://img.shields.io/badge/Linux-Baixar-C81024?style=for-the-badge&logo=linux&logoColor=white)](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-linux.zip)
[![Android](https://img.shields.io/badge/Android-Baixar-C81024?style=for-the-badge&logo=android&logoColor=white)](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-apk.zip)

[Release v1.0](https://github.com/JulianoHOmega/OmegaPassword/releases/tag/v1.0) · [Reportar problema](https://github.com/JulianoHOmega/OmegaPassword/issues) · [OmegaSoftwareBr](https://omegasoftwarebr.github.io/)

</div>

---

## 🔐 O que é o OmegaPassword?

O **OmegaPassword** é um gerenciador de senhas de código aberto, desenvolvido em Flutter para **Windows, Linux e Android**. Seu objetivo é oferecer uma maneira simples de armazenar, organizar e consultar credenciais em um cofre local protegido por senha mestra.

Diferentemente de serviços baseados em contas na nuvem, o OmegaPassword mantém as informações em arquivos **KDBX**, um formato de banco de dados criptografado documentado publicamente. Você escolhe onde guardar as suas cópias e como transferi-las entre dispositivos.

A interface em português segue a identidade visual da OmegaSoftwareBr: preto, vermelho e prata.

## ✨ Recursos da versão 1.0

| Recurso | Descrição |
| --- | --- |
| 🔒 Cofres criptografados | Crie e abra arquivos KDBX protegidos por senha mestra. |
| 🗝️ Registros | Armazene nome, site/URL, usuário, senha e observações. |
| 📁 Organização | Crie categorias, grupos e subgrupos e mova registros entre eles. |
| ⭐ Favoritos | Marque as credenciais que utiliza com maior frequência. |
| 🔎 Pesquisa global | Encontre registros por nome, usuário, URL, observações ou caminho do grupo, sem pesquisar o conteúdo das senhas. |
| 🌐 Links clicáveis | Abra endereços HTTP e HTTPS no navegador do sistema quando desejar. |
| 👁️ Visualização | Oculte ou revele senhas e copie informações para a área de transferência. |
| 🕓 Histórico de senhas | Consulte, copie, restaure ou limpe versões anteriores de uma senha. |
| 👆 Biometria | Desbloqueio opcional em dispositivos Android 11 ou superiores com biometria forte e proteção de hardware compatíveis. |
| 💾 Portabilidade | Exporte uma cópia criptografada do cofre e abra-a em outro dispositivo com a senha mestra. |
| 📴 Modo offline | Crie, abra, edite e consulte cofres sem internet, cadastro ou servidor. |

### Disponibilidade

| Funcionalidade | Windows | Linux | Android |
| --- | :---: | :---: | :---: |
| Cofres KDBX e senha mestra | ✅ | ✅ | ✅ |
| Categorias, grupos e subgrupos | ✅ | ✅ | ✅ |
| Favoritos e pesquisa global | ✅ | ✅ | ✅ |
| Links, cópia e histórico de senhas | ✅ | ✅ | ✅ |
| Exportação de cofres | ✅ | ✅ | ✅ |
| Biometria opcional | — | — | ✅* |

\* Requer Android 11 ou superior, biometria forte cadastrada e suporte adequado do Android Keystore. A senha mestra permanece disponível em todas as plataformas.

---

## ⬇️ Download — versão 1.0

| Plataforma | Formato | Download |
| --- | --- | --- |
| Windows 64 bits | ZIP | [OmegaPassword-windows.zip](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-windows.zip) |
| Linux 64 bits | ZIP | [OmegaPassword-linux.zip](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-linux.zip) |
| Android | APK dentro de ZIP | [OmegaPassword-apk.zip](https://github.com/JulianoHOmega/OmegaPassword/releases/download/v1.0/OmegaPassword-apk.zip) |

Todos os downloads acima correspondem à [Release v1.0](https://github.com/JulianoHOmega/OmegaPassword/releases/tag/v1.0) no GitHub.

### 🖥️ Windows

1. Baixe e extraia o ZIP para uma pasta.
2. Execute **OmegaPassword.exe**.
3. Mantenha o executável e os demais arquivos do programa na mesma pasta.

Se houver outro ZIP dentro do pacote, extraia-o antes de executar.

### 🐧 Linux

1. Baixe e extraia o ZIP. Se ele contiver um arquivo TAR.GZ, extraia-o também.
2. Abra a pasta extraída e execute **OmegaPassword**.
3. Se necessário, conceda permissão de execução ao arquivo:

```bash
chmod +x OmegaPassword
./OmegaPassword
```

O aplicativo desktop pode depender de bibliotecas GTK e de um seletor de arquivos como Zenity, KDialog ou Qarma, conforme a distribuição.

### 📱 Android

1. Baixe e extraia o ZIP.
2. Abra o arquivo **APK** extraído.
3. Se solicitado, autorize a instalação de aplicativos dessa origem para instalar o OmegaPassword.

Baixe o aplicativo apenas do repositório oficial. Antes de atualizar ou desinstalar, exporte seus cofres para um local seguro. Uma atualização com assinatura diferente pode exigir a desinstalação da versão anterior, o que pode apagar os dados locais.

---

## 🚀 Como começar

1. Abra o OmegaPassword e selecione **Criar novo cofre**.
2. Escolha o nome e defina uma senha mestra longa, forte e exclusiva.
3. Crie suas categorias, grupos e subgrupos conforme desejar.
4. Adicione registros com as informações de cada conta.
5. Use a pesquisa e os favoritos para localizar suas credenciais.
6. Bloqueie o cofre quando terminar de utilizá-lo.

### Exemplo de organização

```text
MinhasSenhas.kdbx
├── Pessoais
│   ├── E-mail
│   └── Redes sociais
├── Trabalho
│   ├── Sistemas
│   └── Serviços
└── Entretenimento
    ├── Jogos
    └── Streaming
```

Você pode criar quantos níveis de organização precisar. Os grupos, registros, favoritos e histórico são armazenados no próprio cofre.

## 🛡️ Privacidade e criptografia

O OmegaPassword utiliza a biblioteca [kpasslib](https://pub.dev/packages/kpasslib) para ler e gravar o formato KDBX. Os cofres criados pelo aplicativo utilizam:

- **KDBX 4.1** como formato de armazenamento;
- **AES-256** para criptografia;
- **Argon2id** para derivação de chave a partir da senha mestra (32 MiB de memória, 3 iterações e 1 lane);
- Criptografia e descriptografia no próprio dispositivo.

O arquivo KDBX permanece criptografado mesmo quando acessado diretamente por outro aplicativo ou copiado para outro local. A senha mestra não é armazenada em texto comum dentro do cofre. O programa não exige conta, chave de API ou serviço remoto para funcionar.

> [!IMPORTANT]
> Não existe recuperação de senha mestra esquecida pelo OmegaPassword. Guarde sua senha mestra e mantenha cópias de segurança dos cofres em locais seguros.

O projeto ainda não passou por uma auditoria independente de segurança. Um cofre desbloqueado, senhas copiadas para a área de transferência e um dispositivo comprometido podem expor informações. O aplicativo não inclui bloqueio automático por inatividade, integração com navegador, preenchimento automático, TOTP, arquivo-chave ou sincronização automática nesta versão.

### 👆 Desbloqueio biométrico no Android

1. Abra o cofre com a senha mestra.
2. Toque no ícone de biometria no cabeçalho.
3. Confirme a senha mestra e realize a autenticação biométrica.
4. Nos próximos acessos a esse cofre, utilize a biometria quando a opção estiver disponível.

A ativação é individual por cofre e dispositivo. Uma credencial equivalente à senha é cifrada localmente com AES-GCM por uma chave do Android Keystore que exige autenticação biométrica forte a cada uso. A chave deve ser protegida por hardware. A credencial biométrica não é incluída no arquivo KDBX.

Caso a biometria deixe de funcionar, utilize a senha mestra para abrir o cofre e reconfigure a opção.

## 📦 Armazenamento e backups

| Plataforma | Onde o cofre fica armazenado |
| --- | --- |
| Windows e Linux | No local escolhido ao criar ou abrir o arquivo KDBX. |
| Android | Na área privada do aplicativo. A importação cria uma cópia local, sem alterar automaticamente o arquivo de origem. |

Para levar suas senhas a outro dispositivo:

1. Faça uma cópia do arquivo **.kdbx** ou utilize a função de exportação do cofre.
2. Transfira a cópia de maneira segura para o outro dispositivo.
3. Abra ou importe o arquivo no OmegaPassword.
4. Digite a mesma senha mestra.

Não é necessário recriar os registros. A biometria deverá ser configurada novamente no dispositivo de destino. A transferência não sincroniza alterações entre as cópias: mantenha controle sobre qual arquivo é o mais recente. Evite editar o mesmo cofre simultaneamente em dois aplicativos.

O formato KDBX possibilita interoperabilidade com outros gerenciadores compatíveis, mas não há garantia de suporte a todas as variantes e recursos de outros clientes. Faça uma cópia de segurança antes de testar a abertura e edição em outro programa.

---

## 🧰 Tecnologias e desenvolvimento

- **Flutter / Dart** — interface compartilhada entre Windows, Linux e Android.
- **kpasslib** — leitura e escrita de cofres KDBX.
- **Android Keystore** — autenticação biométrica protegida no Android.
- **GitHub Actions** — análise, testes e compilação para as três plataformas.

Para obter o código-fonte e contribuir, consulte o [guia de contribuição](CONTRIBUTING.md).

## 📄 Licença

O OmegaPassword é disponibilizado sob a [Licença MIT](LICENSE). As bibliotecas utilizadas possuem suas próprias licenças; consulte [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Projeto independente, sem afiliação oficial ao KeePass ou KeePassXC. A [especificação pública do formato KDBX](https://keepass.info/help/kb/kdbx.html) está disponível para consulta.

## 💬 Suporte e contribuições

- Encontrou um problema ou tem uma sugestão? Abra uma [Issue](https://github.com/JulianoHOmega/OmegaPassword/issues).
- Deseja contribuir com código ou documentação? Leia o [CONTRIBUTING](CONTRIBUTING.md).
- Não publique senhas, cofres reais, credenciais, chaves privadas ou detalhes de vulnerabilidades exploráveis em Issues públicas.

## 🔗 Outros projetos OmegaSoftwareBr

| Projeto | Descrição |
| --- | --- |
| [OmegaCollection](https://github.com/JulianoHOmega/OmegaCollection) | Gerenciador de bancos de dados pessoais. |
| [OmegaSub](https://github.com/JulianoHOmega/OmegaSub) | Busca e download de legendas em PT-BR. |
| [OmegaPs2Store](https://github.com/JulianoHOmega/OmegaPs2Store) | Pesquisa e download para o universo PlayStation 2. |

---

<div align="center">

**Desenvolvido por [Juliano Henich (JulianoHOmega)](https://github.com/JulianoHOmega)**

**[OmegaSoftwareBr](https://omegasoftwarebr.github.io/)**

Organização, praticidade e tecnologia.

</div>
