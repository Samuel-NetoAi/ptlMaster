<?php

namespace Database\Seeders;

use App\Models\Canal;
use App\Models\Category;
use Illuminate\Database\Seeder;

class CategorySeeder extends Seeder
{
    public function run(): void
    {
        // canal_id não é mass-assignable (fora de $fillable de propósito —
        // ver BelongsToCanal), então firstOrCreate() abaixo não o define;
        // setado explicitamente por atribuição direta em seguida.
        $canalId = Canal::query()->where('slug', config('tenancy.default_canal_slug'))->value('id');

        $categories = [
            ['name' => 'Top 10 no Brasil',  'slug' => 'top-10-brasil',  'display_order' => 1],
            ['name' => 'Lançamentos',        'slug' => 'lancamentos',     'display_order' => 2],
            ['name' => 'Ação',               'slug' => 'acao',            'display_order' => 3],
            ['name' => 'Drama',              'slug' => 'drama',           'display_order' => 4],
            ['name' => 'Documentários',      'slug' => 'documentarios',   'display_order' => 5],
            ['name' => 'Séries',             'slug' => 'series',          'display_order' => 6],
            ['name' => 'Shorts',             'slug' => 'shorts',          'display_order' => 7],
        ];

        foreach ($categories as $data) {
            $category = Category::firstOrCreate(['slug' => $data['slug']], $data);

            if ($category->canal_id !== $canalId) {
                $category->canal_id = $canalId;
                $category->save();
            }
        }
    }
}
