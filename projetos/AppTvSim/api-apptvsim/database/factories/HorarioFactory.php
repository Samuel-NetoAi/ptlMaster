<?php

namespace Database\Factories;

use App\Models\Content;
use App\Models\Episode;
use Illuminate\Database\Eloquent\Factories\Factory;

class HorarioFactory extends Factory
{
    public function definition(): array
    {
        $startHour = $this->faker->numberBetween(0, 22);

        return [
            'type' => 'comercial',
            'day_of_week' => $this->faker->numberBetween(0, 6),
            'start_time' => sprintf('%02d:00:00', $startHour),
            'end_time' => sprintf('%02d:00:00', $startHour + 1),
            'content_id' => null,
            'episode_id' => null,
            'is_active' => true,
        ];
    }

    public function conteudo(Content $content): static
    {
        return $this->state([
            'type' => 'conteudo',
            'content_id' => $content->id,
            'episode_id' => null,
        ]);
    }

    public function episodio(Episode $episode): static
    {
        return $this->state([
            'type' => 'conteudo',
            'content_id' => null,
            'episode_id' => $episode->id,
        ]);
    }
}
