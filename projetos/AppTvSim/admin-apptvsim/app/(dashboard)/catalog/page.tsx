import Link from 'next/link'
import type { ContentListResponse, ContentType } from '@/types/content'
import type { Canal, CanalListResponse } from '@/types/canal'
import { VideoPreviewButton } from '@/components/catalog/VideoPreviewButton'
import { RestoreContentButton } from './RestoreContentButton'
import { CatalogFilters } from './CatalogFilters'
import { adminFetch } from '@/lib/adminFetch'

type Status = 'all' | 'published' | 'unpublished' | 'trashed'

interface Filters {
  search?: string
  type?: ContentType
  status?: Status
  canal?: string
  page?: string
}

async function fetchContents(filters: Filters): Promise<ContentListResponse> {
  const empty: ContentListResponse = { data: [], meta: { total: 0, per_page: 20, current_page: 1, last_page: 1 } }

  const qs = new URLSearchParams({ per_page: '20' })
  if (filters.search) qs.set('search', filters.search)
  if (filters.type) qs.set('type', filters.type)
  if (filters.status && filters.status !== 'all') qs.set('status', filters.status)
  if (filters.canal) qs.set('canal', filters.canal)
  if (filters.page) qs.set('page', filters.page)

  return adminFetch<ContentListResponse>(`/contents?${qs.toString()}`, empty)
}

// Canais em que o ator pode escrever (mesmo endpoint do dropdown dos
// formulários de criação, GET /admin/canais → CanalController::adminIndex) —
// alimenta o filtro da tabela. Achado de baixa severidade da auditoria de
// multi-tenancy (2026-08-06): super_admin com vários canais não tinha como
// restringir a listagem a um só.
async function fetchCanais(): Promise<Canal[]> {
  const json = await adminFetch<CanalListResponse>('/canais', { data: [] })
  return json.data
}

const TYPE_LABEL: Record<string, string> = {
  movie: 'Filme',
  series: 'Série',
  doc: 'Doc',
  short: 'Short',
  miniseries: 'Minissérie',
}

function pageHref(filters: Filters, page: number): string {
  const qs = new URLSearchParams()
  if (filters.search) qs.set('search', filters.search)
  if (filters.type) qs.set('type', filters.type)
  if (filters.status && filters.status !== 'all') qs.set('status', filters.status)
  if (filters.canal) qs.set('canal', filters.canal)
  if (page > 1) qs.set('page', String(page))
  const query = qs.toString()
  return query ? `/catalog?${query}` : '/catalog'
}

export default async function CatalogPage({
  searchParams,
}: {
  searchParams: Promise<{ search?: string; type?: string; status?: string; canal?: string; page?: string }>
}) {
  const sp = await searchParams
  const filters: Filters = {
    search: sp.search,
    type: (sp.type as ContentType) || undefined,
    status: (sp.status as Status) || 'all',
    canal: sp.canal,
    page: sp.page,
  }
  const [{ data: contents, meta }, canais] = await Promise.all([fetchContents(filters), fetchCanais()])
  const hasFilters = Boolean(
    filters.search || filters.type || (filters.status && filters.status !== 'all') || filters.canal,
  )

  return (
    <div className="space-y-6">

      {/* Page header */}
      <div className="flex items-start justify-between">
        <div>
          <p className="text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC] mb-1">
            Passo 2
          </p>
          <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">Catálogo</h1>
          <p className="mt-0.5 text-[13px] text-[#787774]">
            {meta.total} título(s) — edite metadados, publique e gerencie temporadas/episódios de séries.
          </p>
        </div>
        <div className="flex gap-2">
          <Link
            href="/catalog/new"
            className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-1.5 text-[13px] font-medium text-[#111111] hover:bg-[#F7F6F3] transition-colors"
          >
            Novo conteúdo
          </Link>
          <Link
            href="/organize"
            className="rounded-[5px] bg-[#111111] px-3.5 py-1.5 text-[13px] font-medium text-white hover:bg-[#333333] active:scale-[0.98] transition-all"
          >
            Organizar vídeos
          </Link>
        </div>
      </div>

      {/* Filtros */}
      <CatalogFilters
        search={filters.search}
        type={filters.type}
        status={filters.status ?? 'all'}
        canal={filters.canal}
        canais={canais}
        hasFilters={hasFilters}
      />

      {/* Table */}
      <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white">
        <table className="w-full text-[13px]">
          <thead>
            <tr className="border-b border-[#EAEAEA] bg-[#FAFAF8]">
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Título</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Canal</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Tipo</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Ano</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Vídeo</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Status</th>
              <th className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Ações</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-[#EAEAEA]">
            {contents.map((c) => (
              <tr key={c.id} className="hover:bg-[#FAFAF8] transition-colors">
                <td className="px-4 py-3">
                  <Link
                    href={`/catalog/${c.id}`}
                    className={`font-medium transition-colors ${c.deleted_at ? 'text-[#787774] hover:text-[#111111]' : 'text-[#111111] hover:text-[#787774]'}`}
                  >
                    {c.title}
                  </Link>
                </td>
                <td className="px-4 py-3 text-[#787774]">{c.canal?.name ?? '—'}</td>
                <td className="px-4 py-3 text-[#787774]">{TYPE_LABEL[c.type] ?? c.type}</td>
                <td className="px-4 py-3 text-[#787774]">{c.release_year}</td>
                <td className="px-4 py-3 font-mono text-[12px]">
                  {c.video_ref ? (
                    <div className="flex items-center gap-2">
                      <span className="text-[#346538]">{c.video_ref.slice(0, 8)}…</span>
                      <VideoPreviewButton videoRef={c.video_ref} />
                    </div>
                  ) : (
                    <span className="text-[#ACACAC]">—</span>
                  )}
                </td>
                <td className="px-4 py-3">
                  {c.deleted_at ? (
                    <span className="rounded-full bg-[#FDEBEC] px-2.5 py-0.5 text-[11px] font-medium text-[#9F2F2D]">
                      excluído
                    </span>
                  ) : c.is_published ? (
                    <span className="rounded-full bg-[#EDF3EC] px-2.5 py-0.5 text-[11px] font-medium text-[#346538]">
                      publicado
                    </span>
                  ) : (
                    <span className="rounded-full bg-[#F0F0EE] px-2.5 py-0.5 text-[11px] font-medium text-[#787774]">
                      rascunho
                    </span>
                  )}
                </td>
                <td className="px-4 py-3 text-right">
                  {c.deleted_at && <RestoreContentButton contentId={c.id} />}
                </td>
              </tr>
            ))}
            {contents.length === 0 && (
              <tr>
                <td colSpan={7} className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
                  {hasFilters ? 'Nenhum conteúdo encontrado pra esse filtro.' : 'Nenhum conteúdo cadastrado.'}
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>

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
