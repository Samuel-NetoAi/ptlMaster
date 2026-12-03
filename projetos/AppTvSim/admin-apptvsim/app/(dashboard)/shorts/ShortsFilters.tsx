'use client'

import Link from 'next/link'
import { useListFilterNav } from '@/lib/useListFilterNav'
import { SearchInput } from '@/components/filters/SearchInput'
import type { Canal } from '@/types/canal'

type Status = 'all' | 'active' | 'inactive' | 'trashed'

const STATUS_LABEL: Record<Status, string> = {
  all: 'Todos',
  active: 'Ativo',
  inactive: 'Inativo',
  trashed: 'Excluído',
}

export function ShortsFilters({
  search,
  status,
  canal,
  canais,
  hasFilters,
}: {
  search?: string
  status: Status
  canal?: string
  canais: Canal[]
  hasFilters: boolean
}) {
  const navigate = useListFilterNav()

  function update(patch: Record<string, string | undefined>) {
    navigate({ search, status: status === 'all' ? undefined : status, canal, ...patch })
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
      <select value={status} onChange={(e) => update({ status: e.target.value === 'all' ? undefined : e.target.value })}>
        {(['all', 'active', 'inactive', 'trashed'] as Status[]).map((s) => (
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
        <Link href="/shorts" className="text-[12.5px] text-[#ACACAC] hover:text-[#787774] transition-colors">
          Limpar
        </Link>
      )}
    </div>
  )
}
