<?php

use App\Models\Category;
use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\Episode;
use App\Models\Horario;
use App\Models\LinhaComment;
use App\Models\LinhaCommentLike;
use App\Models\LinhaCommentReport;
use App\Models\LinhaPost;
use App\Models\LinhaPostLike;
use App\Models\Season;
use App\Models\ShortComment;
use App\Models\ShortFeedback;
use App\Models\ShortReport;
use App\Models\WatchlistItem;
use App\Models\WatchProgress;

return [

    /*
    |--------------------------------------------------------------------------
    | Canal default
    |--------------------------------------------------------------------------
    |
    | Slug do canal usado como ponte enquanto a autorização de escrita por
    | canal (admin_canal, item 3 do roadmap) ainda não existe — hoje é o único
    | canal que corresponde ao app real (TV Sim Brasil). Usado pelo backfill
    | de canal_id e pela criação de conteúdo via AdminContentController.
    |
    */
    'default_canal_slug' => 'tv-sim-brasil',

    /*
    |--------------------------------------------------------------------------
    | Models escopados por canal
    |--------------------------------------------------------------------------
    |
    | Registro explícito dos models que usam BelongsToCanal — ver
    | .specs/canais-multi-tenant-painel-inicial.md, §Arquitetura escalável.
    | Um teste de arquitetura (item 5 do roadmap) itera esta lista e falha o
    | CI se um model listado perder o trait, transformando "esqueci o
    | canal_id" em erro de teste em vez de vazamento silencioso em produção.
    |
    */
    'scoped_models' => [
        Content::class,
        Category::class,
        Season::class,
        Episode::class,
        WatchProgress::class,
        WatchlistItem::class,
        ContentView::class,
        ShortComment::class,
        ShortFeedback::class,
        ShortReport::class,
        Community::class,
        CommunityPost::class,
        CommunityMember::class,
        CommunityPostView::class,
        LinhaPost::class,
        LinhaComment::class,
        LinhaCommentLike::class,
        LinhaCommentReport::class,
        LinhaPostLike::class,
        Horario::class,
    ],

];
