<?php

namespace App\Services\Shorts;

use App\Models\Content;
use Illuminate\Support\Str;

/**
 * Palavras que identificam o assunto de um Short (ou de uma reclamação) sem
 * análise de vídeo: hashtags, título e descrição — ou o texto que a pessoa
 * escreveu. Sem acento e em minúsculas, para "Câncer" e "cancer" baterem;
 * ignora palavras curtas e de ligação ("de", "com", "diz"...).
 */
class ShortKeywords
{
    private const MIN_LENGTH = 4;

    private const STOPWORDS = [
        'para', 'pelo', 'pela', 'pelos', 'pelas', 'como', 'mais', 'menos', 'muito',
        'muita', 'muitos', 'muitas', 'sobre', 'entre', 'quando', 'onde', 'porque',
        'isso', 'isto', 'esse', 'essa', 'esses', 'essas', 'este', 'esta', 'estes',
        'estas', 'aquele', 'aquela', 'aquilo', 'dele', 'dela', 'deles', 'delas',
        'nosso', 'nossa', 'voce', 'voces', 'eles', 'elas', 'ainda', 'tambem', 'depois',
        'antes', 'agora', 'aqui', 'sempre', 'nunca', 'nada', 'tudo', 'todo', 'toda',
        'todos', 'todas', 'outro', 'outra', 'outros', 'outras', 'mesmo', 'mesma',
        'qual', 'quais', 'quem', 'cada', 'pode', 'podem', 'seria', 'sera', 'foram',
        'eram', 'estava', 'estao', 'temos', 'tinha', 'tenho', 'fazer', 'feito', 'disse',
        'diz', 'dizem', 'gostei', 'gosto', 'curti', 'curto', 'video', 'videos', 'short',
        'shorts', 'conteudo', 'programa', 'assunto', 'quero', 'queria', 'achei', 'acho',
        'coisa', 'coisas', 'gente', 'pessoa', 'pessoas', 'demais', 'bem', 'entao',
        'tipo', 'apenas', 'so',
    ];

    /** @return list<string> */
    public function fromText(?string $text): array
    {
        if ($text === null || trim($text) === '') {
            return [];
        }
        $words = preg_split('/[^a-z0-9]+/', Str::lower(Str::ascii($text)), -1, PREG_SPLIT_NO_EMPTY) ?: [];
        $stop = array_flip(self::STOPWORDS);

        return array_values(array_unique(array_filter(
            $words,
            fn (string $word) => mb_strlen($word) >= self::MIN_LENGTH
                && ! isset($stop[$word])
                && ! ctype_digit($word),
        )));
    }

    /** @return list<string> Hashtags normalizadas. */
    public function hashtags(Content $content): array
    {
        return array_values(array_unique(array_filter(array_map(
            fn ($tag) => Str::lower(Str::ascii(ltrim(trim((string) $tag), '#'))),
            $content->hashtags ?? [],
        ))));
    }

    /** @return list<string> Palavras do título e da descrição. */
    public function textual(Content $content): array
    {
        return $this->fromText(trim(($content->title ?? '').' '.($content->synopsis ?? '')));
    }

    /** @return list<string> Tudo que descreve o Short (para comparar). */
    public function all(Content $content): array
    {
        return array_values(array_unique([...$this->hashtags($content), ...$this->textual($content)]));
    }
}
