<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateContentRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'title' => ['sometimes', 'string', 'max:255'],
            'type' => ['sometimes', Rule::in(['movie', 'series', 'doc', 'miniseries'])],
            'synopsis' => ['sometimes', 'nullable', 'string'],
            'release_year' => ['sometimes', 'integer', 'min:1900', 'max:2100'],
            'duration_minutes' => ['sometimes', 'nullable', 'integer', 'min:1'],
            'rating' => ['sometimes', 'nullable', Rule::in(['L', '10', '12', '14', '16', '18'])],
            'is_premium' => ['sometimes', 'boolean'],
            'is_published' => ['sometimes', 'boolean'],
            'video_ref' => ['sometimes', 'nullable', 'string', 'max:255'],
            'genres' => ['sometimes', 'nullable', 'array'],
            'genres.*' => ['string', 'max:100'],
            'cast' => ['sometimes', 'nullable', 'array'],
            'cast.*' => ['string', 'max:255'],
            'title_artwork_url' => ['sometimes', 'nullable', 'string', 'max:2048', 'url', 'regex:/^https:\/\//i'],
            'director' => ['sometimes', 'nullable', 'string', 'max:255'],
            'participants' => ['sometimes', 'nullable', 'array', 'max:100'],
            'participants.*' => ['string', 'max:255'],
            'producers' => ['sometimes', 'nullable', 'array', 'max:100'],
            'producers.*' => ['string', 'max:255'],
            'rating_descriptors' => ['sometimes', 'nullable', 'array', 'max:100'],
            'rating_descriptors.*' => ['string', 'max:100'],
            'production_company' => ['sometimes', 'nullable', 'string', 'max:255'],
            'rating_reason' => ['sometimes', 'nullable', 'string', 'max:5000'],
            'category_ids' => ['sometimes', 'nullable', 'array'],
            'category_ids.*' => ['integer', 'exists:categories,id'],
        ];
    }
}
