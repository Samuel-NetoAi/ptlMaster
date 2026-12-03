'use client'

import Link from 'next/link'
import { useListFilterNav } from '@/lib/useListFilterNav'
import { SearchInput } from '@/components/filters/SearchInput'
import type { Canal } from '@/types/canal'

type Status = 'all' | 'published' | 'unpublished' | 'trashed'

const STATUS_LABEL: Record<Status, string> = {
  all: 'Todos',
  published: 'Publicado',
  unpublished: 'Rascunho',
  trashed: 'Excluído',
}

export function CatalogFilters({
  search,
  type,
  status,
  canal,
  canais,
  hasFilters,
}: {
  search?: string
  type?: string
  status: Status
  canal?: string
  canais: Canal[]
  hasFilters: boolean
}) {
  const navigate = useListFilterNav()

  function update(patch: Record<string, string | undefined>) {
    navigate({ search, type, status: status === 'all' ? undefined : status, canal, ...patch })
  }

  return (
    <div className="flex flex-wrap items-center gap-2">
      <SearchInput
        key={search ?? ''}
        initialValue={search}
        placeholder="Buscar por título…"
        onDebouncedChange={(value) => update({ search: value || undefined })}
        className="w-64"
      />
      <select value={type ?? ''} onChange={(e) => update({ type: e.target.value || undefined })}>
        <option value="">Todos os tipos</option>
        <option value="movie">Filme</option>
        <option value="series">Série</option>
        <option value="doc">Documentário</option>
        <option value="miniseries">Minissérie</option>
      </select>
      <select value={status} onChange={(e) => update({ status: e.target.value === 'all' ? undefined : e.target.value })}>
        {(['all', 'published', 'unpublished', 'trashed'] as Status[]).map((s) => (
          <option key={s} value={s}>{STATUS_LABEL[s]}</option>
        ))}
      </select>
      {canais.length > 1 && (
        <select value={canal ?? ''} onChange={(e) => update({ canal: e.target.value || undefined })}>
          <option value="">Todos os canais</option>
          {canais.map((c) => (
            <option key={c.id} value={c.id}>{c.name}</option>
          ))}
        </select>
      )}
      {hasFilters && (
        <Link href="/catalog" className="text-[12.5px] text-[#ACACAC] hover:text-[#787774] transition-colors">
          Limpar
        </Link>
      )}
    </div>
  )
}
