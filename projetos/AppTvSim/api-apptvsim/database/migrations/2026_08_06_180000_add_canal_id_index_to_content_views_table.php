<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
 * `content_views` não tinha nenhum índice prefixado por `canal_id`. Isso
 * ficou mais relevante depois da correção do Passo 3 (achado crítico #4) —
 * `AdminDashboardController::contentMetrics/viewsChart` e
 * `TrendingService::topByViews/trending` passaram a filtrar por
 * `whereIn('canal_id', ...)` pra escopar métricas de conteúdo ao ator
 * não-super_admin, e essa query hoje faria table scan sem um índice que
 * comece por `canal_id`.
 *
 * Aditivo apenas — os índices existentes (`idx_cv_content_date`,
 * `idx_cv_user_date`, `idx_cv_date`) continuam servindo as queries
 * genuinamente globais (`userMetrics()`/DAU/MAU, só acessível a
 * super_admin) e não são tocados. `watch_progress`/`watchlist_items` NÃO
 * entram nesta migration: seus únicos índices sem `canal_id` são as
 * constraints `unique(user_id, content_id)`, e a própria spec
 * (.specs/canais-multi-tenant-painel-inicial.md, §canal_id nas tabelas)
 * documenta que isso é intencional — `content_id` já pertence a um único
 * canal, então prefixar a unicidade não adiciona proteção nenhuma, só
 * overhead de índice.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('content_views', function (Blueprint $table) {
            $table->index(['canal_id', 'view_date'], 'idx_cv_canal_date');
        });
    }

    public function down(): void
    {
        Schema::table('content_views', function (Blueprint $table) {
            $table->dropIndex('idx_cv_canal_date');
        });
    }
};
