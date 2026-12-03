<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreContentRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            // Existência/atividade/autorização resolvidas no controller (não
            // aqui) — assim o erro de canal inexistente sai como 404
            // CANAL_NOT_FOUND (mesmo código do resto do app), não um 422
            // genérico de "não existe em canais".
            'canal' => ['required', 'string'],
            'title' => ['required', 'string', 'max:255'],
            'type' => ['required', Rule::in(['movie', 'series', 'doc', 'miniseries'])],
            'synopsis' => ['nullable', 'string'],
            'release_year' => ['required', 'integer', 'min:1900', 'max:2100'],
            'duration_minutes' => ['nullable', 'integer', 'min:1'],
            'rating' => ['nullable', Rule::in(['L', '10', '12', '14', '16', '18'])],
            'is_premium' => ['boolean'],
            'is_published' => ['boolean'],
            'video_ref' => ['nullable', 'string', 'max:255'],
            'genres' => ['nullable', 'array'],
            'genres.*' => ['string', 'max:100'],
            'cast' => ['nullable', 'array'],
            'cast.*' => ['string', 'max:255'],
            'title_artwork_url' => ['nullable', 'string', 'max:2048', 'url', 'regex:/^https:\/\//i'],
            'director' => ['nullable', 'string', 'max:255'],
            'participants' => ['nullable', 'array', 'max:100'],
            'participants.*' => ['string', 'max:255'],
            'producers' => ['nullable', 'array', 'max:100'],
            'producers.*' => ['string', 'max:255'],
            'rating_descriptors' => ['nullable', 'array', 'max:100'],
            'rating_descriptors.*' => ['string', 'max:100'],
            'production_company' => ['nullable', 'string', 'max:255'],
            'rating_reason' => ['nullable', 'string', 'max:5000'],
            'category_ids' => ['nullable', 'array'],
            'category_ids.*' => ['integer', 'exists:categories,id'],
        ];
    }
}
