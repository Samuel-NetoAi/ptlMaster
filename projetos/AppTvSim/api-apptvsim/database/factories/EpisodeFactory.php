<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;

class EpisodeFactory extends Factory
{
    public function definition(): array
    {
        return [
            'number' => 1,
            'title' => $this->faker->sentence(rand(2, 4), false),
            'synopsis' => $this->faker->paragraph(1),
            'thumbnail_url' => null,
            'duration_minutes' => $this->faker->numberBetween(20, 65),
            'video_ref' => null,
            'display_order' => 0,
        ];
    }
}
