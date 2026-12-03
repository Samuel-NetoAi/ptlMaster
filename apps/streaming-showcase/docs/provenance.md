# Origem e adaptações do aplicativo

Esta edição é um recorte do aplicativo profissional. Os módulos listados no manifesto foram extraídos da árvore de trabalho autorizada; os adaptadores em `lib/demo` conectam esses módulos a dados locais.

## Preservado

Fila serial, cores estruturais, classificação de catálogo, política de destaques, contrato da busca, indicador animado de progresso, contratos de reprodução e controles do player foram reaproveitados. O teste dos modelos de reprodução também veio do projeto de origem, com ajuste do nome do pacote.

## Adaptado

- O modelo ContentCard usa imagens diretamente; os resolvedores ligados ao acervo comercial não foram exportados.
- Prateleiras e navegação usam o tema Flutter da edição pública, retirando a dependência do resolvedor de identidade dos canais.
- Somente as constantes de layout foram extraídas do tema original; comentários históricos internos foram retirados.
- As telas de demonstração conectam os componentes reais a um catálogo empacotado e a persistência local. Autenticação e API não fazem parte desse recorte.
- As artes foram geradas a partir de SVGs próprios. A mídia de teste foi criada por FFmpeg e não utiliza conteúdos comerciais.
- O identificador Android é exclusivo desta edição. Arquivos nativos foram gerados novamente pelo Flutter, sem configurações de assinatura do produto.

O manifesto inclui caminhos relativos e SHA-256 dos arquivos de origem e dos exportados. Ele permite comparar arquivos quando se tem acesso autorizado às duas árvores; não é uma prova independente de propriedade ou autoria exclusiva.

Esta publicação não inclui o histórico Git, configuração de serviços ou documentação interna do projeto de origem.
