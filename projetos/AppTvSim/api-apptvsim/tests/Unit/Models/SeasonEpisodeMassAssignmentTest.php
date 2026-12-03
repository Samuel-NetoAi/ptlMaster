<?php

namespace Tests\Unit\Models;

use App\Models\Content;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * #2 da auditoria: content_id/season_id não podem ser mass-assignable em
 * Season/Episode — senão um FormRequest futuro que aceite esses campos do
 * usuário vira IDOR (mover episódio/temporada pra outro content).
 */
class SeasonEpisodeMassAssignmentTest extends TestCase
{
    use RefreshDatabase;

    public function test_season_content_id_nao_e_mass_assignable(): void
    {
        $content = Content::factory()->series()->create();
        $other = Content::factory()->series()->create();

        $season = $content->seasons()->create(['number' => 1, 'title' => 'T', 'release_year' => 2025]);
        $season->fill(['content_id' => $other->id]);

        $this->assertSame($content->id, $season->content_id);
    }

    public function test_episode_season_id_nao_e_mass_assignable(): void
    {
        $content = Content::factory()->series()->create();
        $season = $content->seasons()->create(['number' => 1, 'title' => 'T', 'release_year' => 2025]);
        $otherSeason = $content->seasons()->create(['number' => 2, 'title' => 'T2', 'release_year' => 2025]);

        $episode = $season->episodes()->create(['number' => 1, 'title' => 'E', 'duration_minutes' => 10]);
        $episode->fill(['season_id' => $otherSeason->id]);

        $this->assertSame($season->id, $episode->season_id);
    }
}
