<?php

namespace Tests;

use App\Models\Canal;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Support\Facades\Http;

abstract class TestCase extends BaseTestCase
{
    /**
     * Canal semeado em setUp() pra testes com RefreshDatabase — ver
     * seedDefaultCanalForTests(). Exposto pra quem quiser referenciar
     * explicitamente (ex.: comparar com um segundo canal num teste de
     * isolamento cross-canal).
     */
    protected ?Canal $defaultCanal = null;

    /**
     * Impede qualquer chamada HTTP real durante os testes. O provider
     * player_tvsim faz chamadas de rede; sem isso, um teste que esqueça de
     * fakear acabaria batendo no
     * servidor real do Gustavo em vez de simplesmente falhar de forma clara.
     * Preferido a um Http::fake() global com resposta genérica: esse
     * abordagem faria qualquer Http::fake([...]) mais específico definido
     * dentro de um teste nunca ser alcançado (o primeiro fake registrado
     * "ganha" — Http::fake() concatena, não substitui — e o global, por
     * rodar no setUp(), sempre seria registrado primeiro).
     */
    protected function setUp(): void
    {
        parent::setUp();

        Http::preventStrayRequests();

        $this->seedDefaultCanalForTests();
    }

    /**
     * Desde que `resolve.canal` passou a exigir X-Canal no grupo escopado do
     * app (catálogo/conteúdo/shorts/progress/watchlist — ver routes/api.php),
     * toda a suíte pré-existente quebraria por 400 CANAL_REQUIRED, e todo
     * model com BelongsToCanal ficaria sem canal_id ao ser criado direto via
     * Eloquent/factory nos testes (sem passar pelo middleware). Duas coisas
     * resolvem isso de uma vez, sem precisar tocar cada arquivo de teste:
     *
     * 1. Seta o CanalContext diretamente no container (não via HTTP) — cobre
     *    toda criação direta via Eloquent/factory dentro do teste, já que o
     *    hook de BelongsToCanal lê o mesmo singleton.
     * 2. Guarda o uuid do canal pra json() injetar como X-Canal por padrão
     *    (ver abaixo) — cobre as chamadas HTTP que passam por resolve.canal.
     *
     * Só roda pra testes que usam RefreshDatabase (checado via
     * class_uses_recursive, sem exigir que cada teste declare isso à parte)
     * — testes sem banco (ex.: ContentSearchTest, puramente unitário) não
     * tentam criar nada.
     */
    private function seedDefaultCanalForTests(): void
    {
        if (! \in_array(RefreshDatabase::class, class_uses_recursive(static::class), true)) {
            return;
        }

        // Reaproveita o canal `tv-sim-brasil` — a migration de backfill
        // (2026_07_27_130001) já o cria de forma idempotente em toda run de
        // `php artisan migrate` (inclusive as do RefreshDatabase). Precisa
        // ser O MESMO canal que a ponte temporária do AdminContentController
        // usa (config('tenancy.default_canal_slug')): se o teste ambientasse
        // um canal diferente, o admin criaria conteúdo num canal e o
        // CanalScope (filtrando pelo canal ambiente) não acharia mais esse
        // conteúdo ao tentar reler — exatamente o tipo de mismatch que essa
        // suíte existe pra prevenir em produção.
        $slug = config('tenancy.default_canal_slug');
        $this->defaultCanal = Canal::query()->where('slug', $slug)->first()
            ?? Canal::factory()->create(['slug' => $slug]);

        app(CanalContext::class)->set($this->defaultCanal);
    }

    /**
     * Injeta X-Canal por padrão em getJson/postJson/putJson/deleteJson/
     * patchJson (todos passam por json() por baixo). Um teste que precise de
     * outro canal, ou queira testar a ausência do header, sobrescreve
     * explicitamente: `getJson($uri, ['X-Canal' => $outroCanal->uuid])` ou
     * `getJson($uri, ['X-Canal' => ''])` (string vazia = ausente, mesmo
     * critério do ResolveCanal).
     */
    public function json($method, $uri, array $data = [], array $headers = [], $options = 0)
    {
        if ($this->defaultCanal !== null && ! \array_key_exists('X-Canal', $headers)) {
            $headers['X-Canal'] = $this->defaultCanal->uuid;
        }

        return parent::json($method, $uri, $data, $headers, $options);
    }
}
