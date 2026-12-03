import Link from 'next/link'
import type { ShortListResponse } from '@/types/short'
import type { Canal, CanalListResponse } from '@/types/canal'
import { ShortsListClient } from './ShortsListClient'
import { ShortsFilters } from './ShortsFilters'
import { adminFetch } from '@/lib/adminFetch'

type Status = 'all' | 'active' | 'inactive' | 'trashed'

interface Filters {
  search?: string
  status?: Status
  canal?: string
  page?: string
}

async function fetchShorts(filters: Filters, hasFilters: boolean): Promise<ShortListResponse> {
  const empty: ShortListResponse = { data: [], meta: { total: 0, per_page: 20, current_page: 1, last_page: 1 } }

  // Sem filtro, busca até 100 (teto do backend) numa página só — é o que
  // permite reordenar o feed com segurança (ver ShortsListClient: mover
  // só funciona quando a lista mostrada é a lista completa). Com filtro
  // ativo a paginação normal (20) volta, já que ali o objetivo é achar
  // algo específico, não reordenar o feed inteiro.
  const qs = new URLSearchParams({ per_page: hasFilters ? '20' : '100' })
  if (filters.search) qs.set('search', filters.search)
  if (filters.status && filters.status !== 'all') qs.set('status', filters.status)
  if (filters.canal) qs.set('canal', filters.canal)
  if (filters.page) qs.set('page', filters.page)

  return adminFetch<ShortListResponse>(`/shorts?${qs.toString()}`, empty)
}

// Mesmo padrão de app/(dashboard)/catalog/page.tsx — achado de baixa
// severidade da auditoria de multi-tenancy (2026-08-06).
async function fetchCanais(): Promise<Canal[]> {
  const json = await adminFetch<CanalListResponse>('/canais', { data: [] })
  return json.data
}

function pageHref(filters: Filters, page: number): string {
  const qs = new URLSearchParams()
  if (filters.search) qs.set('search', filters.search)
  if (filters.status && filters.status !== 'all') qs.set('status', filters.status)
  if (filters.canal) qs.set('canal', filters.canal)
  if (page > 1) qs.set('page', String(page))
  const query = qs.toString()
  return query ? `/shorts?${query}` : '/shorts'
}

export default async function ShortsPage({
  searchParams,
}: {
  searchParams: Promise<{ search?: string; status?: string; canal?: string; page?: string }>
}) {
  const sp = await searchParams
  const filters: Filters = {
    search: sp.search,
    status: (sp.status as Status) || 'all',
    canal: sp.canal,
    page: sp.page,
  }
  const hasFilters = Boolean(filters.search || (filters.status && filters.status !== 'all') || filters.canal)
  const [{ data: shorts, meta }, canais] = await Promise.all([
    fetchShorts(filters, hasFilters),
    fetchCanais(),
  ])

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <p className="text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC] mb-1">
            Passo 3 · gestão própria
          </p>
          <h1 className="text-xl font-bold text-[#111111]">Shorts</h1>
          <p className="mt-1 text-[13px] text-[#787774]">{meta.total} short(s) — não passam pelo Catálogo.</p>
        </div>
        <Link
          href="/shorts/new"
          className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] transition-colors"
        >
          Novo short
        </Link>
      </div>

      <ShortsFilters
        search={filters.search}
        status={filters.status ?? 'all'}
        canal={filters.canal}
        canais={canais}
        hasFilters={hasFilters}
      />

      <ShortsListClient shorts={shorts} />

      {meta.last_page > 1 && (
        <div className="flex items-center justify-between text-[12.5px] text-[#787774]">
          <span>Página {meta.current_page} de {meta.last_page}</span>
          <div className="flex gap-2">
            <Link
              href={pageHref(filters, meta.current_page - 1)}
              aria-disabled={meta.current_page <= 1}
              className={`rounded border border-[#EAEAEA] px-2.5 py-1 ${meta.current_page <= 1 ? 'pointer-events-none opacity-40' : 'hover:bg-[#F0F0EE]'}`}
            >
              ← Anterior
            </Link>
            <Link
              href={pageHref(filters, meta.current_page + 1)}
              aria-disabled={meta.current_page >= meta.last_page}
              className={`rounded border border-[#EAEAEA] px-2.5 py-1 ${meta.current_page >= meta.last_page ? 'pointer-events-none opacity-40' : 'hover:bg-[#F0F0EE]'}`}
            >
              Próxima →
            </Link>
          </div>
        </div>
      )}
    </div>
  )
}
