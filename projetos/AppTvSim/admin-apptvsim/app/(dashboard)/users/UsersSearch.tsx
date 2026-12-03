'use client'

import Link from 'next/link'
import { useListFilterNav } from '@/lib/useListFilterNav'
import { SearchInput } from '@/components/filters/SearchInput'

export function UsersSearch({ search }: { search?: string }) {
  const navigate = useListFilterNav()

  return (
    <div className="flex items-center gap-2">
      <SearchInput
        key={search ?? ''}
        initialValue={search}
        placeholder="Buscar por nome ou e-mail…"
        onDebouncedChange={(value) => navigate({ search: value || undefined })}
        className="w-72"
      />
      {search && (
        <Link href="/users" className="text-[12.5px] text-[#ACACAC] hover:text-[#787774] transition-colors">
          Limpar
        </Link>
      )}
    </div>
  )
}
