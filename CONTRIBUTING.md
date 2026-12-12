# Contribuindo com o OmegaPassword

Obrigado pelo interesse em melhorar o **OmegaPassword**! Contribuições de código, documentação, testes, acessibilidade, correções e sugestões são bem-vindas.

O projeto tem uma proposta clara: um gerenciador de senhas **offline, simples, multiplataforma e baseado em KDBX**, que permita ao usuário manter o controle de suas informações.

## 1. Antes de começar

- Consulte as [Issues](https://github.com/JulianoHOmega/OmegaPassword/issues) existentes para evitar duplicações.
- Para mudanças maiores, abra uma Issue descrevendo a proposta e sua justificativa antes de implementar.
- Priorize segurança, privacidade, simplicidade, compatibilidade e preservação dos cofres existentes.
- Evite alterações que introduzam conexão obrigatória, cadastro, dependência de servidores ou coleta de dados.

## 2. Ambiente de desenvolvimento

O projeto utiliza Flutter **3.35.7** e Dart **3.9.2**, conforme o workflow de compilação. Instale o Flutter SDK, Python 3 e as ferramentas nativas da plataforma desejada.

- **Windows:** Visual Studio com a carga de trabalho de desenvolvimento desktop em C++.
- **Linux:** Clang, CMake, Ninja, pkg-config, GTK 3 e liblzma; instale também um seletor de arquivos compatível.
- **Android:** Android SDK, JDK 17 e um emulador ou aparelho para testes.

Consulte o [guia oficial de instalação do Flutter](https://docs.flutter.dev/get-started/install).

Faça um fork do repositório e clone seu fork:

```bash
git clone https://github.com/SEU-USUARIO/OmegaPassword.git
cd OmegaPassword
git checkout -b fix/descricao-da-alteracao
```

Gere os arquivos de suporte nativo, aplique a identidade visual e obtenha as dependências:

```bash
flutter doctor
flutter create --platforms=windows,linux,android --project-name omega_password --org br.com.omegasoftwarebr --no-pub .
python scripts/apply_branding.py
flutter pub get
```

Execute o aplicativo na plataforma desejada:

```bash
flutter run -d windows
# ou
flutter run -d linux
# ou liste os dispositivos Android disponíveis:
flutter devices
flutter run -d ID_DO_DISPOSITIVO
```

## 3. Padrões de código e testes

- Use nomes claros, consistentes com o projeto, e siga as convenções de Dart e Kotlin.
- Mantenha a interface em português do Brasil e a identidade visual em preto, vermelho e prata.
- Restrinja cada alteração a um objetivo. Evite reformatações, renomeações e atualizações de dependências sem relação com a proposta.
- Preserve o formato KDBX e a compatibilidade com cofres antigos.
- Adicione ou atualize testes automatizados sempre que uma mudança afetar o comportamento.

Antes de abrir um Pull Request:

```bash
dart format lib test
flutter analyze
flutter test
```

Teste a interface nas plataformas disponíveis. Para mudanças que afetam o Android Keystore ou a biometria, teste também em um aparelho Android compatível: um teste Dart ou emulador, isoladamente, não valida a proteção física do dispositivo.

## 4. Segurança e privacidade

Por se tratar de um gerenciador de senhas, alterações de segurança merecem atenção especial.

- Não grave a senha mestra, chaves, credenciais equivalentes ou conteúdo descriptografado de um cofre em arquivos comuns, preferências, logs ou relatórios.
- Não implemente criptografia própria desnecessariamente, não reduza os parâmetros de segurança sem justificativa e não substitua a autenticação por uma simples verificação visual.
- Preserve a autenticação e integridade do formato KDBX e a proteção dos dados durante a gravação.
- Não sobrescreva cofres existentes sem validação; considere falhas de gravação, conflitos e alterações simultâneas.
- Utilize apenas **cofres e credenciais fictícios** em testes, capturas de tela, demonstrações e relatórios.
- Não inclua arquivos KDBX reais, backups pessoais, segredos, chaves de assinatura, tokens, certificados ou binários de compilação no repositório.
- Mantenha a biometria opcional e vinculada ao armazenamento seguro do sistema, sem eliminar a possibilidade de acesso pela senha mestra.
- Avalie com cuidado novas dependências, permissões, conexões de rede e bibliotecas criptográficas.

### Reportando uma vulnerabilidade

Não abra uma Issue pública com passos de exploração ou informações que possam expor credenciais de usuários.

Utilize o recurso de [relato privado de vulnerabilidades do GitHub](https://github.com/JulianoHOmega/OmegaPassword/security/advisories/new), se estiver habilitado no repositório. Caso contrário, solicite ao mantenedor uma forma privada de comunicação, sem publicar detalhes sensíveis.

Informe, de forma responsável, a versão, plataforma, impacto, condições e passos de reprodução com dados fictícios. Aguarde a avaliação antes de divulgar detalhes de uma falha explorável.

## 5. Enviando uma contribuição

1. Crie uma branch descritiva, como `fix/corrigir-importacao`, `feat/melhorar-pesquisa` ou `docs/atualizar-readme`.
2. Faça alterações pequenas e relacionadas ao mesmo objetivo.
3. Execute a análise e os testes aplicáveis.
4. Escreva commits claros, por exemplo:

   - `Corrige abertura de cofre com senha incorreta`
   - `Melhora pesquisa por grupos e subgrupos`
   - `Adiciona testes de histórico de senhas`

5. Envie a branch ao seu fork.
6. Abra um Pull Request para o repositório original e descreva o que foi alterado, por que e como foi testado.

### Checklist do Pull Request

- [ ] A alteração mantém o funcionamento offline.
- [ ] Cofres e backups existentes continuam preservados.
- [ ] A análise estática e os testes aplicáveis foram executados.
- [ ] As plataformas testadas estão identificadas.
- [ ] Dados reais, credenciais e arquivos sensíveis não foram divulgados.
- [ ] Documentação atualizada, quando necessário.
- [ ] Alterações visuais incluem capturas de tela com dados fictícios, quando aplicável.

Os testes e as compilações do GitHub Actions abrangem Windows, Linux e Android. Mudanças no workflow devem considerar as três plataformas. A publicação de releases oficiais é responsabilidade do mantenedor.

## 6. Reportando problemas e sugerindo melhorias

Abra uma [Issue](https://github.com/JulianoHOmega/OmegaPassword/issues/new) para bugs comuns ou sugestões. Informe:

- Versão do OmegaPassword.
- Sistema operacional e versão (Windows, distribuição Linux ou Android).
- Passos para reproduzir.
- Comportamento esperado e observado.
- Mensagens de erro ou capturas de tela, quando úteis, com informações pessoais e caminhos sensíveis removidos.

**Nunca envie um cofre verdadeiro ou sua senha mestra.** Se for necessário reproduzir um problema com KDBX, crie um cofre de teste contendo somente informações fictícias.

## 7. Licença

Ao enviar uma contribuição, você concorda que ela será disponibilizada sob a [Licença MIT](LICENSE) do projeto. Não inclua código, imagens ou outros materiais para os quais você não tenha os direitos necessários.

---

**Obrigado por contribuir com o OmegaPassword e a [OmegaSoftwareBr](https://omegasoftwarebr.github.io/)!**
