<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CommunitySearchTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_busca_por_termo_encontra_comunidade(): void
    {
        Community::factory()->create(['name' => 'Fãs de Jerusa Defende']);
        Community::factory()->create(['name' => 'Outra Comunidade']);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=jerusa');

        $response->assertOk();
        $names = collect($response->json('data'))->pluck('name');
        $this->assertTrue($names->contains('Fãs de Jerusa Defende'));
        $this->assertFalse($names->contains('Outra Comunidade'));
    }

    public function test_busca_termo_parcial(): void
    {
        Community::factory()->create(['name' => 'Fãs de Jerusa Defende']);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=jer');

        $names = collect($response->json('data'))->pluck('name');
        $this->assertTrue($names->contains('Fãs de Jerusa Defende'));
    }

    public function test_sem_termo_lista_todas_visiveis(): void
    {
        Community::factory()->create(['name' => 'Pública A']);
        Community::factory()->create(['name' => 'Pública B']);

        $response = $this->actingAs($this->user)->getJson('/api/communities');

        $names = collect($response->json('data'))->pluck('name');
        $this->assertTrue($names->contains('Pública A'));
        $this->assertTrue($names->contains('Pública B'));
    }

    public function test_comunidade_privada_nao_aparece_para_nao_membro(): void
    {
        Community::factory()->private()->create(['name' => 'Grupo VIP']);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=vip');

        $this->assertEmpty($response->json('data'));
    }

    public function test_comunidade_privada_aparece_para_membro_ativo(): void
    {
        $community = Community::factory()->private()->create(['name' => 'Grupo VIP']);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'active',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=vip');

        $names = collect($response->json('data'))->pluck('name');
        $this->assertTrue($names->contains('Grupo VIP'));
    }

    public function test_comunidade_privada_com_status_pendente_nao_aparece(): void
    {
        $community = Community::factory()->private()->create(['name' => 'Grupo Convidado']);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'invited',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=convidado');

        $this->assertEmpty($response->json('data'));
    }

    public function test_comunidade_publica_aparece_mesmo_sem_ser_membro(): void
    {
        Community::factory()->create(['name' => 'Aberta a Todos']);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=aberta');

        $names = collect($response->json('data'))->pluck('name');
        $this->assertTrue($names->contains('Aberta a Todos'));
    }

    public function test_paginacao_respeita_per_page(): void
    {
        Community::factory()->count(5)->create();

        $response = $this->actingAs($this->user)->getJson('/api/communities?per_page=2');

        $response->assertOk();
        $this->assertCount(2, $response->json('data'));
        $this->assertTrue($response->json('meta.has_more'));
        $this->assertNotNull($response->json('meta.next_cursor'));
    }

    public function test_paginacao_segunda_pagina_nao_repete(): void
    {
        Community::factory()->count(5)->create();

        $first = $this->actingAs($this->user)->getJson('/api/communities?per_page=2');
        $cursor = $first->json('meta.next_cursor');

        $second = $this->actingAs($this->user)->getJson("/api/communities?per_page=2&cursor={$cursor}");

        $firstIds = collect($first->json('data'))->pluck('id');
        $secondIds = collect($second->json('data'))->pluck('id');

        $this->assertEmpty($firstIds->intersect($secondIds));
    }

    public function test_busca_sem_resultado_retorna_lista_vazia(): void
    {
        Community::factory()->create(['name' => 'Comunidade Normal']);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=termoqueninguemtem');

        $response->assertOk();
        $this->assertEmpty($response->json('data'));
    }

    public function test_termo_so_caracteres_especiais_nao_quebra(): void
    {
        Community::factory()->create();

        $response = $this->actingAs($this->user)->getJson('/api/communities?'.http_build_query(['q' => '+-']));

        $response->assertOk();
    }

    public function test_member_count_e_is_admin_corretos_na_lista(): void
    {
        $community = Community::factory()->create(['name' => 'Comunidade Contada']);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => User::factory()->create()->id,
            'role' => 'member',
            'status' => 'active',
        ]);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => User::factory()->create()->id,
            'role' => 'member',
            'status' => 'invited',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/communities?q=contada');

        $item = collect($response->json('data'))->firstWhere('name', 'Comunidade Contada');
        $this->assertSame(2, $item['member_count']);
        $this->assertTrue($item['is_admin']);

        $otherUser = User::factory()->create();
        $responseOther = $this->actingAs($otherUser)->getJson('/api/communities?q=contada');
        $itemOther = collect($responseOther->json('data'))->firstWhere('name', 'Comunidade Contada');
        $this->assertFalse($itemOther['is_admin']);
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->getJson('/api/communities')->assertStatus(401);
    }
}
