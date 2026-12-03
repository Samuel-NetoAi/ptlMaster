'use client'

import { useEffect, useState } from 'react'
import type { ContentListResponse } from '@/types/content'
import type { RelatedContentRef } from '@/types/short'

const TYPE_LABEL: Record<string, string> = {
  movie: 'Filme',
  series: 'Série',
  miniseries: 'Minissérie',
  doc: 'Documentário',
}

interface Props {
  canalId: string
  value: RelatedContentRef | null
  onChange: (content: RelatedContentRef | null) => void
}

/**
 * Busca conteúdo existente (filme/série/doc) do canal selecionado pra
 * vincular a um short — vira o botão "Play" do rail do Explorar no app
 * (Content::relatedContent()). GET /admin/contents já exclui shorts;
 * filtra por canal aqui só pra já mostrar resultados compatíveis — o
 * backend recusa com 422 se o uuid enviado for de outro canal.
 */
export function RelatedContentPicker({ canalId, value, onChange }: Props) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<Array<{ id: string; title: string; type: string; thumbnail_url: string | null }>>([])
  const [searching, setSearching] = useState(false)

  useEffect(() => {
    if (!canalId || !query.trim()) {
      setResults([])
      return
    }

    const t = setTimeout(async () => {
      setSearching(true)
      try {
        const qs = new URLSearchParams({ search: query.trim(), canal: canalId, per_page: '10' })
        const res = await fetch(`/api/admin/contents?${qs.toString()}`, { cache: 'no-store' })
        const json: ContentListResponse = res.ok
          ? await res.json()
          : { data: [], meta: { total: 0, per_page: 0, current_page: 1, last_page: 1 } }
        setResults(json.data.filter((c) => !c.deleted_at))
      } finally {
        setSearching(false)
      }
    }, 300)

    return () => clearTimeout(t)
  }, [query, canalId])

  if (value) {
    return (
      <div className="flex items-center justify-between gap-2 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-2.5 py-1.5">
        <span className="truncate text-[13px] text-[#111111]">
          {value.title}
          <span className="ml-2 text-[11px] uppercase tracking-wide text-[#ACACAC]">
            {TYPE_LABEL[value.type] ?? value.type}
          </span>
        </span>
        <button
          type="button"
          onClick={() => onChange(null)}
          className="shrink-0 text-[12px] text-[#787774] hover:text-[#9F2F2D] transition-colors"
        >
          Remover
        </button>
      </div>
    )
  }

  return (
    <div>
      <input
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        disabled={!canalId}
        placeholder={canalId ? 'Buscar filme, série, doc…' : 'Selecione um canal primeiro'}
      />
      {searching && <p className="mt-1 text-[12px] text-[#ACACAC]">Buscando…</p>}
      {results.length > 0 && (
        <div className="mt-1 divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((r) => (
            <button
              key={r.id}
              type="button"
              onClick={() => {
                onChange(r)
                setQuery('')
                setResults([])
              }}
              className="flex w-full items-center justify-between px-3 py-2 text-left text-[13px] hover:bg-[#F7F6F3] transition-colors"
            >
              <span className="text-[#111111]">{r.title}</span>
              <span className="text-[11px] uppercase tracking-wide text-[#ACACAC]">
                {TYPE_LABEL[r.type] ?? r.type}
              </span>
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
