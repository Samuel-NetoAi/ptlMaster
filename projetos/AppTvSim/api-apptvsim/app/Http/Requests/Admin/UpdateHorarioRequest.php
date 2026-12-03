<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateHorarioRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'type' => ['sometimes', Rule::in(['conteudo', 'comercial'])],
            'day_of_week' => ['sometimes', 'integer', 'between:0,6'],
            // Se type=conteudo vier no payload, nem uma tentativa explícita
            // de sobrescrever o fim é aceita. Quando type for omitido, o
            // controller aplica a mesma regra sobre o estado final mesclado.
            // Para comercial, "24:00" continua sendo um fim válido.
            'start_time' => ['sometimes', 'date_format:H:i'],
            'end_time' => [
                'sometimes',
                'prohibited_if:type,conteudo',
                'regex:/^(?:[01]\d|2[0-3]):[0-5]\d$|^24:00$/',
            ],
            'content' => ['sometimes', 'nullable', 'string'],
            'episode' => ['sometimes', 'nullable', 'string'],
            'is_active' => ['sometimes', 'boolean'],
        ];
    }

    public function messages(): array
    {
        return [
            'end_time.prohibited_if' => 'O fim de um bloco de conteúdo é calculado automaticamente pela duração do vídeo.',
        ];
    }
}
