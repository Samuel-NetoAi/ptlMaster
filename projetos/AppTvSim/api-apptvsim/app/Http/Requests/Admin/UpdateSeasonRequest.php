<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class UpdateSeasonRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'number' => ['sometimes', 'integer', 'min:1'],
            'title' => ['sometimes', 'string', 'max:255'],
            'release_year' => ['sometimes', 'integer', 'min:1900', 'max:2100'],
            'display_order' => ['sometimes', 'integer', 'min:0'],
        ];
    }
}
