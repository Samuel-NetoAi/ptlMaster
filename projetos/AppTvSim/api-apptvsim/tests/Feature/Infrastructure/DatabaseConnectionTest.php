<?php

namespace Tests\Feature\Infrastructure;

use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class DatabaseConnectionTest extends TestCase
{
    public function test_can_connect_to_database(): void
    {
        $pdo = DB::connection()->getPdo();

        $this->assertNotNull($pdo);
    }
}
