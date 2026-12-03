<?php

namespace Tests\Feature\Api;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ExceptionHandlingTest extends TestCase
{
    use RefreshDatabase;

    public function test_model_not_found_nao_vaza_namespace_interno(): void
    {
        $admin = User::factory()->admin()->create();

        $response = $this->actingAs($admin)
            ->getJson('/api/admin/contents/00000000-0000-0000-0000-000000000000');

        $response->assertStatus(404)
            ->assertJson([
                'error' => [
                    'code' => 'NOT_FOUND',
                    'message' => 'Recurso não encontrado.',
                    'details' => null,
                ],
            ]);

        $this->assertStringNotContainsString('App\\Models', $response->getContent());
        $this->assertStringNotContainsString('No query results', $response->getContent());
    }
}
