<?php

return [
    // Ativação somente após homologação e disponibilização dos clientes novos.
    // False mantém compatibilidade, mas NÃO garante proteção contra clientes antigos.
    'require_revision' => (bool) env('PROGRESS_REQUIRE_REVISION', false),
];
