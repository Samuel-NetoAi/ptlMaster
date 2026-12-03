<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MeTest extends TestCase
{
    use RefreshDatabase;

    public function test_me_retorna_usuario_autenticado(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user)->getJson('/api/auth/me')
            ->assertStatus(200)
            ->assertJsonStructure([
                'data' => ['id', 'name', 'email', 'avatar_url', 'subscription_status'],
            ])
            ->assertJsonPath('data.email', $user->email)
            ->assertJsonPath('data.avatar_url', null)
            ->assertJsonPath('data.subscription_status', 'inactive');
    }

    public function test_me_sem_token_retorna_401(): void
    {
        $this->getJson('/api/auth/me')
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_me_com_token_invalido_retorna_401(): void
    {
        $this->withToken('token-invalido-qualquer')->getJson('/api/auth/me')
            ->assertStatus(401);
    }

    public function test_me_retorna_uuid_como_id(): void
    {
        $user = User::factory()->create();

        $response = $this->actingAs($user)->getJson('/api/auth/me');

        $id = $response->json('data.id');
        $this->assertMatchesRegularExpression(
            '/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/',
            $id
        );
    }
}
