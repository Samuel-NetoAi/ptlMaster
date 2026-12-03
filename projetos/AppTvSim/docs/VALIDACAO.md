# Validação da cópia pública

Verificações realizadas em 3 de dezembro de 2026, na cópia separada preparada para publicação.

| Verificação | Resultado |
| --- | --- |
| Flutter analyze | Sem problemas |
| Suíte completa Flutter | 529 aprovados, 1 ignorado |
| APK Android debug | Build aprovado; sem assinatura de distribuição |
| Suíte completa Laravel | 852 aprovados, 1 ignorado, 3898 asserções |
| Testes de login social com chave efêmera | 13 aprovados, incluídos na suíte Laravel |
| Painel Next.js | Build de produção e verificação de tipos aprovados |
| Fontes Flutter `lib` | 189 arquivos idênticos ao projeto atual |
| Fontes Laravel `app` | 151 arquivos idênticos ao projeto atual |
| Fontes do painel `app` | 43 arquivos; somente o e-mail de exemplo do login foi substituído |

A validação identificou e corrigiu omissões iniciais da exportação: contexto de usuário do painel, templates Blade da API e configuração do ambiente de teste. As suítes finais acima foram executadas depois dessas correções. A chave RSA que antes era uma fixture fixa foi substituída por geração efêmera durante os testes; nenhuma chave privada de teste fica versionada nesta cópia.

O build Android emitiu um aviso de compatibilidade futura de plugins com o Kotlin integrado do Flutter; o build atual concluiu com sucesso.

Esses resultados validam a preparação do código e os testes locais. Não representam nova homologação em aparelho físico, disponibilidade de catálogo/mídia reais, implantação do backend ou publicação em loja. As etapas operacionais seguem o processo da empresa.
