<?php

namespace Database\Seeders;

use App\Models\Canal;
use App\Models\LinhaPost;
use App\Support\CanalContext;
use Illuminate\Database\Seeder;

/**
 * Popula linha_posts com o mesmo conteúdo que o Samuel já validou
 * visualmente no mock (_buildSeedPosts() em linha_repository.dart) — não
 * roda automaticamente via DatabaseSeeder, mesmo padrão de AdminUsersSeeder.
 * Rodar manualmente: php artisan db:seed --class=LinhaPostSeeder
 *
 * Sem CDN próprio pra essas "páginas oficiais" fake, os assets do próprio
 * app (assets/images/Capas-XX.png) são reaproveitados via prefixo `asset:`
 * — mesma convenção já usada por UserSettingsController::avatar_url, que
 * o app já sabe resolver com Image.asset em vez de tentar buscar por rede
 * (ver UserAvatarBadge).
 */
class LinhaPostSeeder extends Seeder
{
    public function run(): void
    {
        // linha_posts é escopada por canal_id desde a Fase 2 (07/08) — sem
        // CanalContext ativo o hook de BelongsToCanal não teria de onde
        // preencher canal_id (coluna NOT NULL). Mesmo padrão de
        // TestCase::seedDefaultCanalForTests()/CommunitySeeder.
        $canal = Canal::query()->where('slug', config('tenancy.default_canal_slug'))->first();
        if ($canal === null) {
            $this->command?->warn('LinhaPostSeeder: canal default não encontrado, abortando.');

            return;
        }
        app(CanalContext::class)->set($canal);

        $posts = [
            ['author_name' => 'Jerusa Drummond', 'avatar' => 'Capas-04', 'media' => 'Capas-04', 'body' => 'Gravações do novo episódio fecharam agora — em breve no ar!', 'hours_ago' => 1],
            ['author_name' => 'Voz Delas', 'avatar' => 'Capas-03', 'media' => 'Capas-03', 'body' => 'Bastidores do papo de hoje à tarde. Vem com a gente!', 'hours_ago' => 3],
            ['author_name' => 'C-Level Talks', 'avatar' => 'Capas-06', 'media' => 'Capas-06', 'body' => 'Convidado da semana confirmado. Quem vocês acham que é?', 'hours_ago' => 6],
            ['author_name' => 'Ivy', 'avatar' => 'Capas-02', 'media' => 'Capas-02', 'body' => 'Contem pra mim: qual foi o momento mais marcante do episódio de hoje?', 'hours_ago' => 9],
            ['author_name' => 'Te Conto Uai', 'avatar' => 'Capas-05', 'media' => 'Capas-05', 'body' => 'Risada garantida no episódio de estreia da nova temporada.', 'hours_ago' => 14],
            ['author_name' => 'Brasil Que Dá Certo', 'avatar' => 'Capas-01', 'media' => 'Capas-01', 'body' => 'Uma história real que vai te inspirar essa semana.', 'hours_ago' => 20],
            ['author_name' => 'Jerusa Drummond', 'avatar' => 'Capas-04', 'media' => null, 'body' => 'Chegando em casa depois de um dia inteiro de gravação. Amanhã tem mais!', 'hours_ago' => 28],
            ['author_name' => 'Voz Delas', 'avatar' => 'Capas-03', 'media' => 'Capas-03', 'body' => 'Enquete: qual tema vocês querem ver no próximo episódio?', 'hours_ago' => 36],
            ['author_name' => 'C-Level Talks', 'avatar' => 'Capas-06', 'media' => null, 'body' => 'Obrigado pelos mais de 100 mil espectadores no episódio de estreia!', 'hours_ago' => 48],
            ['author_name' => 'Ivy', 'avatar' => 'Capas-02', 'media' => 'Capas-02', 'body' => 'Prévia exclusiva do que vem por aí essa semana.', 'hours_ago' => 60],
            ['author_name' => 'Te Conto Uai', 'avatar' => 'Capas-05', 'media' => null, 'body' => 'Bastidores do elenco entre uma cena e outra.', 'hours_ago' => 72],
            ['author_name' => 'Brasil Que Dá Certo', 'avatar' => 'Capas-01', 'media' => 'Capas-01', 'body' => 'A próxima história começa a ser gravada semana que vem.', 'hours_ago' => 96],
        ];

        foreach ($posts as $post) {
            $timestamp = now()->subHours($post['hours_ago']);

            LinhaPost::create([
                'author_name' => $post['author_name'],
                'author_avatar_url' => "asset:assets/images/{$post['avatar']}.png",
                'body' => $post['body'],
                'media_url' => $post['media'] !== null ? "asset:assets/images/{$post['media']}.png" : null,
                'media_type' => $post['media'] !== null ? 'image' : null,
            ])->forceFill([
                'created_at' => $timestamp,
                'updated_at' => $timestamp,
            ])->save();
        }
    }
}
