'use client'

import { useEffect, useState } from 'react'
import type { ContentListResponse } from '@/types/content'
import type { HorarioContent } from '@/types/horario'

const TYPE_LABEL: Record<string, string> = {
  movie: 'Filme',
  doc: 'Documentário',
  short: 'Short',
}

export function HorarioContentPicker({
  canalId,
  value,
  onChange,
}: {
  canalId: string
  value: HorarioContent | null
  onChange: (content: HorarioContent | null) => void
}) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<HorarioContent[]>([])
  const [searching, setSearching] = useState(false)

  useEffect(() => {
    if (!canalId || !query.trim()) {
      setResults([])
      setSearching(false)
      return
    }

    const controller = new AbortController()
    const timeout = setTimeout(async () => {
      setSearching(true)
      try {
        const qs = new URLSearchParams({
          search: query.trim(),
          canal: canalId,
          per_page: '10',
        })
        const response = await fetch(`/api/admin/contents?${qs.toString()}`, {
          cache: 'no-store',
          signal: controller.signal,
        })
        const json: ContentListResponse = response.ok
          ? await response.json()
          : { data: [], meta: { total: 0, per_page: 0, current_page: 1, last_page: 1 } }

        setResults(
          json.data
            .filter(
              (content) =>
                !content.deleted_at &&
                Boolean(content.video_ref) &&
                content.type !== 'series' &&
                content.type !== 'miniseries',
            )
            .map((content) => ({
              id: content.id,
              title: content.title,
              type: content.type as HorarioContent['type'],
              thumbnail_url: content.thumbnail_url,
            })),
        )
      } catch {
        if (!controller.signal.aborted) setResults([])
      } finally {
        if (!controller.signal.aborted) setSearching(false)
      }
    }, 300)

    return () => {
      clearTimeout(timeout)
      controller.abort()
    }
  }, [canalId, query])

  if (value) {
    return (
      <div className="flex items-center justify-between gap-3 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-3 py-2">
        <div className="flex min-w-0 items-center gap-2.5">
          {value.thumbnail_url && (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={value.thumbnail_url} alt="" className="h-10 w-16 shrink-0 rounded object-cover" />
          )}
          <span className="truncate text-[13px] text-[#111111]">
            {value.title}
            <span className="ml-2 text-[11px] uppercase tracking-wide text-[#ACACAC]">
              {TYPE_LABEL[value.type] ?? value.type}
            </span>
          </span>
        </div>
        <button
          type="button"
          onClick={() => onChange(null)}
          className="shrink-0 text-[12px] text-[#787774] transition-colors hover:text-[#9F2F2D]"
        >
          Remover
        </button>
      </div>
    )
  }

  return (
    <div>
      <input
        type="text"
        value={query}
        onChange={(event) => setQuery(event.target.value)}
        disabled={!canalId}
        placeholder={canalId ? 'Buscar filme ou documentário…' : 'Selecione um canal primeiro'}
      />
      {searching && <p className="mt-1 text-[12px] text-[#ACACAC]">Buscando…</p>}
      {results.length > 0 && (
        <div className="mt-1 divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((result) => (
            <button
              key={result.id}
              type="button"
              onClick={() => {
                onChange(result)
                setQuery('')
                setResults([])
              }}
              className="flex w-full items-center justify-between gap-3 px-3 py-2 text-left text-[13px] transition-colors hover:bg-[#F7F6F3]"
            >
              <span className="truncate text-[#111111]">{result.title}</span>
              <span className="shrink-0 text-[11px] uppercase tracking-wide text-[#ACACAC]">
                {TYPE_LABEL[result.type] ?? result.type}
              </span>
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
