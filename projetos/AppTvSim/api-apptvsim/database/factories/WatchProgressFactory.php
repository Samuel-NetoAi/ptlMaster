<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;

class WatchProgressFactory extends Factory
{
    public function definition(): array
    {
        return [
            'position_seconds' => $this->faker->numberBetween(30, 7200),
            'completed' => false,
            'last_watched_at' => now(),
        ];
    }
}
