'use client'

import { useEffect, useState } from 'react'
import type {
  HorarioEpisode,
  HorarioEpisodeSelection,
  HorarioEpisodeSearchItem,
  HorarioEpisodeSearchResponse,
} from '@/types/horario'

function episodeLabel(episode: Pick<HorarioEpisode, 'series_title' | 'season_number' | 'number' | 'title'>) {
  const series = episode.series_title ?? 'Série'
  const season = episode.season_number ?? '—'
  return `${series} T${season}E${episode.number} — ${episode.title}`
}

export function HorarioEpisodePicker({
  canalId,
  value,
  onChange,
}: {
  canalId: string
  value: HorarioEpisodeSelection | null
  onChange: (episode: HorarioEpisodeSelection | null) => void
}) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<HorarioEpisodeSearchItem[]>([])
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
        const response = await fetch(`/api/admin/episodes?${qs.toString()}`, {
          cache: 'no-store',
          signal: controller.signal,
        })
        const json: HorarioEpisodeSearchResponse = response.ok
          ? await response.json()
          : { data: [] }
        setResults(json.data.filter((episode) => Boolean(episode.video_ref)))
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
          <span className="truncate text-[13px] text-[#111111]">{episodeLabel(value)}</span>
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
        placeholder={canalId ? 'Buscar episódio pelo título…' : 'Selecione um canal primeiro'}
      />
      {searching && <p className="mt-1 text-[12px] text-[#ACACAC]">Buscando…</p>}
      {results.length > 0 && (
        <div className="mt-1 divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((result) => (
            <button
              key={result.id}
              type="button"
              onClick={() => {
                onChange({
                  id: result.id,
                  title: result.title,
                  number: result.number,
                  thumbnail_url: null,
                  series_title: result.series_title,
                  season_number: result.season_number,
                })
                setQuery('')
                setResults([])
              }}
              className="block w-full px-3 py-2 text-left text-[13px] text-[#111111] transition-colors hover:bg-[#F7F6F3]"
            >
              {episodeLabel(result)}
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
