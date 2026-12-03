<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreCommunityPostRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'body' => ['nullable', 'required_without:media_url', 'string'],
            'media_url' => ['nullable', 'required_without:body', 'string', 'url:http,https', 'max:500'],
            'media_type' => ['nullable', 'required_with:media_url', Rule::in(['image', 'video'])],
        ];
    }
}
