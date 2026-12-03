<?php

namespace Tests\Unit\Arch;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

/**
 * Teste de arquitetura fail-loud (item 5 do roadmap — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Arquitetura escalável):
 * transforma "esqueci o canal_id" de bug silencioso de produção (vazamento
 * cross-canal) em falha de CI. `config('tenancy.scoped_models')` é o
 * registro explícito — cadastrar um model novo ali e esquecer o trait ou a
 * coluna passa a quebrar a suíte imediatamente, em vez de só em produção.
 *
 * Local: tests/Unit/Arch (não tests/Arch) — phpunit.xml só descobre
 * tests/Unit e tests/Feature; nested sob Unit segue o precedente de
 * tests/Unit/Models/ já existente, sem precisar mexer no phpunit.xml.
 *
 * RefreshDatabase mesmo sem precisar de dados: garante que o schema SQLite
 * do teste está migrado antes de Schema::hasColumn() consultar — sem isso a
 * checagem dependeria da ordem de execução de outros arquivos de teste.
 */
class CanalScopingTest extends TestCase
{
    use RefreshDatabase;

    public function test_lista_de_models_escopados_nao_esta_vazia(): void
    {
        // Guarda contra um config/tenancy.php zerado por engano — os testes
        // abaixo passariam trivialmente (foreach vazio) e dariam falso
        // positivo de segurança.
        $this->assertNotEmpty(config('tenancy.scoped_models'));
    }

    public function test_todo_model_escopado_usa_o_trait_belongs_to_canal(): void
    {
        foreach (config('tenancy.scoped_models') as $modelClass) {
            $usesTrait = \in_array(BelongsToCanal::class, class_uses_recursive($modelClass), true);

            $this->assertTrue(
                $usesTrait,
                "{$modelClass} está em config('tenancy.scoped_models') mas não usa BelongsToCanal — ".
                'toda query desse model vaza entre canais até o trait ser adicionado.'
            );
        }
    }

    public function test_todo_model_escopado_tem_coluna_canal_id(): void
    {
        foreach (config('tenancy.scoped_models') as $modelClass) {
            $table = (new $modelClass)->getTable();

            $this->assertTrue(
                Schema::hasColumn($table, 'canal_id'),
                "Tabela '{$table}' ({$modelClass}) está em config('tenancy.scoped_models') mas não tem ".
                'a coluna canal_id — falta a migration.'
            );
        }
    }

    /**
     * canal_id nunca deve ser mass-assignable (auditoria #3 da spec de
     * canais): senão um payload arbitrário poderia mover um registro pra
     * outro canal. Setado só pelo creating hook do BelongsToCanal (via
     * CanalContext) ou por atribuição direta explícita no controller.
     */
    public function test_canal_id_nunca_e_mass_assignable_nos_models_escopados(): void
    {
        foreach (config('tenancy.scoped_models') as $modelClass) {
            $fillable = (new $modelClass)->getFillable();

            $this->assertNotContains(
                'canal_id',
                $fillable,
                "{$modelClass} tem canal_id em \$fillable — mass-assignment poderia mover um registro ".
                'pra outro canal.'
            );
        }
    }
}
