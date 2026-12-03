<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Models\ShortReport;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class ShortSafetyTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePlayerTvSimPlaybackDefaults();
    }

    private function short(array $attributes = []): Content
    {
        return Content::factory()->create([
            'type' => 'short',
            'video_ref' => 'video-'.uniqid(),
            ...$attributes,
        ]);
    }

    /** Feed sai do mais novo pro mais antigo: minutesAgo controla a ordem. */
    private function shortAt(int $minutesAgo, array $attributes = []): Content
    {
        $short = $this->short($attributes);
        $short->forceFill(['created_at' => now()->subMinutes($minutesAgo)])->save();

        return $short;
    }

    private function reject(User $user, Content $short, string $reason): void
    {
        $this->actingAs($user)
            ->putJson("/api/shorts/{$short->uuid}/interest", ['value' => 'not_interested', 'reason' => $reason])
            ->assertOk()->assertJsonPath('data.reason', $reason);
    }

    private function feedIds(User $user): array
    {
        return collect($this->actingAs($user)->getJson('/api/shorts/feed')->assertOk()->json('data'))
            ->pluck('id')->all();
    }

    public function test_sem_interesse_some_do_feed_so_de_quem_marcou(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        $dispensado = $this->short();
        $mantido = $this->short();

        $this->actingAs($user)
            ->putJson("/api/shorts/{$dispensado->uuid}/interest", ['value' => 'not_interested'])
            ->assertOk()->assertJsonPath('data.interest', 'not_interested');

        $this->assertNotContains($dispensado->uuid, $this->feedIds($user));
        $this->assertContains($mantido->uuid, $this->feedIds($user));
        $this->assertContains($dispensado->uuid, $this->feedIds($other));
    }

    public function test_mudar_de_ideia_atualiza_a_mesma_opiniao(): void
    {
        $user = User::factory()->create();
        $short = $this->short();

        $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/interest", ['value' => 'not_interested'])->assertOk();
        $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/interest", ['value' => 'interested'])->assertOk();

        $this->assertDatabaseCount('short_feedback', 1);
        $this->assertDatabaseHas('short_feedback', ['interest' => 'interested']);
        $this->assertContains($short->uuid, $this->feedIds($user));
    }

    public function test_denuncia_fica_pendente_e_tira_o_short_do_feed_de_quem_denunciou(): void
    {
        $user = User::factory()->create();
        $short = $this->short();

        for ($i = 0; $i < 2; $i++) {
            $this->actingAs($user)
                ->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'misleading'])
                ->assertOk()->assertJsonPath('data.reported', true);
        }

        $this->assertDatabaseCount('short_reports', 1);
        $this->assertDatabaseHas('short_reports', [
            'content_id' => $short->id,
            'reason' => 'misleading',
            'status' => 'pending',
            'canal_id' => $this->defaultCanal->id,
        ]);
        $this->assertNotContains($short->uuid, $this->feedIds($user));
    }

    public function test_valida_motivo_valor_e_tipo_de_conteudo(): void
    {
        $user = User::factory()->create();
        $short = $this->short();
        $movie = Content::factory()->create(['type' => 'movie']);

        $this->actingAs($user)->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'nao-existe'])->assertUnprocessable();
        $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/interest", ['value' => 'talvez'])->assertUnprocessable();
        $this->actingAs($user)->postJson("/api/shorts/{$movie->uuid}/report", ['reason' => 'spam'])->assertNotFound();
        $this->actingAs($user)->putJson("/api/shorts/{$movie->uuid}/interest", ['value' => 'interested'])->assertNotFound();
    }

    public function test_short_de_outro_canal_nao_pode_ser_marcado(): void
    {
        $user = User::factory()->create();
        $short = $this->short();
        $otherCanal = Canal::factory()->create();

        $this->actingAs($user)
            ->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'spam'], ['X-Canal' => $otherCanal->uuid])
            ->assertNotFound();
        $this->assertDatabaseCount('short_reports', 0);
    }

    public function test_assunto_rejeitado_desce_para_o_fim_mas_continua_no_feed(): void
    {
        $user = User::factory()->create();
        $rejeitado = $this->shortAt(50, ['hashtags' => ['#Politica']]);
        $mesmoAssunto = $this->shortAt(1, ['hashtags' => ['politica', 'brasil']]);
        $outro = $this->shortAt(2, ['hashtags' => ['culinaria']]);

        $this->reject($user, $rejeitado, 'topic');

        // Sem a rejeição, $mesmoAssunto (mais novo) viria primeiro.
        $this->assertSame([$outro->uuid, $mesmoAssunto->uuid], $this->feedIds($user));
    }

    public function test_ver_menos_do_programa_rebaixa_o_programa_e_nao_o_some(): void
    {
        $user = User::factory()->create();
        $programa = Content::factory()->series()->create();
        $rejeitado = $this->shortAt(50, ['related_content_id' => $programa->id]);
        $doPrograma = $this->shortAt(1, ['related_content_id' => $programa->id]);
        $outro = $this->shortAt(2);

        $this->reject($user, $rejeitado, 'program');

        $this->assertSame([$outro->uuid, $doPrograma->uuid], $this->feedIds($user));
    }

    public function test_so_este_video_nao_rebaixa_o_programa_de_primeira(): void
    {
        $user = User::factory()->create();
        $programa = Content::factory()->series()->create();
        $rejeitado = $this->shortAt(50, ['related_content_id' => $programa->id]);
        $doPrograma = $this->shortAt(1, ['related_content_id' => $programa->id]);
        $outro = $this->shortAt(2);

        $this->reject($user, $rejeitado, 'video');

        $this->assertSame([$doPrograma->uuid, $outro->uuid], $this->feedIds($user));
    }

    public function test_varias_rejeicoes_do_mesmo_programa_somam_e_rebaixam(): void
    {
        $user = User::factory()->create();
        $programa = Content::factory()->series()->create();
        foreach ([60, 61, 62] as $minutes) {
            $this->reject($user, $this->shortAt($minutes, ['related_content_id' => $programa->id]), 'video');
        }
        $doPrograma = $this->shortAt(1, ['related_content_id' => $programa->id]);
        $outro = $this->shortAt(2);

        $this->assertSame([$outro->uuid, $doPrograma->uuid], $this->feedIds($user));
    }

    public function test_rejeicao_antiga_perde_o_efeito(): void
    {
        $user = User::factory()->create();
        $rejeitado = $this->shortAt(50, ['hashtags' => ['politica']]);
        $mesmoAssunto = $this->shortAt(1, ['hashtags' => ['politica']]);
        $outro = $this->shortAt(2);

        $this->reject($user, $rejeitado, 'topic');
        $this->travel(91)->days();

        $this->assertSame([$mesmoAssunto->uuid, $outro->uuid], $this->feedIds($user));
    }

    public function test_motivo_invalido_e_rejeitado(): void
    {
        $user = User::factory()->create();
        $short = $this->short();

        $this->actingAs($user)
            ->putJson("/api/shorts/{$short->uuid}/interest", ['value' => 'not_interested', 'reason' => 'tudo'])
            ->assertUnprocessable();
    }

    public function test_texto_da_pessoa_rebaixa_conteudo_parecido_pelo_titulo(): void
    {
        $user = User::factory()->create();
        $rejeitado = $this->shortAt(50, ['title' => 'Debate na câmara']);
        $parecido = $this->shortAt(1, ['title' => 'O VAPE nas escolas', 'hashtags' => []]);
        $outro = $this->shortAt(2, ['title' => 'Receita de bolo', 'hashtags' => []]);

        $this->actingAs($user)->putJson("/api/shorts/{$rejeitado->uuid}/interest", [
            'value' => 'not_interested',
            'reason' => 'topic',
            'note' => 'Não quero ver nada sobre vape',
        ])->assertOk();

        $this->assertDatabaseHas('short_feedback', ['note' => 'Não quero ver nada sobre vape']);
        $this->assertSame([$outro->uuid, $parecido->uuid], $this->feedIds($user));
    }

    public function test_palavra_solta_do_titulo_sozinha_nao_rebaixa(): void
    {
        $user = User::factory()->create();
        $rejeitado = $this->shortAt(50, ['title' => 'Sargento fala de futebol', 'hashtags' => []]);
        $mesmaPalavra = $this->shortAt(1, ['title' => 'Sargento conta história', 'hashtags' => []]);
        $outro = $this->shortAt(2, ['title' => 'Receita de bolo', 'hashtags' => []]);

        $this->reject($user, $rejeitado, 'topic');

        // Título pesa meio: uma recusa não basta para rebaixar "sargento".
        $this->assertSame([$mesmaPalavra->uuid, $outro->uuid], $this->feedIds($user));
    }

    public function test_resumo_de_reclamacoes_para_a_equipe(): void
    {
        $admin = User::factory()->admin()->create();
        $short = $this->short(['title' => 'Vape na escola']);
        foreach (['Muito vape, chega', 'Não aguento mais vape', null] as $note) {
            $this->actingAs(User::factory()->create())->putJson("/api/shorts/{$short->uuid}/interest", [
                'value' => 'not_interested',
                'reason' => 'topic',
                'note' => $note,
            ])->assertOk();
        }
        $this->actingAs(User::factory()->create())
            ->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'misleading'])->assertOk();

        $response = $this->actingAs($admin)->getJson('/api/admin/shorts/feedback-summary');

        $response->assertOk()
            ->assertJsonPath('data.shorts.0.id', $short->uuid)
            ->assertJsonPath('data.shorts.0.not_interested.total', 3)
            ->assertJsonPath('data.shorts.0.not_interested.content', 3)
            ->assertJsonPath('data.shorts.0.reports.total', 1)
            ->assertJsonPath('data.complaint_keywords.0', ['word' => 'vape', 'count' => 2]);
        $this->assertCount(2, $response->json('data.shorts.0.notes'));
    }

    public function test_resumo_de_reclamacoes_e_so_para_admin(): void
    {
        $this->actingAs(User::factory()->create())
            ->getJson('/api/admin/shorts/feedback-summary')
            ->assertForbidden();
    }

    public function test_desfazer_sem_interesse_devolve_o_short_ao_feed(): void
    {
        $user = User::factory()->create();
        $short = $this->short();

        $this->reject($user, $short, 'topic');
        $this->assertNotContains($short->uuid, $this->feedIds($user));

        $this->actingAs($user)->deleteJson("/api/shorts/{$short->uuid}/interest")->assertOk();

        $this->assertDatabaseCount('short_feedback', 0);
        $this->assertContains($short->uuid, $this->feedIds($user));
    }

    public function test_desfazer_denuncia_so_enquanto_pendente(): void
    {
        $user = User::factory()->create();
        $short = $this->short();

        $this->actingAs($user)->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'spam'])->assertOk();
        $this->actingAs($user)->deleteJson("/api/shorts/{$short->uuid}/report")
            ->assertOk()->assertJsonPath('data.withdrawn', true);
        $this->assertDatabaseCount('short_reports', 0);
        $this->assertContains($short->uuid, $this->feedIds($user));

        // Já revisada pela equipe: não some mais.
        $this->actingAs($user)->postJson("/api/shorts/{$short->uuid}/report", ['reason' => 'spam'])->assertOk();
        ShortReport::query()->update(['status' => 'reviewed']);
        $this->actingAs($user)->deleteJson("/api/shorts/{$short->uuid}/report")
            ->assertOk()->assertJsonPath('data.withdrawn', false);
        $this->assertDatabaseCount('short_reports', 1);
    }

    public function test_desfazer_de_outra_pessoa_nao_mexe_na_minha_opiniao(): void
    {
        $user = User::factory()->create();
        $short = $this->short();
        $this->reject($user, $short, 'program');

        $this->actingAs(User::factory()->create())->deleteJson("/api/shorts/{$short->uuid}/interest")->assertOk();

        $this->assertDatabaseCount('short_feedback', 1);
    }
}
