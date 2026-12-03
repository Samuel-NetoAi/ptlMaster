<?php

namespace App\Http\Requests\Admin;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreHorarioRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            // Existência/atividade/autorização do canal resolvidas no
            // controller (não aqui) — mesmo padrão de StoreContentRequest.
            'canal' => ['required', 'string'],
            'type' => ['required', Rule::in(['conteudo', 'comercial'])],
            'day_of_week' => ['required', 'integer', 'between:0,6'],
            // Para conteúdo, o fim é derivado no servidor da duração real
            // retornada pelo provider de vídeo e não pode ser informado pelo
            // cliente. Comercial continua com fim editorial explícito; aceita
            // "24:00" para fechar exatamente na virada sem atravessar pro
            // day_of_week seguinte. start_time nunca aceita 24:00.
            'start_time' => ['required', 'date_format:H:i'],
            'end_time' => [
                'prohibited_if:type,conteudo',
                'required_if:type,comercial',
                'regex:/^(?:[01]\d|2[0-3]):[0-5]\d$|^24:00$/',
            ],
            // uuid de Content/Episode — resolvidos e validados (existência,
            // mesmo canal) no controller, igual related_content_id em shorts.
            'content' => ['nullable', 'string'],
            'episode' => ['nullable', 'string'],
            'is_active' => ['boolean'],
        ];
    }

    public function messages(): array
    {
        return [
            'end_time.prohibited_if' => 'O fim de um bloco de conteúdo é calculado automaticamente pela duração do vídeo.',
            'end_time.required_if' => 'Informe o horário de término do bloco comercial.',
        ];
    }
}
