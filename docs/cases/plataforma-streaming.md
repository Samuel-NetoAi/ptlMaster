# Plataforma de streaming estudo de caso

**Samuel Neto · Desenvolvimento de aplicações**

Participação no desenvolvimento e na evolução de uma plataforma de streaming, com aplicativo mobile, API e painel administrativo. O trabalho envolve transformar requisitos de catálogo e reprodução em fluxos de uso, tratar falhas de conexão e validar o comportamento das funcionalidades.

Esta apresentação descreve a experiência profissional de forma anônima. A identidade do produto, as telas comerciais, o código-fonte completo e as integrações de produção permanecem reservados. Um [recorte autorizado e executável do aplicativo](../../apps/streaming-showcase/README.md), com componentes reais e dados fictícios, está disponível neste repositório.

## Contexto do produto

Uma plataforma de streaming precisa conectar a descoberta de conteúdo à reprodução e permitir que a pessoa retome sua experiência depois. Do outro lado, a equipe responsável pelo catálogo precisa organizar e atualizar os conteúdos.

O projeto reúne um aplicativo Flutter, um backend Laravel e um painel administrativo em Next.js. Há também uma frente de desenvolvimento para Smart TV, ainda em validação.

## Participação no desenvolvimento

Minha atuação no projeto abrange a evolução de funcionalidades, a investigação de comportamentos incorretos e a preparação de entregas para validação, em colaboração com a equipe responsável pelo produto e pela infraestrutura.

As frentes de trabalho incluem:

- Navegação entre catálogo, busca, detalhes e reprodução.
- Integração do aplicativo com uma API REST.
- Favoritos, histórico e retomada de reprodução.
- Gerenciamento de sessão e persistência de preferências.
- Evolução de fluxos de administração de conteúdo.
- Testes automatizados e roteiros de verificação manual.

O desenvolvimento conta com apoio de ferramentas de IA. A descrição representa participação no projeto e não atribui autoria exclusiva da plataforma.

## Tecnologias

| Frente | Tecnologias e práticas |
| --- | --- |
| Aplicativo mobile | Flutter, Dart, Riverpod e navegação declarativa |
| Backend | PHP, Laravel, API REST e MySQL |
| Painel administrativo | Next.js, React e TypeScript |
| Interface para Smart TV | TypeScript e tecnologias web, em validação |
| Qualidade | Testes de comportamento, análise estática e validação manual |
| Organização | Git, documentação de decisões e acompanhamento de pendências |

## Desafios de engenharia

### Continuidade de uso

Uma falha temporária de rede exige um tratamento diferente de uma sessão que deixou de ser válida. Trabalhar nesse fluxo envolve preservar uma experiência coerente e apresentar ações que ajudem a pessoa a continuar.

### Persistência de progresso

A retomada de reprodução envolve estado local e comunicação com o servidor. O trabalho nessa frente inclui tratar indisponibilidade de conexão, reabertura do aplicativo e atualização do histórico.

### Consistência entre telas

Catálogo, favoritos, histórico e player precisam representar a mesma experiência. Mudanças no estado de uma funcionalidade exigem atenção às outras telas e testes de navegação.

### Uso em diferentes dispositivos

Celular e televisão têm formas de interação diferentes. A frente de Smart TV envolve navegação por controle remoto, foco e legibilidade à distância, com validação específica para o dispositivo.

## Validação e entregas

O processo combina implementação, testes automatizados, análise estática e testes reais. Os cenários de verificação incluem busca, favoritos, retomada de reprodução, reabertura do aplicativo e comportamento sem conexão.

A evolução do aplicativo e os testes locais estão documentados no trabalho da equipe. A integração das mudanças mais recentes com o servidor e a validação completa em Smart TV são etapas próprias; esta apresentação não representa todas essas frentes como concluídas.

## Aprendizados

O projeto reforçou a importância de investigar um problema antes de alterar o comportamento, considerar a persistência dos dados junto com a interface e documentar os limites de cada entrega.

Também desenvolveu a prática de separar implementação, validação em dispositivo e implantação. Essa distinção ajuda a comunicar com precisão o que já pode ser usado e o que ainda precisa ser verificado.

## Contato

[Perfil de Samuel Neto no GitHub](https://github.com/Samuel-NetoAi)
