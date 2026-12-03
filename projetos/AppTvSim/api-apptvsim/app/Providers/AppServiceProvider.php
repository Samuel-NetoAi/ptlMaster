<?php

namespace App\Providers;

use App\Support\AccountProfileContext;
use App\Support\CanalContext;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->scoped(AccountProfileContext::class);
        $this->app->singleton(CanalContext::class);
    }

    public function boot(): void
    {
        $this->configureRateLimiting();
    }

    private function configureRateLimiting(): void
    {
        // Login de usuário — brute-force protection. A chave antiga usava só
        // o IP, fazendo usuários atrás do mesmo NAT/proxy compartilharem as 5
        // tentativas. A conta é agora a unidade principal e o teto por origem
        // é um backstop configurável e alto contra varredura de várias contas.
        //
        // O tier conta+origem sozinho não segura spray distribuído (IP novo a
        // cada tentativa zera o balde); por isso a conta também tem tetos
        // próprios independentes de IP. Apenas credenciais rejeitadas com 401
        // entram nos contadores: login correto e formulário inválido não devem
        // bloquear o usuário.
        RateLimiter::for('auth.login', function (Request $request) {
            $email = strtolower(trim((string) $request->input('email')));
            $ip = $request->ip();
            // Namespace versionado: o limiter anterior contabilizava qualquer
            // resposta (inclusive 200/422). Ao publicar a regra corrigida, não
            // podemos reaproveitar esses contadores antigos e manter usuários
            // bloqueados até o TTL expirar.
            $keyPrefix = 'login-v2:';
            $countInvalidCredential = static fn ($response): bool => $response->getStatusCode() === 401;

            $limits = [
                Limit::perMinute(config('rate_limits.login.source_per_minute'))
                    ->by($keyPrefix.'source:'.$ip)
                    ->after($countInvalidCredential),
            ];

            if ($email === '') {
                // Formulários inválidos retornam 422 e não consomem uma
                // tentativa de senha.
                return $limits;
            }

            $account = hash('sha256', $email);

            $limits[] = Limit::perMinute(config('rate_limits.login.account_source_per_minute'))
                ->by($keyPrefix.'account-source:'.$account.'|'.$ip)
                ->after($countInvalidCredential);
            $limits[] = Limit::perMinute(config('rate_limits.login.account_per_minute'))
                ->by($keyPrefix.'account-min:'.$account)
                ->after($countInvalidCredential);
            $limits[] = Limit::perHour(config('rate_limits.login.account_per_hour'))
                ->by($keyPrefix.'account-hour:'.$account)
                ->after($countInvalidCredential);

            return $limits;
        });

        // Registro — evita spam de contas
        RateLimiter::for('auth.register', function (Request $request) {
            return Limit::perHour(10)->by($request->ip());
        });

        // Forgot password — limita por email para prevenir enumeração
        RateLimiter::for('auth.forgot_password', function (Request $request) {
            $key = $request->input('email', $request->ip());

            return Limit::perHour(5)->by($key);
        });

        // Reset password — o código tem só 6 dígitos (1M combinações); o
        // PasswordResetCodeBroker já trava depois de 5 tentativas erradas,
        // isso aqui é defesa em profundidade contra automação/força bruta.
        RateLimiter::for('auth.reset_password', function (Request $request) {
            $key = $request->input('email', $request->ip());

            return Limit::perMinute(10)->by($key);
        });

        // Refresh de token — automação legítima mas com teto
        RateLimiter::for('auth.refresh', function (Request $request) {
            return Limit::perMinute(30)->by($request->ip());
        });

        // Convites — previne enumeração de tokens
        RateLimiter::for('auth.invitation', function (Request $request) {
            return Limit::perMinute(20)->by($request->ip());
        });

        // Login social (Google/Apple) — token inválido não é força bruta de
        // credencial (não há "senha" pra testar), mas mantém teto contra
        // automação/abuso, mesmo padrão de por-IP das demais rotas de auth.
        RateLimiter::for('google.browser', fn (Request $request) => Limit::perMinute(120)->by($request->ip()));
        RateLimiter::for('google.browser.start', fn (Request $request) => Limit::perMinute(10)->by($request->ip()));

        RateLimiter::for('auth.social', function (Request $request) {
            return Limit::perMinute(20)->by($request->ip());
        });

        // Login admin — brute-force mais rigoroso
        RateLimiter::for('admin.auth.login', function (Request $request) {
            return Limit::perMinute(5)->by($request->ip());
        });

        // Refresh admin
        RateLimiter::for('admin.auth.refresh', function (Request $request) {
            return Limit::perMinute(20)->by($request->ip());
        });

        // Upload de avatar — grava no disco a cada chamada; limite por usuário
        // autenticado evita esgotar armazenamento/banda via automação.
        RateLimiter::for('user.avatar', function (Request $request) {
            return Limit::perMinute(10)->by($request->user()?->id ?: $request->ip());
        });

        // Confirmação de senha em sessão já autenticada. PUT /user/password e
        // DELETE /user/account rodam o mesmo Hash::check da regra
        // `current_password` que o login roda — sem teto viram um oráculo de
        // brute-force que ignora o auth.login, porque quem já tem um access
        // token roubado nunca passa pelo login pra ser limitado lá.
        //
        // Chaveado por usuário (não por IP): o alvo é uma conta específica,
        // então trocar de IP não pode zerar o contador. As duas rotas usam
        // este mesmo limiter de propósito — a chave de cache é
        // md5(nome do limiter + limit->key), então elas dividem um balde só e
        // não dá pra somar 5 tentativas em cada endpoint.
        //
        // Os dois tiers precisam de prefixo diferente no by() justamente por
        // causa dessa chave: tiers com a mesma key colidiriam no mesmo
        // contador (ThrottleRequests::handleRequest dá um hit() por limite,
        // o que incrementaria em dobro e faria o decay do primeiro vencer).
        RateLimiter::for('user.password_confirm', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(5)->by('min:'.$key),
                Limit::perHour(20)->by('hour:'.$key),
            ];
        });

        // Página pública de exclusão de conta (/conta/excluir). POST testa uma
        // senha contra um e-mail — mesmo risco de brute-force do login —, então
        // a chave principal é o e-mail digitado (mesmo padrão do
        // auth.forgot_password: limita o alvo, não só a origem). GET (mostrar o
        // formulário) não tem e-mail no corpo; cai no IP.
        //
        // O teto por IP é só backstop, pra pegar quem varre e-mails diferentes
        // a partir da mesma origem — sozinho ele seria fácil de contornar
        // testando poucas tentativas por e-mail a partir de IPs diferentes.
        RateLimiter::for('account.delete', function (Request $request) {
            $email = strtolower(trim((string) $request->input('email')));
            $targetKey = $email !== '' ? 'email:'.$email : 'ip:'.$request->ip();

            return [
                Limit::perMinute(5)->by('min:'.$targetKey),
                Limit::perHour(15)->by('hour:'.$targetKey),
                Limit::perHour(40)->by('ip-hour:'.$request->ip()),
            ];
        });

        // Resolução de URL de playback. Cada chamada devolve uma URL assinada
        // e, em cache miss, dispara uma requisição HTTP ao Player TV Sim
        // (resolvePlaybackUrl é cache-first). Sem teto, uma conta válida
        // percorre o catálogo resolvendo a URL de cada uuid em loop — colheita
        // em massa de conteúdo — e ainda martela o provider upstream.
        //
        // Chaveado por usuário, e as duas rotas (filme e episódio) dividem um
        // balde só: a colheita parte de uma conta autenticada e alternaria
        // entre as rotas pra dobrar o teto. Tiers com prefixo distinto no by()
        // pelo mesmo motivo do user.password_confirm (colisão de chave).
        //
        // Folga proposital sobre o uso legítimo: o app só chama isto ao abrir
        // o player e ao trocar de qualidade (player_page.dart::_loadSource)
        // — tudo dirigido pelo usuário, sem retry automático e serializado
        // por _reloadingSource, então o pico real fica bem abaixo de 30/min.
        // Maratonar episódios gera ~1 chamada por episódio, longe do teto
        // por hora.
        RateLimiter::for('playback.resolve', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(30)->by('min:'.$key),
                Limit::perHour(300)->by('hour:'.$key),
            ];
        });

        // Reações (view/like de short, post e comentário). Sem teto dá pra
        // inflar contador de view/like em loop, e esses números alimentam o
        // ranking de trending e o dashboard admin — é integridade de métrica,
        // não só spam.
        //
        // O teto legítimo já vem do cliente: view de short exige 3s assistidos
        // e é deduplicada por sessão (explore_tab.dart::_registerViewIfNeeded),
        // o que limita a ~20/min mesmo rolando o feed sem parar; likes são
        // toques serializados por _likeRequestInFlight. Pico realista somando
        // os dois fica ~30/min, daí 60 com 2x de folga.
        RateLimiter::for('social.reaction', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(60)->by('min:'.$key),
                Limit::perHour(600)->by('hour:'.$key),
            ];
        });

        // Criação/edição de conteúdo social (comentário, post, comunidade,
        // entrar/editar, apagar comentário). Vetor de flood de spam. O uso
        // legítimo é alguém digitando, então 20/min já é folgado.
        RateLimiter::for('social.write', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(20)->by('min:'.$key),
                Limit::perHour(200)->by('hour:'.$key),
            ];
        });

        // Denúncia de comentário. É idempotente por (denunciante, comentário),
        // então ninguém inunda o mesmo alvo — mas dá pra denunciar muitos
        // comentários distintos e poluir a fila de moderação (assédio
        // automatizado). Denunciar é raro no uso real; teto baixo não incomoda.
        RateLimiter::for('social.report', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(10)->by('min:'.$key),
                Limit::perHour(50)->by('hour:'.$key),
            ];
        });

        // Convite de comunidade. Não manda e-mail, mas é um oráculo de
        // enumeração: responde 404 pra e-mail sem conta e 200 pra e-mail com
        // conta, e qualquer usuário cria uma comunidade de graça pra sondar.
        // Limite próprio (mais apertado que social.write) porque aqui o dano
        // não é spam, é descobrir quem tem conta na plataforma. Mitiga, não
        // elimina — a correção real é não diferenciar a resposta.
        RateLimiter::for('community.invite', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(10)->by('min:'.$key),
                Limit::perHour(60)->by('hour:'.$key),
            ];
        });

        // Painel admin — todas as rotas de /admin, leitura e escrita. Um token
        // admin comprometido consegue exfiltrar em massa (a listagem de
        // usuários pagina PII) ou destruir catálogo em loop; sem teto, nada
        // segura automação depois que o token vaza.
        //
        // Aplicado no fim do array de middleware do GRUPO, não no grupo `api`
        // do bootstrap: o grupo `api` roda antes do auth:sanctum (o guard
        // padrão é web/session e não há StartSession nessas rotas), então lá
        // $request->user() seria sempre null e a chave cairia pra IP — o que
        // colocaria admins atrás do mesmo NAT no mesmo balde. Aqui roda depois
        // da autenticação, então chaveia pelo admin de verdade.
        //
        // Teto alto de propósito: o painel é navegação humana, sem polling nem
        // refetch automático (conferido em admin-apptvsim) e a maior rajada é
        // uma tela que dispara 3 chamadas em paralelo.
        RateLimiter::for('admin.api', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(120)->by('min:'.$key),
                Limit::perHour(2000)->by('hour:'.$key),
            ];
        });

        // Escrita de dado do próprio usuário (progresso, watchlist, perfil) e
        // leitura/encerramento de sessão. O valor de abuso é baixo — mexe só
        // no próprio dado —, então aqui o teto é piso contra automação, não
        // controle fino. Generoso porque o progresso é legitimamente
        // frequente: o player salva a cada 10s (_handleVideoTick), ~6/min por
        // sessão, e um teto apertado quebraria playback sem ganho real.
        RateLimiter::for('user.data', function (Request $request) {
            $key = $request->user()?->id ?: $request->ip();

            return [
                Limit::perMinute(120)->by('min:'.$key),
                Limit::perHour(1200)->by('hour:'.$key),
            ];
        });

        // Canais — lista/detalhe públicos, sem auth. Limite por IP evita
        // scraping/DoS (ver auditoria de segurança da spec de canais, #6).
        RateLimiter::for('canais.public', function (Request $request) {
            return Limit::perMinute(60)->by($request->ip());
        });

        // Catálogo público dos canais parceiros. Só expõe metadados já
        // publicados (título, capa, sinopse); playback, progresso e ações do
        // usuário continuam nas rotas autenticadas. Inclui o canal na chave
        // para uma Home aberta não consumir o teto de outra no mesmo IP.
        RateLimiter::for('catalog.public', function (Request $request) {
            $canal = trim((string) $request->header('X-Canal', 'missing'));

            return Limit::perMinute(120)->by($request->ip().'|'.$canal);
        });

        // Resolver de deep link — público, sem auth. Limite por IP evita
        // enumeração de uuid de conteúdo (auditoria #13 da spec de canais).
        RateLimiter::for('resolve.content', function (Request $request) {
            return Limit::perMinute(60)->by($request->ip());
        });
    }
}
