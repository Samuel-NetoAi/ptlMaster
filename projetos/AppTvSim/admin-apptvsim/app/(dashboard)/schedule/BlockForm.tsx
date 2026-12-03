'use client'

import { useState } from 'react'
import { Field } from '@/components/ui/Field'
import { HorarioContentPicker } from '@/components/schedule/HorarioContentPicker'
import { HorarioEpisodePicker } from '@/components/schedule/HorarioEpisodePicker'
import type {
  Horario,
  HorarioContent,
  HorarioEpisodeSelection,
  HorarioType,
} from '@/types/horario'

type ContentKind = 'content' | 'episode'

async function responseError(response: Response, fallback: string): Promise<string> {
  const json = await response.json().catch(() => null)
  return json?.error?.message ?? fallback
}

export function BlockForm({
  canalId,
  day,
  horario,
  onSaved,
  onCancel,
}: {
  canalId: string
  day: number
  horario?: Horario
  onSaved: () => void | Promise<void>
  onCancel: () => void
}) {
  const initialKind: ContentKind = horario?.episode ? 'episode' : 'content'
  const [type, setType] = useState<HorarioType>(horario?.type ?? 'conteudo')
  const [startTime, setStartTime] = useState(horario?.start_time ?? '00:00')
  const [endTime, setEndTime] = useState(
    horario?.end_time === '24:00' ? '23:59' : (horario?.end_time ?? '01:00'),
  )
  const [endsAtMidnight, setEndsAtMidnight] = useState(horario?.end_time === '24:00')
  const [contentKind, setContentKind] = useState<ContentKind>(initialKind)
  const [content, setContent] = useState<HorarioContent | null>(horario?.content ?? null)
  const [episode, setEpisode] = useState<HorarioEpisodeSelection | null>(horario?.episode ?? null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  function changeType(nextType: HorarioType) {
    setType(nextType)
    setError(null)
    if (nextType === 'comercial') {
      setContent(null)
      setEpisode(null)
    }
  }

  function changeContentKind(nextKind: ContentKind) {
    setContentKind(nextKind)
    setError(null)
    if (nextKind === 'content') setEpisode(null)
    if (nextKind === 'episode') setContent(null)
  }

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    setError(null)

    if (type === 'conteudo' && contentKind === 'content' && !content) {
      setError('Escolha um filme ou documentário para este bloco.')
      return
    }
    if (type === 'conteudo' && contentKind === 'episode' && !episode) {
      setError('Escolha um episódio para este bloco.')
      return
    }

    setLoading(true)
    try {
      const payload = {
        ...(horario ? {} : { canal: canalId }),
        type,
        day_of_week: day,
        start_time: startTime,
        ...(type === 'comercial'
          ? { end_time: endsAtMidnight ? '24:00' : endTime }
          : {}),
        content: type === 'conteudo' && contentKind === 'content' ? content?.id ?? null : null,
        episode: type === 'conteudo' && contentKind === 'episode' ? episode?.id ?? null : null,
        is_active: horario?.is_active ?? true,
      }
      const response = await fetch(
        horario ? `/api/admin/horarios/${horario.id}` : '/api/admin/horarios',
        {
          method: horario ? 'PUT' : 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
        },
      )

      if (!response.ok) {
        throw new Error(await responseError(response, `Erro ${response.status} ao salvar o bloco.`))
      }

      await onSaved()
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : 'Não foi possível salvar o bloco.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <form
      onSubmit={handleSubmit}
      className="space-y-4 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] p-4"
    >
      <div className={`grid gap-3 ${type === 'comercial' ? 'sm:grid-cols-3' : 'sm:grid-cols-2'}`}>
        <Field label="Tipo">
          <select value={type} onChange={(event) => changeType(event.target.value as HorarioType)}>
            <option value="conteudo">Conteúdo</option>
            <option value="comercial">Comercial</option>
          </select>
        </Field>
        <Field label="Início">
          <input
            type="time"
            required
            value={startTime}
            onChange={(event) => setStartTime(event.target.value)}
          />
        </Field>
        {type === 'comercial' && (
          <Field label="Fim">
            <input
              type="time"
              required={!endsAtMidnight}
              disabled={endsAtMidnight}
              value={endTime}
              onChange={(event) => setEndTime(event.target.value)}
            />
          </Field>
        )}
      </div>

      {type === 'comercial' ? (
        <label className="flex w-fit items-center gap-2 text-[12.5px] text-[#787774]">
          <input
            type="checkbox"
            checked={endsAtMidnight}
            onChange={(event) => setEndsAtMidnight(event.target.checked)}
          />
          Termina à meia-noite
        </label>
      ) : (
        <p className="text-[12px] text-[#787774]">
          O fim será calculado automaticamente pela duração total do vídeo selecionado.
        </p>
      )}

      {type === 'conteudo' && (
        <div className="space-y-3">
          <div className="flex gap-1 border-b border-[#EAEAEA]">
            <PickerTab
              label="Filme/Doc"
              active={contentKind === 'content'}
              onClick={() => changeContentKind('content')}
            />
            <PickerTab
              label="Episódio"
              active={contentKind === 'episode'}
              onClick={() => changeContentKind('episode')}
            />
          </div>
          <Field label={contentKind === 'content' ? 'Conteúdo' : 'Episódio'}>
            {contentKind === 'content' ? (
              <HorarioContentPicker canalId={canalId} value={content} onChange={setContent} />
            ) : (
              <HorarioEpisodePicker canalId={canalId} value={episode} onChange={setEpisode} />
            )}
          </Field>
        </div>
      )}

      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}

      <div className="flex gap-2">
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white transition-colors hover:bg-[#333333] disabled:opacity-50"
        >
          {loading ? 'Salvando…' : horario ? 'Salvar alterações' : 'Adicionar bloco'}
        </button>
        <button
          type="button"
          onClick={onCancel}
          disabled={loading}
          className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] transition-colors hover:bg-[#F0F0EE] disabled:opacity-50"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

function PickerTab({ label, active, onClick }: { label: string; active: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`-mb-px border-b-2 px-3 py-2 text-[12.5px] font-medium transition-colors ${
        active
          ? 'border-[#111111] text-[#111111]'
          : 'border-transparent text-[#787774] hover:text-[#111111]'
      }`}
    >
      {label}
    </button>
  )
}
