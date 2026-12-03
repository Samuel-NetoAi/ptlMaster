<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;

class LinhaPostFactory extends Factory
{
    public function definition(): array
    {
        return [
            'author_name' => $this->faker->company(),
            'author_avatar_url' => null,
            'body' => $this->faker->sentence(),
            'media_url' => null,
            'media_type' => null,
        ];
    }

    public function withImage(): static
    {
        return $this->state([
            'media_url' => $this->faker->imageUrl(),
            'media_type' => 'image',
        ]);
    }
}
