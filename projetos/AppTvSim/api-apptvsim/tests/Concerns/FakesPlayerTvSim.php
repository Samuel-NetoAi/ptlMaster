<?php

namespace Tests\Concerns;

use Illuminate\Support\Facades\Http;

/**
 * Fake genérico do TV Sim Player para testes que criam Content/Episode com
 * video_ref e passam por um endpoint que resolve playback/preview (feed,
 * likes, views, playback), mas não se importam com o valor exato da URL —
 * só não podem deixar a chamada real de rede acontecer
 * (tests/TestCase.php::setUp() já chama Http::preventStrayRequests()).
 *
 * Não chamar em testes que já registram seu próprio Http::fake() mais
 * específico para playback-token: Http::fake() concatena (não substitui) e o
 * primeiro fake registrado que casar com a URL "ganha" — se este genérico for
 * chamado antes, o fake específico do teste nunca seria alcançado. Nesses
 * casos (ver PlaybackTest/ShortsFeedTest), chamar isto só dentro dos métodos
 * de teste que de fato precisam do fallback, nunca no setUp() da classe.
 */
trait FakesPlayerTvSim
{
    protected function fakePlayerTvSimPlaybackDefaults(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*/playback-token' => Http::response([
                'urls' => [
                    'hls' => 'https://player.tvsimbrasil.com.br/hls/test-fallback/master.m3u8',
                    'mp4' => 'https://player.tvsimbrasil.com.br/file/test-fallback.mp4',
                ],
            ], 200),
        ]);
    }
}
