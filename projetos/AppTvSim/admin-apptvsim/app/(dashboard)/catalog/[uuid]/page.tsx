import { notFound } from 'next/navigation'
import Link from 'next/link'
import type { ContentDetail } from '@/types/content'
import { ContentEditForm } from './ContentEditForm'
import { SeasonsManager } from './SeasonsManager'
import { adminFetch } from '@/lib/adminFetch'

async function fetchContent(uuid: string): Promise<ContentDetail | null> {
  const body = await adminFetch<{ data: ContentDetail } | null>(`/contents/${uuid}`, null)
  return body?.data ?? null
}

export default async function ContentEditPage({
  params,
  searchParams,
}: {
  params: Promise<{ uuid: string }>
  searchParams: Promise<{ prefill_video?: string; prefill_title?: string; prefill_duration?: string }>
}) {
  const { uuid } = await params
  const { prefill_video, prefill_title, prefill_duration } = await searchParams
  const content = await fetchContent(uuid)

  if (!content) notFound()

  const TYPE_LABEL: Record<string, string> = {
    movie: 'Filme',
    series: 'Série',
    doc: 'Documentário',
    short: 'Short',
    miniseries: 'Minissérie',
  }

  return (
    <div className="max-w-2xl space-y-6">
      <Link href="/catalog" className="text-[12.5px] text-[#787774] hover:text-[#111111] transition-colors">
        ← Catálogo
      </Link>

      <div className="flex items-start justify-between">
        <div>
          <h1 className="text-xl font-bold text-[#111111]">{content.title}</h1>
          <p className="mt-1 text-[13px] text-[#787774]">
            {TYPE_LABEL[content.type] ?? content.type} · {content.release_year} · {content.canal?.name ?? '—'}
            {content.deleted_at ? (
              <span className="ml-2 rounded-full bg-[#FDEBEC] px-2 py-0.5 text-[11px] font-medium text-[#9F2F2D]">excluído</span>
            ) : content.is_published ? (
              <span className="ml-2 rounded-full bg-[#EDF3EC] px-2 py-0.5 text-[11px] font-medium text-[#346538]">publicado</span>
            ) : (
              <span className="ml-2 rounded-full bg-[#F0F0EE] px-2 py-0.5 text-[11px] font-medium text-[#787774]">rascunho</span>
            )}
          </p>
        </div>
        {content.thumbnail_url && (
          <img
            src={content.thumbnail_url}
            alt={content.title}
            className="h-20 w-14 rounded object-cover"
          />
        )}
      </div>

      <ContentEditForm content={content} />

      <SeasonsManager
        contentId={content.id}
        contentType={content.type}
        seasons={content.seasons}
        initialVideoRef={prefill_video}
        initialVideoTitle={prefill_title}
        initialDurationSeconds={prefill_duration ? Number(prefill_duration) : undefined}
      />
    </div>
  )
}
