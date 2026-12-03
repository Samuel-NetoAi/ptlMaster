<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;
use Illuminate\Support\Str;

class CanalFactory extends Factory
{
    public function definition(): array
    {
        $name = $this->faker->unique()->words(2, true);

        return [
            'name' => ucwords($name),
            'slug' => Str::slug($name),
            'logo_url' => 'asset:assets/images/app_icon.png',
            'header_logo_url' => null,
            'color' => '#17C984',
            'tagline' => null,
            'visibility' => 'public',
            'display_order' => $this->faker->numberBetween(0, 100),
            'is_active' => true,
            'featured_in_launcher' => true,
        ];
    }

    public function inactive(): static
    {
        return $this->state(['is_active' => false]);
    }

    public function private(): static
    {
        return $this->state(['visibility' => 'private']);
    }

    public function notFeatured(): static
    {
        return $this->state(['featured_in_launcher' => false]);
    }
}
