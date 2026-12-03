<?php

namespace Tests\Feature\Infrastructure;

use Illuminate\Support\Facades\Cache;
use Tests\TestCase;

class CacheConnectionTest extends TestCase
{
    public function test_can_write_and_read_from_cache(): void
    {
        Cache::put('test_key', 'test_value', 10);

        $this->assertSame('test_value', Cache::get('test_key'));
    }
}
