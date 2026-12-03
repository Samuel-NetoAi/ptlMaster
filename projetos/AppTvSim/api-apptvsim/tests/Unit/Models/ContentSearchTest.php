<?php

namespace Tests\Unit\Models;

use App\Models\Content;
use Tests\TestCase;

class ContentSearchTest extends TestCase
{
    public function test_converte_termo_simples_em_prefixo_obrigatorio(): void
    {
        $this->assertSame('+jerusa*', Content::toFullTextBooleanQuery('jerusa'));
    }

    public function test_converte_multiplas_palavras_em_and_de_prefixos(): void
    {
        $this->assertSame('+drama* +norte*', Content::toFullTextBooleanQuery('drama norte'));
    }

    public function test_remove_caracteres_especiais_do_boolean_mode(): void
    {
        $this->assertSame('+batman*', Content::toFullTextBooleanQuery('+batman*'));
        $this->assertSame('+a* +b*', Content::toFullTextBooleanQuery('"a+b"'));
    }

    public function test_termo_so_com_caracteres_especiais_retorna_null(): void
    {
        $this->assertNull(Content::toFullTextBooleanQuery('***'));
        $this->assertNull(Content::toFullTextBooleanQuery('   '));
    }
}
