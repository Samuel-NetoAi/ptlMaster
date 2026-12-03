# AppTvSim TV Sim Brasil

Código do projeto real **TV Sim Brasil**, com aplicativo Flutter, API Laravel e painel administrativo Next.js. Esta publicação preserva a identidade visual, as telas, os recursos e a estrutura do projeto, com exclusão de credenciais, dados privados e arquivos operacionais locais.

O desenvolvimento é colaborativo. A base de referência é o [repositório de Felipe](https://github.com/yBelloni/apptvsim); esta cópia apresenta o estado atual do trabalho de Samuel e da equipe, com autorização de divulgação informada por Samuel. A autoria anterior foi preservada nos fontes e não se atribui autoria exclusiva da plataforma ao titular deste portfólio.

## Estrutura

| Diretório | Conteúdo |
| --- | --- |
| [apptvsim](apptvsim) | Aplicativo Flutter com telas, navegação, player, conta, catálogo, canais e testes reais |
| [api-apptvsim](api-apptvsim) | API Laravel, modelos, controllers, serviços, rotas, migrations, testes e contrato OpenAPI |
| [admin-apptvsim](admin-apptvsim) | Painel administrativo Next.js, formulários, componentes e integração com a API |

A comparação com a referência está em [Comparação do projeto](docs/COMPARACAO.md). O [manifesto de publicação](docs/MANIFESTO.json) relaciona os arquivos da cópia pública aos fontes utilizados.

## Aplicativo Flutter

Versão do `pubspec.yaml`: **1.2.23+35**. Ambiente verificado: Flutter **3.47.0**, Dart **3.13.0**, Android SDK conforme o Gradle do projeto.

```bash
git clone https://github.com/Samuel-NetoAi/ptlMaster.git
cd ptlMaster/projetos/AppTvSim/apptvsim
flutter pub get
flutter run
```

O app mantém o contrato de integração real. Para apontar para uma API local no emulador Android:

```bash
flutter run --dart-define=TVSIM_API_BASE_URL=http://10.0.2.2:8003/api
```

A execução funcional exige uma API compatível, conta válida e serviços de mídia configurados. Esta publicação não inclui contas, catálogo de produção, vídeos comerciais, senhas ou sessões. Não há catálogo substituto nem player de demonstração adicionado ao projeto.

```bash
flutter analyze
flutter test
flutter build apk --debug
```

A assinatura de distribuição não está incluída. Compilar esta cópia não publica uma versão na loja.

## API Laravel

Requisitos: PHP e extensões compatíveis com `composer.lock`, Composer e SQLite para a configuração local fornecida. MySQL permanece suportado pelo projeto.

```bash
cd ../api-apptvsim
composer install
cp .env.example .env
php artisan key:generate
php -r "touch('database/database.sqlite');"
php artisan migrate
php artisan db:seed
php artisan serve --host=127.0.0.1 --port=8003
```

Os seeders padrão preparam canais e categorias. Integrações de mídia, login social, e-mail e contas administrativas exigem configuração própria. As contas do seeder administrativo usam dados de exemplo e senhas definidas pelo desenvolvedor no ambiente local.

Para os testes:

```bash
cp .env.testing.example .env.testing
php artisan key:generate --env=testing
php artisan test
```

O ambiente de teste usa banco SQLite em memória e serviços HTTP simulados pelos testes. As chaves RSA dos testes são geradas em memória, sem chave privada fixa publicada.

## Painel administrativo

```bash
cd ../admin-apptvsim
npm ci
cp .env.example .env.local
npm run dev
```

O template aponta para a API local na porta 8003. O acesso ao painel exige uma conta administrativa criada no backend local.

## Estado da entrega

Esta publicação contém o código atual, incluindo trabalho cuja integração com o ambiente da empresa segue seu próprio processo. A presença do código no GitHub não significa que todas as mudanças estejam implantadas ou aprovadas em produção.

As verificações desta cópia estão em [Validação](docs/VALIDACAO.md). A versão anterior chamada Stream Lab foi substituída pelo projeto real na árvore atual do portfólio.

## Direitos e materiais reservados

Os direitos do código, das marcas e dos recursos permanecem com seus respectivos titulares. A publicação para portfólio não transfere propriedade nem concede uma nova licença geral sobre o produto. Dependências e fontes de terceiros mantêm suas licenças próprias.

Não foram incluídos ambientes reais, assinatura de loja, bancos, uploads, logs, sessões, documentação operacional interna ou automações de deploy. O histórico privado do projeto não foi copiado. Consulte [Escopo da publicação](docs/ESCOPO.md).
