<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class StoreShortRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            // Ver StoreContentRequest — existência/autorização resolvidas no
            // controller, não aqui.
            'canal' => ['required', 'string'],
            'title' => ['required', 'string', 'max:255'],
            'synopsis' => ['nullable', 'string', 'max:2000'],
            'creator' => ['nullable', 'string', 'max:255'],
            'creator_user' => ['nullable', 'uuid'],
            'hashtags' => ['nullable', 'array'],
            'hashtags.*' => ['string', 'max:100'],
            'video_ref' => ['nullable', 'string', 'max:255'],
            'thumbnail_url' => ['nullable', 'string', 'max:500'],
            'is_published' => ['boolean'],
            'feed_order' => ['nullable', 'integer', 'min:0'],
            // uuid do conteúdo relacionado (Content::getRouteKeyName) — igual
            // ao "canal" acima, existência/canal resolvidos no controller.
            'related_content' => ['nullable', 'string'],
        ];
    }
}
