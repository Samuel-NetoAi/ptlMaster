<?php

namespace Database\Factories;

use Illuminate\Database\Eloquent\Factories\Factory;

class ContentFactory extends Factory
{
    private static array $genres = [
        'Drama', 'Comédia', 'Suspense', 'Ação', 'Documentário',
        'Talk Show', 'Jurídico', 'Variedades', 'Negócios', 'Policial',
        'Romance', 'Terror', 'Ficção Científica', 'Histórico', 'Esporte',
    ];

    private static array $artworks = [
        'asset:assets/images/V2/capas-01.png',
        'asset:assets/images/V2/capas-02.png',
        'asset:assets/images/V2/capas-03.png',
        'asset:assets/images/V2/capas-04.png',
        'asset:assets/images/V2/capas-05.png',
        'asset:assets/images/V2/capas-06.png',
    ];

    public function definition(): array
    {
        $type = $this->faker->randomElement(['movie', 'series', 'doc', 'short', 'miniseries']);
        $artwork = $this->faker->randomElement(self::$artworks);

        return [
            'title' => $this->faker->sentence(rand(2, 5), false),
            'type' => $type,
            'synopsis' => $this->faker->paragraph(2),
            'thumbnail_url' => $artwork,
            'banner_url' => $artwork,
            'release_year' => $this->faker->numberBetween(2010, 2026),
            'duration_minutes' => in_array($type, ['series', 'miniseries']) ? null : $this->faker->numberBetween(20, 180),
            'rating' => $this->faker->randomElement(['L', '10', '12', '14', '16', '18']),
            'is_premium' => $this->faker->boolean(30),
            'video_ref' => null,
            'genres' => $this->faker->randomElements(self::$genres, rand(1, 3)),
            'cast' => [],
            'director' => null,
            'is_published' => true,
        ];
    }

    public function movie(): static
    {
        return $this->state(['type' => 'movie', 'duration_minutes' => $this->faker->numberBetween(70, 180)]);
    }

    public function series(): static
    {
        return $this->state(['type' => 'series', 'duration_minutes' => null]);
    }

    public function premium(): static
    {
        return $this->state(['is_premium' => true]);
    }
}
