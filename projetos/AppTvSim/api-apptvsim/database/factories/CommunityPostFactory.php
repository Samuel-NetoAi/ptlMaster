<?php

namespace Database\Factories;

use App\Models\Community;
use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;

class CommunityPostFactory extends Factory
{
    public function definition(): array
    {
        return [
            'community_id' => Community::factory(),
            'user_id' => User::factory(),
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

    public function withVideo(): static
    {
        return $this->state([
            'media_url' => $this->faker->url(),
            'media_type' => 'video',
        ]);
    }
}
