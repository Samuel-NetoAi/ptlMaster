<?php

namespace Database\Seeders;

use App\Models\Canal;
use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\CommunityPost;
use App\Models\User;
use App\Support\CanalContext;
use Illuminate\Database\Seeder;

/**
 * Popula communities/community_members/community_posts com dados de teste
 * pra validar a UI (Issue 107) — não roda automaticamente via
 * DatabaseSeeder, mesmo padrão de LinhaPostSeeder/AdminUsersSeeder.
 * Rodar manualmente: php artisan db:seed --class=CommunitySeeder
 *
 * Reaproveita os mesmos "criadores" fictícios já usados em LinhaPostSeeder
 * (Jerusa Drummond, Ivy, Brasil Que Dá Certo, Voz Delas) pra manter a
 * mesma identidade visual entre a Linha pública e as Comunidades.
 */
class CommunitySeeder extends Seeder
{
    public function run(): void
    {
        // communities/community_members/community_posts são escopadas por
        // canal_id desde a Fase 2 (07/08) — sem CanalContext ativo, o hook de
        // BelongsToCanal não teria de onde preencher canal_id e o insert
        // quebraria (coluna NOT NULL). Mesmo padrão de
        // TestCase::seedDefaultCanalForTests().
        $canal = Canal::query()->where('slug', config('tenancy.default_canal_slug'))->first();
        if ($canal === null) {
            $this->command?->warn('CommunitySeeder: canal default não encontrado, abortando.');

            return;
        }
        app(CanalContext::class)->set($canal);

        $felipe = User::where('email', 'admin3@example.test')->first();
        $samuel = User::where('email', 'admin2@example.test')->first();
        $extras = User::whereIn('email', [
            'admin@test.com',
            'noadmin@test.com',
            'visitante1@example.test',
            'visitante2@example.test',
            'dup.1782222764@example.com',
        ])->get()->values();

        if ($felipe === null || $samuel === null || $extras->count() < 4) {
            $this->command?->warn('CommunitySeeder: usuários esperados não encontrados, abortando.');

            return;
        }

        $communities = [
            [
                'name' => 'Fãs da Jerusa Drummond',
                'description' => 'Tudo sobre os episódios e bastidores da Jerusa.',
                'visibility' => 'public',
                'creator' => $felipe,
                'avatar' => 'Capas-04',
                'posts' => [
                    ['author' => $felipe, 'body' => 'Alguém mais chorou no final do episódio de ontem?', 'hours_ago' => 2],
                    ['author' => $extras[0], 'body' => 'Marcando aqui pra não esquecer de assistir hoje à noite.', 'hours_ago' => 5],
                    ['author' => $extras[1], 'body' => 'Print dos bastidores que ela postou nos stories.', 'media' => true, 'hours_ago' => 9],
                ],
            ],
            [
                'name' => 'Fã-clube da Ivy',
                'description' => 'Comunidade privada pra quem acompanha de perto.',
                'visibility' => 'private',
                'creator' => $samuel,
                'avatar' => 'Capas-02',
                'posts' => [
                    ['author' => $samuel, 'body' => 'Bem-vindos! Postem spoilers só com aviso, por favor.', 'hours_ago' => 1],
                    ['author' => $extras[2], 'body' => 'Prévia do próximo episódio saiu, alguém viu?', 'hours_ago' => 6],
                ],
            ],
            [
                'name' => 'Brasil Que Dá Certo - Comunidade Oficial',
                'description' => 'Histórias reais que inspiram, discutidas pela comunidade.',
                'visibility' => 'public',
                'creator' => $felipe,
                'avatar' => 'Capas-01',
                'posts' => [
                    ['author' => $felipe, 'body' => 'Qual história dessa temporada mais te marcou?', 'hours_ago' => 3],
                    ['author' => $extras[3], 'body' => 'Essa série mudou minha visão sobre empreendedorismo social.', 'hours_ago' => 12],
                    ['author' => $extras[0], 'body' => 'Foto do encontro com os produtores no evento de lançamento.', 'media' => true, 'hours_ago' => 20],
                ],
            ],
            [
                'name' => 'Voz Delas - Bastidores',
                'description' => 'Grupo privado com quem assiste toda semana.',
                'visibility' => 'private',
                'creator' => $samuel,
                'avatar' => 'Capas-03',
                'posts' => [
                    ['author' => $samuel, 'body' => 'Enquete: qual convidada vocês querem ver no próximo episódio?', 'hours_ago' => 4],
                ],
            ],
        ];

        foreach ($communities as $data) {
            $community = Community::create([
                'name' => $data['name'],
                'description' => $data['description'],
                'visibility' => $data['visibility'],
                'created_by_id' => $data['creator']->id,
            ]);

            CommunityMember::create([
                'community_id' => $community->id,
                'user_id' => $data['creator']->id,
                'role' => 'admin',
                'status' => 'active',
                'joined_at' => now(),
            ]);

            // Membros extras com status variado, pra exercitar os fluxos de
            // pendente/convidado além do caso feliz (ativo).
            $members = $extras->reject(fn (User $u) => $u->id === $data['creator']->id)->values();
            $memberStatuses = ['active', 'active', 'requested', 'invited'];
            foreach ($members->take(4) as $i => $member) {
                CommunityMember::create([
                    'community_id' => $community->id,
                    'user_id' => $member->id,
                    'role' => 'member',
                    'status' => $memberStatuses[$i] ?? 'active',
                    'invited_by_id' => $memberStatuses[$i] === 'invited' ? $data['creator']->id : null,
                    'joined_at' => $memberStatuses[$i] === 'active' ? now() : null,
                ]);
            }

            foreach ($data['posts'] as $post) {
                $timestamp = now()->subHours($post['hours_ago']);

                CommunityPost::create([
                    'community_id' => $community->id,
                    'user_id' => $post['author']->id,
                    'body' => $post['body'],
                    'media_url' => ($post['media'] ?? false) ? "asset:assets/images/{$data['avatar']}.png" : null,
                    'media_type' => ($post['media'] ?? false) ? 'image' : null,
                ])->forceFill([
                    'created_at' => $timestamp,
                    'updated_at' => $timestamp,
                ])->save();
            }
        }
    }
}
