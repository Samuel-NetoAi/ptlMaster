<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;

class CreateUploadSessionRequest extends FormRequest
{
    public function rules(): array
    {
        return [
            'title' => ['required', 'string', 'max:255'],
            'target_type' => ['nullable', 'in:content,episode'],
            'target_id' => ['nullable', 'string', 'uuid'],
        ];
    }
}
