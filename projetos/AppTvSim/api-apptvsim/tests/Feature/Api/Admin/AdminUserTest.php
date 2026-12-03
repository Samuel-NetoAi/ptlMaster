<?php

namespace Tests\Feature\Api\Admin;

use App\Mail\AdminInvitationMail;
use App\Models\AdminInvitation;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Str;
use Tests\TestCase;

class AdminUserTest extends TestCase
{
    use RefreshDatabase;

    private User $superAdmin;

    private User $editor;

    private User $viewer;

    private User $appUser;

    protected function setUp(): void
    {
        parent::setUp();
        $this->superAdmin = User::factory()->admin()->create();
        $this->editor = User::factory()->editor()->create();
        $this->viewer = User::factory()->viewer()->create();
        $this->appUser = User::factory()->create();
    }

    // ── Roles e acesso ────────────────────────────────────────────────────────

    public function test_painel_admin_tem_throttle_por_admin(): void
    {
        // Um token admin comprometido exfiltra em massa (esta listagem pagina
        // PII) ou destroi catalogo em loop. O limiter entra no fim do array de
        // middleware do grupo justamente pra rodar DEPOIS do auth:sanctum e
        // chavear pelo admin — no grupo `api` do bootstrap ele rodaria antes
        // da autenticacao, veria user() null e cairia pra IP.
        for ($i = 0; $i < 120; $i++) {
            $this->actingAs($this->superAdmin)
                ->getJson('/api/admin/users')
                ->assertStatus(200);
        }

        $this->actingAs($this->superAdmin)
            ->getJson('/api/admin/users')
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');

        // Outro admin nao e afetado — prova que a chave e o usuario e nao o IP
        // (em teste todos compartilham 127.0.0.1).
        $this->actingAs($this->viewer)
            ->getJson('/api/admin/users')
            ->assertStatus(200);
    }

    public function test_super_admin_acessa_listagem_de_usuarios(): void
    {
        $this->actingAs($this->superAdmin)
            ->getJson('/api/admin/users')
            ->assertStatus(200)
            ->assertJsonStructure(['data', 'meta']);
    }

    public function test_editor_acessa_listagem_de_usuarios(): void
    {
        $this->actingAs($this->editor)
            ->getJson('/api/admin/users')
            ->assertStatus(200);
    }

    public function test_viewer_acessa_listagem_de_usuarios(): void
    {
        $this->actingAs($this->viewer)
            ->getJson('/api/admin/users')
            ->assertStatus(200);
    }

    public function test_usuario_comum_nao_acessa_listagem(): void
    {
        $this->actingAs($this->appUser)
            ->getJson('/api/admin/users')
            ->assertStatus(403);
    }

    // ── Critério de aceite: editor só acessa CRUDs, não gestão de usuários ───

    public function test_editor_acessa_crud_de_conteudo(): void
    {
        $this->actingAs($this->editor)
            ->getJson('/api/admin/contents')
            ->assertStatus(200);
    }

    public function test_editor_nao_pode_banir_usuario(): void
    {
        $this->actingAs($this->editor)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/ban")
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_editor_nao_pode_convidar_admin(): void
    {
        $this->actingAs($this->editor)
            ->postJson('/api/admin/users/invite', [
                'email' => 'novo@teste.com',
                'role' => 'editor',
            ])
            ->assertStatus(403);
    }

    public function test_editor_nao_pode_alterar_roles(): void
    {
        $this->actingAs($this->editor)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/role", ['role' => 'editor'])
            ->assertStatus(403);
    }

    public function test_viewer_nao_pode_banir_usuario(): void
    {
        $this->actingAs($this->viewer)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/ban")
            ->assertStatus(403);
    }

    // ── Ban / Unban ───────────────────────────────────────────────────────────

    public function test_super_admin_bane_usuario(): void
    {
        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/ban", [
                'reason' => 'Violação dos termos de uso.',
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.is_banned', true);

        $this->assertDatabaseHas('users', [
            'uuid' => $this->appUser->uuid,
            'is_banned' => true,
        ]);
    }

    public function test_usuario_banido_nao_acessa_api(): void
    {
        // is_banned não é mass-assignable (proteção contra escalonamento); seta direto.
        $this->appUser->is_banned = true;
        $this->appUser->save();

        $this->actingAs($this->appUser)
            ->getJson('/api/catalog/trending')
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'BANNED');
    }

    public function test_super_admin_desbane_usuario(): void
    {
        $this->appUser->is_banned = true;
        $this->appUser->banned_at = now();
        $this->appUser->save();

        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/unban")
            ->assertStatus(200)
            ->assertJsonPath('data.is_banned', false);

        $this->assertDatabaseHas('users', ['uuid' => $this->appUser->uuid, 'is_banned' => false]);
    }

    public function test_nao_pode_banir_admin(): void
    {
        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->editor->uuid}/ban")
            ->assertStatus(422);
    }

    // ── Listagem com filtros ──────────────────────────────────────────────────

    public function test_listagem_filtra_usuarios_banidos(): void
    {
        $banned = User::factory()->create(['is_banned' => true]);

        $response = $this->actingAs($this->superAdmin)
            ->getJson('/api/admin/users?status=banned');

        $uuids = collect($response->json('data'))->pluck('id');
        $this->assertContains($banned->uuid, $uuids->all());
        $this->assertNotContains($this->appUser->uuid, $uuids->all());
    }

    public function test_listagem_busca_por_nome(): void
    {
        User::factory()->create(['name' => 'Maria Testando']);
        User::factory()->create(['name' => 'João Outro']);

        $response = $this->actingAs($this->superAdmin)
            ->getJson('/api/admin/users?search=Maria');

        $names = collect($response->json('data'))->pluck('name');
        $this->assertContains('Maria Testando', $names->all());
        $this->assertNotContains('João Outro', $names->all());
    }

    // ── Listagem de admins ────────────────────────────────────────────────────

    public function test_lista_admins_com_suas_roles(): void
    {
        $response = $this->actingAs($this->superAdmin)
            ->getJson('/api/admin/users/admins');

        $roles = collect($response->json('data'))->pluck('admin_role');
        $this->assertContains('super_admin', $roles->all());
        $this->assertContains('editor', $roles->all());
    }

    // ── Update de role ────────────────────────────────────────────────────────

    public function test_super_admin_promove_usuario_a_editor(): void
    {
        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/role", ['role' => 'editor'])
            ->assertStatus(200)
            ->assertJsonPath('data.admin_role', 'editor');

        $this->assertDatabaseHas('users', [
            'uuid' => $this->appUser->uuid,
            'admin_role' => 'editor',
            'is_admin' => true,
        ]);
    }

    public function test_super_admin_nao_pode_alterar_propria_role(): void
    {
        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->superAdmin->uuid}/role", ['role' => 'viewer'])
            ->assertStatus(422);
    }

    public function test_alterar_role_para_valor_invalido_retorna_422(): void
    {
        $this->actingAs($this->superAdmin)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/role", ['role' => 'hacker'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_remove_role_de_admin(): void
    {
        $this->actingAs($this->superAdmin)
            ->deleteJson("/api/admin/users/{$this->editor->uuid}/role")
            ->assertStatus(200)
            ->assertJsonPath('data.admin_role', null);

        $this->assertDatabaseHas('users', [
            'uuid' => $this->editor->uuid,
            'is_admin' => false,
        ]);
    }

    // ── Convites ──────────────────────────────────────────────────────────────

    public function test_super_admin_convida_editor(): void
    {
        Mail::fake();

        $response = $this->actingAs($this->superAdmin)
            ->postJson('/api/admin/users/invite', [
                'email' => 'novo.editor@teste.com',
                'role' => 'editor',
            ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.email', 'novo.editor@teste.com')
            ->assertJsonPath('data.role', 'editor')
            ->assertJsonStructure(['data' => ['token', 'expires_at']]);

        $this->assertDatabaseHas('admin_invitations', [
            'email' => 'novo.editor@teste.com',
            'role' => 'editor',
        ]);
    }

    public function test_reconvidar_mesmo_email_substitui_convite_pendente_anterior(): void
    {
        // #12 da auditoria: unique em pending_email não pode quebrar o
        // reconvite normal do mesmo e-mail (limpeza do convite antigo
        // continua rodando antes do create).
        Mail::fake();

        $this->actingAs($this->superAdmin)->postJson('/api/admin/users/invite', [
            'email' => 'reconvite@teste.com',
            'role' => 'editor',
        ])->assertStatus(201);

        $this->assertDatabaseCount('admin_invitations', 1);

        $this->actingAs($this->superAdmin)->postJson('/api/admin/users/invite', [
            'email' => 'reconvite@teste.com',
            'role' => 'viewer',
        ])->assertStatus(201)
            ->assertJsonPath('data.role', 'viewer');

        $this->assertDatabaseCount('admin_invitations', 1);
        $this->assertDatabaseHas('admin_invitations', [
            'email' => 'reconvite@teste.com',
            'role' => 'viewer',
        ]);
    }

    public function test_banco_impede_dois_convites_pendentes_para_mesmo_email(): void
    {
        // Prova o constraint em si (pending_email), não só a limpeza do
        // controller — insere direto no banco, ignorando a lógica do app.
        DB::table('admin_invitations')->insert([
            'email' => 'duplicado@teste.com',
            'role' => 'editor',
            'token' => 'token-um',
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => now()->addHours(48),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->expectException(QueryException::class);

        DB::table('admin_invitations')->insert([
            'email' => 'duplicado@teste.com',
            'role' => 'viewer',
            'token' => 'token-dois',
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => now()->addHours(48),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    public function test_reconvidar_email_ja_aceito_nao_viola_unique(): void
    {
        // A coluna virtual pending_email só é única entre convites NÃO aceitos —
        // convites já aceitos não podem bloquear um reconvite futuro.
        Mail::fake();

        $first = $this->actingAs($this->superAdmin)->postJson('/api/admin/users/invite', [
            'email' => 'ja.aceito@teste.com',
            'role' => 'editor',
        ])->assertStatus(201);

        $this->postJson('/api/auth/invitation/accept', [
            'token' => $first->json('data.token'),
            'name' => 'Editor Aceito',
            'password' => 'Senha@123!',
            'password_confirmation' => 'Senha@123!',
        ])->assertStatus(201);

        $this->actingAs($this->superAdmin)->postJson('/api/admin/users/invite', [
            'email' => 'ja.aceito@teste.com',
            'role' => 'viewer',
        ])->assertStatus(201);

        $this->assertDatabaseCount('admin_invitations', 2);
    }

    public function test_convidar_admin_com_role_invalida_retorna_422(): void
    {
        Mail::fake();

        $this->actingAs($this->superAdmin)
            ->postJson('/api/admin/users/invite', [
                'email' => 'role.invalida@teste.com',
                'role' => 'hacker',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_convite_nao_expoe_token_fora_de_local_testing(): void
    {
        Mail::fake();
        $this->app->detectEnvironment(fn () => 'production');

        $this->actingAs($this->superAdmin)
            ->postJson('/api/admin/users/invite', [
                'email' => 'sem.token.na.resposta@teste.com',
                'role' => 'editor',
            ])
            ->assertStatus(201)
            ->assertJsonMissingPath('data.token')
            ->assertJsonPath('data.email', 'sem.token.na.resposta@teste.com');

        // O token continua sendo enviado por e-mail, só não trafega na API
        Mail::assertSent(AdminInvitationMail::class);
    }

    public function test_aceitar_convite_cria_usuario_editor(): void
    {
        $plainToken = Str::random(64);
        $invitation = AdminInvitation::create([
            'email' => 'editor.novo@teste.com',
            'role' => 'editor',
            'token' => AdminInvitation::hashToken($plainToken),
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => Carbon::now()->addHours(48),
        ]);

        $response = $this->postJson('/api/auth/invitation/accept', [
            'token' => $plainToken,
            'name' => 'Editor Novo',
            'password' => 'Senha@123!',
            'password_confirmation' => 'Senha@123!',
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.user.admin_role', 'editor')
            ->assertJsonStructure(['data' => ['access_token', 'refresh_token']]);

        $this->assertDatabaseHas('users', [
            'email' => 'editor.novo@teste.com',
            'is_admin' => true,
            'admin_role' => 'editor',
        ]);

        $this->assertDatabaseMissing('admin_invitations', [
            'token' => $invitation->token,
            'accepted_at' => null,
        ]);
    }

    public function test_convite_aceito_por_usuario_banido_retorna_403(): void
    {
        $banned = User::factory()->create([
            'email' => 'banido@teste.com',
            'is_banned' => true,
        ]);

        $plainToken = Str::random(64);
        $invitation = AdminInvitation::create([
            'email' => 'banido@teste.com',
            'role' => 'editor',
            'token' => AdminInvitation::hashToken($plainToken),
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => Carbon::now()->addHours(48),
        ]);

        $this->postJson('/api/auth/invitation/accept', [
            'token' => $plainToken,
            'name' => 'Banido Tentando Virar Admin',
            'password' => 'Senha@123!',
            'password_confirmation' => 'Senha@123!',
        ])
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'BANNED');

        // Nem o usuário foi promovido, nem o convite foi consumido
        $this->assertDatabaseHas('users', [
            'uuid' => $banned->uuid,
            'is_admin' => false,
        ]);
        $this->assertDatabaseHas('admin_invitations', [
            'token' => $invitation->token,
            'accepted_at' => null,
        ]);
    }

    public function test_admin_banido_nao_acessa_rotas_admin(): void
    {
        $this->editor->is_banned = true;
        $this->editor->save();

        $this->actingAs($this->editor)
            ->getJson('/api/admin/contents')
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'BANNED');
    }

    public function test_token_expirado_retorna_410(): void
    {
        $plainToken = Str::random(64);
        $invitation = AdminInvitation::create([
            'email' => 'expirado@teste.com',
            'role' => 'editor',
            'token' => AdminInvitation::hashToken($plainToken),
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => Carbon::now()->subHour(),
        ]);

        $this->postJson('/api/auth/invitation/accept', [
            'token' => $plainToken,
            'name' => 'Teste',
            'password' => 'Senha@123!',
            'password_confirmation' => 'Senha@123!',
        ])->assertStatus(410);
    }

    public function test_verificar_token_valido(): void
    {
        $token = Str::random(64);
        $invitation = AdminInvitation::create([
            'email' => 'check@teste.com',
            'role' => 'viewer',
            'token' => AdminInvitation::hashToken($token),
            'invited_by_id' => $this->superAdmin->id,
            'expires_at' => Carbon::now()->addHours(48),
        ]);

        $this->getJson("/api/auth/invitation/check?token={$token}")
            ->assertStatus(200)
            ->assertJsonPath('data.email', 'check@teste.com')
            ->assertJsonPath('data.role', 'viewer');
    }

    public function test_token_invalido_retorna_404(): void
    {
        $this->getJson('/api/auth/invitation/check?token=token-inexistente')
            ->assertStatus(404);
    }

    // ── Critério de aceite completo ───────────────────────────────────────────

    public function test_criterio_aceite_editor_loga_e_acessa_crud_mas_nao_gestao(): void
    {
        Mail::fake();

        // Super-admin convida editor
        $inviteRes = $this->actingAs($this->superAdmin)
            ->postJson('/api/admin/users/invite', [
                'email' => 'novo.editor@criterio.com',
                'role' => 'editor',
            ])
            ->assertStatus(201);

        $token = $inviteRes->json('data.token');

        // Editor aceita convite e obtém tokens
        $acceptRes = $this->postJson('/api/auth/invitation/accept', [
            'token' => $token,
            'name' => 'Novo Editor',
            'password' => 'Senha@123!',
            'password_confirmation' => 'Senha@123!',
        ])->assertStatus(201);

        $editorUser = User::where('email', 'novo.editor@criterio.com')->firstOrFail();
        $this->assertEquals('editor', $editorUser->admin_role);

        // Editor acessa CRUD de conteúdo ✅
        $this->actingAs($editorUser)
            ->getJson('/api/admin/contents')
            ->assertStatus(200);

        $this->actingAs($editorUser)
            ->getJson('/api/admin/shorts')
            ->assertStatus(200);

        // Editor NÃO pode banir usuários ❌
        $this->actingAs($editorUser)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/ban")
            ->assertStatus(403);

        // Editor NÃO pode convidar novos admins ❌
        $this->actingAs($editorUser)
            ->postJson('/api/admin/users/invite', ['email' => 'x@y.com', 'role' => 'editor'])
            ->assertStatus(403);

        // Editor NÃO pode alterar roles ❌
        $this->actingAs($editorUser)
            ->patchJson("/api/admin/users/{$this->appUser->uuid}/role", ['role' => 'viewer'])
            ->assertStatus(403);
    }
}
