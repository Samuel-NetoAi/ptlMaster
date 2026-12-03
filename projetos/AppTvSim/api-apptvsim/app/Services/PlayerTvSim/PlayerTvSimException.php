<?php

namespace App\Services\PlayerTvSim;

use RuntimeException;

/**
 * Lançada quando uma operação contra a API do TV Sim Player falha de forma
 * definitiva (após eventuais retries de falha transitória).
 */
class PlayerTvSimException extends RuntimeException {}
