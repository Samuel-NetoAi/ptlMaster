<?php

namespace App\Http\Middleware;

use App\Models\Canal;
use App\Support\CanalContext;
use Closure;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Resolve o header `X-Canal` (uuid ou slug) e popula o CanalContext pro
 * resto da request. Só no grupo de rotas do app escopadas por canal — ver
 * .specs/canais-multi-tenant-painel-inicial.md.
 *
 * v1: filtra `is_active` + `visibility=public` explicitamente mesmo sem
 * canal privado existir ainda — fail-safe (auditoria #6/#14): se um canal
 * privado algum dia existir no banco antes do mecanismo de membership ser
 * construído, ninguém consegue entrar nele por aqui.
 */
class ResolveCanal
{
    public function __construct(private readonly CanalContext $context) {}

    public function handle(Request $request, Closure $next)
    {
        $header = trim((string) $request->header('X-Canal', ''));

        if ($header === '') {
            return $this->error('CANAL_REQUIRED', 'Header X-Canal é obrigatório.', 400);
        }

        // Charset validado antes do lookup (auditoria #7) — uuid ou slug,
        // nunca chega a query com entrada fora desse formato.
        if (! preg_match('/^[A-Za-z0-9\-]+$/', $header)) {
            return $this->notFound();
        }

        $canal = Canal::query()
            ->where('is_active', true)
            ->where('visibility', 'public')
            ->where(fn ($query) => $query
                ->where('uuid', $header)
                ->orWhere('slug', $header))
            ->first();

        if ($canal === null) {
            return $this->notFound();
        }

        $this->context->set($canal);

        return $next($request);
    }

    private function notFound(): JsonResponse
    {
        return $this->error('CANAL_NOT_FOUND', 'Canal não encontrado ou inativo.', 404);
    }

    private function error(string $code, string $message, int $status): JsonResponse
    {
        return response()->json([
            'error' => ['code' => $code, 'message' => $message, 'details' => null],
        ], $status);
    }
}
