<?php

namespace App\Services\Shorts;

use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\ShortFeedback;
use Illuminate\Support\Collection;

/**
 * "Diminuir o fluxo" do que a pessoa disse não curtir, sem nunca tirar do
 * feed: Shorts com assunto (hashtags) ou programa rejeitados vão para o fim
 * da página, mas continuam lá — um assunto relevante no futuro ainda chega.
 *
 * - Cada "Não tenho interesse" pesa mais no que a pessoa apontou (topic ou
 *   program) e pouco no resto; "só este vídeo" pesa pouco em ambos, então
 *   só a repetição (≈3 no mesmo assunto/programa) rebaixa.
 * - O peso cai pela metade a cada 30 dias e some depois de 90.
 * - O assunto vem das hashtags (peso cheio) e das palavras do título e da
 *   descrição (meio peso — uma palavra solta diz menos que uma hashtag).
 * - Se a pessoa escreveu o que não curtiu, as palavras dela pesam cheio:
 *   é o sinal mais claro que temos.
 * - O Short rejeitado em si já sai do feed (ShortsController::feed); aqui
 *   só se reordena o restante.
 */
class ShortFeedPreferences
{
    public function __construct(private readonly ShortKeywords $keywords) {}

    private const HALF_LIFE_DAYS = 30;

    private const WINDOW_DAYS = 90;

    /** A partir daqui o Short desce para o fim da página. */
    private const DEMOTE_AT = 1.0;

    /** [peso no assunto, peso no programa] por motivo. */
    private const WEIGHTS = [
        'topic' => [1.0, 0.25],
        'program' => [0.25, 1.0],
        'video' => [0.34, 0.34],
    ];

    /**
     * @param  Collection<int, Content>  $items
     * @return Collection<int, Content>
     */
    public function rank(Collection $items, int $userId): Collection
    {
        [$topics, $programs] = $this->signals($userId);
        if ($topics === [] && $programs === []) {
            return $items;
        }

        [$demoted, $kept] = $items->partition(
            fn (Content $content) => $this->penalty($content, $topics, $programs) >= self::DEMOTE_AT,
        );

        return $kept->values()->concat($demoted->values());
    }

    /** @return array{0: array<string, float>, 1: array<int, float>} */
    private function signals(int $userId): array
    {
        $topics = [];
        $programs = [];

        $feedback = ShortFeedback::query()
            ->where('user_id', $userId)
            ->where('interest', ShortFeedback::NOT_INTERESTED)
            ->where('updated_at', '>=', now()->subDays(self::WINDOW_DAYS))
            ->with(['content' => fn ($query) => $query->withoutGlobalScope(PublishedScope::class)->withTrashed()])
            ->get();

        foreach ($feedback as $item) {
            $content = $item->content;
            if ($content === null) {
                continue;
            }
            // Dias inteiros: rejeição de hoje vale peso cheio (1.0), não 0,999….
            $ageDays = floor($item->updated_at->diffInDays(now()));
            $decay = 0.5 ** ($ageDays / self::HALF_LIFE_DAYS);
            [$topicWeight, $programWeight] = self::WEIGHTS[$item->reason ?? 'video'] ?? self::WEIGHTS['video'];

            foreach ($this->keywords->hashtags($content) as $tag) {
                $topics[$tag] = ($topics[$tag] ?? 0) + $decay * $topicWeight;
            }
            foreach ($this->keywords->textual($content) as $word) {
                $topics[$word] = ($topics[$word] ?? 0) + $decay * $topicWeight * 0.5;
            }
            foreach ($this->keywords->fromText($item->note) as $word) {
                $topics[$word] = ($topics[$word] ?? 0) + $decay;
            }
            if ($content->related_content_id !== null) {
                $id = $content->related_content_id;
                $programs[$id] = ($programs[$id] ?? 0) + $decay * $programWeight;
            }
        }

        return [$topics, $programs];
    }

    /**
     * @param  array<string, float>  $topics
     * @param  array<int, float>  $programs
     */
    private function penalty(Content $content, array $topics, array $programs): float
    {
        $topic = 0.0;
        foreach ($this->keywords->all($content) as $tag) {
            $topic = max($topic, $topics[$tag] ?? 0.0);
        }
        $program = $content->related_content_id !== null
            ? ($programs[$content->related_content_id] ?? 0.0)
            : 0.0;

        return $topic + $program;
    }
}
