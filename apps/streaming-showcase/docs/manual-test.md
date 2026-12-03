# Avaliação manual

Use `flutter run -d chrome`. A biblioteca fica no navegador/origem usados no teste.

1. Início → Detalhes → Minha lista. Volte e confira Perfil. Recarregue e confirme o favorito.
2. Explore → busque `orbita`, sem acento. Deve aparecer Órbita azul. Busque um termo inexistente para conferir o estado vazio. Teste o filtro Séries, que inclui a minissérie.
3. Abra um título e toque em Assistir demonstração. Aperte Reproduzir. O vídeo sintético deve se mover; não há áudio nesta mídia.
4. Use Avançar 10 segundos duas ou três vezes, pause e altere a velocidade para 1,5x. O indicador deve acompanhar o vídeo. Se os controles sumirem, toque na área do vídeo para exibi-los.
5. Feche pelo botão do player e reabra. A posição deve retomar dez segundos antes do ponto salvo, limitada ao início. Recarregue a página e repita. Abra e feche o player sem reproduzir: o progresso salvo não deve recuar novamente por causa dessa inspeção.
6. Abra uma série. Reproduza o episódio 1 e depois o 2. Os progressos devem ser independentes. Volte ao episódio 1; o botão Continuar deve passar a retomar o episódio escolhido mais recentemente.
7. Na área Ao vivo, confira que o texto explica a reprodução local, sem alegar transmissão ao vivo.
8. Perfil → Limpar dados: cancelar deve preservar a biblioteca; confirmar deve remover favoritos e progresso.
9. Confira em telas estreitas e largas, navegação por teclado e controles de tela cheia.

Verificações automatizadas e do agente não substituem a avaliação do usuário. Aceite do usuário e homologação Android física: pendentes.
