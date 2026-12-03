<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;

class SeasonFactory extends Factory
{
    public function definition(): array
    {
        return [
            'number' => $this->faker->numberBetween(1, 5),
            'title' => 'Temporada '.$this->faker->numberBetween(1, 5),
            'release_year' => $this->faker->numberBetween(2015, 2026),
            'display_order' => 0,
        ];
    }
}
