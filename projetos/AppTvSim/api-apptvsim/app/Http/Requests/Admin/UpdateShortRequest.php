<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class UpdateShortRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'title' => ['sometimes', 'string', 'max:255'],
            'synopsis' => ['sometimes', 'nullable', 'string', 'max:2000'],
            'creator' => ['sometimes', 'nullable', 'string', 'max:255'],
            'creator_user' => ['sometimes', 'nullable', 'uuid'],
            'hashtags' => ['sometimes', 'nullable', 'array'],
            'hashtags.*' => ['string', 'max:100'],
            'video_ref' => ['sometimes', 'nullable', 'string', 'max:255'],
            'thumbnail_url' => ['sometimes', 'nullable', 'string', 'max:500'],
            'is_published' => ['sometimes', 'boolean'],
            'feed_order' => ['sometimes', 'nullable', 'integer', 'min:0'],
            // uuid do conteúdo relacionado, ou null pra desvincular.
            'related_content' => ['sometimes', 'nullable', 'string'],
        ];
    }
}
