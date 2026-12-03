<?php

namespace Database\Factories;

use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;

class CommunityFactory extends Factory
{
    public function definition(): array
    {
        return [
            'name' => $this->faker->words(3, true),
            'description' => $this->faker->sentence(),
            'visibility' => 'public',
            'created_by_id' => User::factory(),
        ];
    }

    public function private(): static
    {
        return $this->state(['visibility' => 'private']);
    }
}
