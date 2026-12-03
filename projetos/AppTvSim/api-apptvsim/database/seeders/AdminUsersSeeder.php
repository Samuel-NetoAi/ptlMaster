<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use RuntimeException;

/**
 * Cria/atualiza os administradores iniciais do painel.
 *
 * Execução: php artisan db:seed --class=AdminUsersSeeder
 *
 * Senhas vêm de variáveis de ambiente (ADMIN_SEED_*_PASSWORD, ver
 * .env.example) — nunca hardcoded aqui. Setar só no .env local/do ambiente
 * de deploy, que é gitignored; nunca commitar o valor.
 */
class AdminUsersSeeder extends Seeder
{
    public function run(): void
    {
        // ── Super-admins com senha definida ───────────────────────────────────

        $this->upsertAdmin(
            name: env('ADMIN_SEED_GUSTAVO_NAME', 'Administrador local 1'),
            email: env('ADMIN_SEED_GUSTAVO_EMAIL', 'admin1@example.test'),
            password: $this->requireEnvPassword('ADMIN_SEED_GUSTAVO_PASSWORD'),
            role: 'super_admin',
        );

        $this->upsertAdmin(
            name: env('ADMIN_SEED_SAMUEL_NAME', 'Administrador local 2'),
            email: env('ADMIN_SEED_SAMUEL_EMAIL', 'admin2@example.test'),
            password: $this->requireEnvPassword('ADMIN_SEED_SAMUEL_PASSWORD'),
            role: 'super_admin',
        );

        // ── Felipe: super_admin com senha definida ────────────────────────────

        $this->upsertAdmin(
            name: env('ADMIN_SEED_FELIPE_NAME', 'Administrador local 3'),
            email: env('ADMIN_SEED_FELIPE_EMAIL', 'admin3@example.test'),
            password: $this->requireEnvPassword('ADMIN_SEED_FELIPE_PASSWORD'),
            role: 'super_admin',
        );

        $this->command->info('AdminUsersSeeder concluído.');
    }

    private function requireEnvPassword(string $key): string
    {
        $value = env($key);

        if (! is_string($value) || $value === '') {
            throw new RuntimeException("AdminUsersSeeder: defina {$key} no .env antes de rodar este seeder (nunca commitar o valor).");
        }

        return $value;
    }

    private function upsertAdmin(string $name, string $email, string $password, string $role): void
    {
        $user = User::firstOrNew(['email' => $email]);
        $user->name = $name;
        $user->password = Hash::make($password);
        $user->is_admin = true;
        $user->admin_role = $role;
        $user->is_banned = false;
        $user->save();

        $this->command->info("Admin {$role} criado/atualizado: {$email}");
    }
}
