<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CommunityInviteTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private Community $community;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->create();
        $this->community = Community::factory()->create();
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $this->admin->id,
            'role' => 'admin',
            'status' => 'active',
        ]);
    }

    public function test_convite_limita_sondagem_de_email(): void
    {
        // O endpoint responde 404 pra e-mail sem conta e 201 pra e-mail com
        // conta — ou seja, e um oraculo de enumeracao, e qualquer usuario cria
        // uma comunidade de graca pra sondar. O teto proprio (mais apertado
        // que social.write) encarece a varredura. Mitiga, nao elimina: a
        // correcao real e nao diferenciar a resposta.
        for ($i = 0; $i < 10; $i++) {
            $this->actingAs($this->admin)
                ->postJson("/api/communities/{$this->community->uuid}/invite", [
                    'email' => "sonda{$i}@exemplo.com",
                ])
                ->assertStatus(404);
        }

        $this->actingAs($this->admin)
            ->postJson("/api/communities/{$this->community->uuid}/invite", [
                'email' => 'sonda-final@exemplo.com',
            ])
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_admin_convida_usuario_por_email(): void
    {
        $invitee = User::factory()->create(['email' => 'amigo@exemplo.com']);

        $response = $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'amigo@exemplo.com']
        );

        $response->assertStatus(201)
            ->assertJsonPath('data.user.id', $invitee->uuid)
            ->assertJsonPath('data.role', 'member')
            ->assertJsonPath('data.status', 'invited');

        $this->assertDatabaseHas('community_members', [
            'community_id' => $this->community->id,
            'user_id' => $invitee->id,
            'role' => 'member',
            'status' => 'invited',
            'invited_by_id' => $this->admin->id,
        ]);
    }

    public function test_membro_comum_nao_pode_convidar(): void
    {
        $member = User::factory()->create();
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $member->id,
            'role' => 'member',
            'status' => 'active',
        ]);
        $invitee = User::factory()->create(['email' => 'alvo@exemplo.com']);

        $this->actingAs($member)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'alvo@exemplo.com']
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_nao_membro_nao_pode_convidar(): void
    {
        $outsider = User::factory()->create();
        $invitee = User::factory()->create(['email' => 'alvo@exemplo.com']);

        $this->actingAs($outsider)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'alvo@exemplo.com']
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_admin_convite_pendente_nao_pode_convidar(): void
    {
        $pendingAdmin = User::factory()->create();
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $pendingAdmin->id,
            'role' => 'admin',
            'status' => 'invited',
        ]);
        $invitee = User::factory()->create(['email' => 'alvo@exemplo.com']);

        $this->actingAs($pendingAdmin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'alvo@exemplo.com']
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_email_ausente_retorna_422(): void
    {
        $this->actingAs($this->admin)->postJson("/api/communities/{$this->community->uuid}/invite", [])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_email_mal_formatado_retorna_422(): void
    {
        $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'nao-e-email']
        )->assertStatus(422)->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_email_nao_registrado_retorna_404(): void
    {
        $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'ninguem@exemplo.com']
        )->assertStatus(404)->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_convidar_usuario_banido_e_tratado_como_nao_encontrado(): void
    {
        // Banido responde igual a "e-mail não cadastrado" (404), não um 403 à
        // parte — um erro distinto revelaria pra qualquer admin que aquele
        // e-mail pertence a uma conta banida (achado da auditoria de segurança).
        $banned = User::factory()->create(['email' => 'banido@exemplo.com', 'is_banned' => true]);

        $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'banido@exemplo.com']
        )->assertStatus(404)->assertJsonPath('error.code', 'NOT_FOUND');

        $this->assertDatabaseMissing('community_members', ['user_id' => $banned->id]);
    }

    public function test_convidar_usuario_ja_membro_ativo_e_idempotente(): void
    {
        $activeMember = User::factory()->create(['email' => 'ativo@exemplo.com']);
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $activeMember->id,
            'role' => 'member',
            'status' => 'active',
            'joined_at' => now(),
        ]);

        $response = $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'ativo@exemplo.com']
        );

        $response->assertStatus(200)->assertJsonPath('data.status', 'active');
        $this->assertDatabaseCount('community_members', 2); // admin + este membro
    }

    public function test_convidar_usuario_ja_convidado_e_idempotente(): void
    {
        $invited = User::factory()->create(['email' => 'convidado@exemplo.com']);
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $invited->id,
            'role' => 'member',
            'status' => 'invited',
            'invited_by_id' => $this->admin->id,
        ]);

        $response = $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'convidado@exemplo.com']
        );

        $response->assertStatus(200)->assertJsonPath('data.status', 'invited');
        $this->assertDatabaseCount('community_members', 2);
    }

    public function test_convidar_usuario_com_solicitacao_pendente_nao_promove_status(): void
    {
        $requester = User::factory()->create(['email' => 'solicitante@exemplo.com']);
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $requester->id,
            'role' => 'member',
            'status' => 'requested',
        ]);

        $response = $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'solicitante@exemplo.com']
        );

        $response->assertStatus(200)->assertJsonPath('data.status', 'requested');
        $this->assertDatabaseHas('community_members', [
            'community_id' => $this->community->id,
            'user_id' => $requester->id,
            'status' => 'requested',
        ]);
    }

    public function test_admin_convida_a_si_mesmo_nao_altera_proprio_status(): void
    {
        $response = $this->actingAs($this->admin)->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => $this->admin->email]
        );

        $response->assertStatus(200)
            ->assertJsonPath('data.role', 'admin')
            ->assertJsonPath('data.status', 'active');
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_comunidade_inexistente_retorna_404(): void
    {
        $invitee = User::factory()->create(['email' => 'alvo@exemplo.com']);

        $this->actingAs($this->admin)->postJson(
            '/api/communities/'.Str::uuid().'/invite',
            ['email' => 'alvo@exemplo.com']
        )->assertStatus(404);
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->postJson(
            "/api/communities/{$this->community->uuid}/invite",
            ['email' => 'alvo@exemplo.com']
        )->assertStatus(401);
    }
}
