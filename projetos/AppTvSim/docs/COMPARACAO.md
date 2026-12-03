# Comparação com a referência do projeto

Referência analisada: [yBelloni/apptvsim](https://github.com/yBelloni/apptvsim), commit `11eae70f152f12744736dd7566a0088e4ebf2d09`, consultado em 3 de dezembro de 2026.

O repositório de referência contém o aplicativo Flutter, a API Laravel, o painel Next.js, recursos visuais, testes e arquivos auxiliares do produto. A versão Flutter dessa referência é `1.2.15+27`.

A publicação inicial neste portfólio, Stream Lab, reaproveitava alguns componentes, mas montava outra interface e um catálogo fictício. Isso não representava o projeto que se pretendia apresentar. Ela foi substituída na árvore atual por este conjunto de fontes do TV Sim Brasil.

## Diferença entre a referência e o código atual

Contagem de arquivos dos diretórios de implementação, antes das adaptações de privacidade:

| Diretório | Referência | Atual | Idênticos | Alterados | Novos |
| --- | ---: | ---: | ---: | ---: | ---: |
| Flutter `apptvsim/lib` | 130 | 189 | 63 | 67 | 59 |
| API `api-apptvsim/app` | 121 | 151 | 96 | 25 | 30 |
| Painel `admin-apptvsim/app` | 42 | 43 | 35 | 7 | 1 |

Não há arquivos removidos nesses três diretórios em relação à referência. A versão Flutter atual é `1.2.23+35`.

## O que foi corrigido nesta publicação

- Mantidos os nomes, a identidade visual, as telas, o fluxo inicial, o player e as integrações reais do projeto.
- Publicados os módulos completos selecionados, sem substituir a lógica do aplicativo por adaptadores de demonstração.
- Incluídos API, painel, migrations, testes e recursos necessários, além do Flutter.
- Removida a edição Stream Lab da árvore atual, com links do portfólio direcionados para o projeto real.
- Separados configuração local de exemplo, materiais privados e implantação em produção.

A cópia do Felipe foi usada para comparação e atribuição. O código publicado aqui vem da árvore atual de trabalho autorizada; o histórico Git privado e arquivos operacionais da empresa não acompanham esta publicação.
