# Escopo da publicação

## Preservado

Fontes Flutter, API Laravel e painel Next.js, com estrutura de diretórios, nomes, identidade visual, recursos usados pelo aplicativo, arquivos de dependências, testes e contratos de integração. A versão do Flutter e a assinatura por configuração externa continuam seguindo o projeto original.

## Ajustes para divulgação

- E-mails e nomes pessoais de contas semeadas foram substituídos por parâmetros de ambiente e exemplos locais. As senhas continuam externas ao código.
- Exemplos de ambiente foram preparados sem credenciais reais, com serviços locais e ambiente de teste isolado.
- Removido o endereço de uma máquina da rede privada da configuração de desenvolvimento do Next.js e de um comentário histórico de migration.
- O contato e o servidor padrão do OpenAPI usam valores locais de exemplo.
- A chave RSA fixa utilizada como fixture foi substituída por geração efêmera em memória nos testes, com configuração OpenSSL mínima incluída.
- READMEs foram preparados para esta distribuição, sem copiar instruções internas de operação.

## Fora da publicação

Arquivos `.env` reais, sessões de desenvolvimento, assinatura Android/iOS, bancos e dumps, uploads, logs, caches, builds, documentos de continuidade e planejamento, infraestrutura e automações de deploy. O arquivo de vídeo de fundo `bg_tvsim.mp4`, sem referência no código atual nem declaração no pubspec, foi omitido; a animação de abertura e os recursos de perfil utilizados foram mantidos.

A frente experimental de Smart TV e os pacotes operacionais não fazem parte deste conjunto, cujo escopo acompanha os três aplicativos do repositório de referência. Nenhuma capacidade nova foi simulada para esta publicação.
