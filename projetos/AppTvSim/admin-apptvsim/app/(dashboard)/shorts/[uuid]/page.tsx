import { notFound } from 'next/navigation'
import Link from 'next/link'
import type { ShortItem } from '@/types/short'
import { ShortEditForm } from './ShortEditForm'
import { adminFetch } from '@/lib/adminFetch'

async function fetchShort(uuid: string): Promise<ShortItem | null> {
  const body = await adminFetch<{ data: ShortItem } | null>(`/shorts/${uuid}`, null)
  return body?.data ?? null
}

export default async function ShortEditPage({
  params,
}: {
  params: Promise<{ uuid: string }>
}) {
  const { uuid } = await params
  const short = await fetchShort(uuid)

  if (!short) notFound()

  return (
    <div className="max-w-2xl space-y-6">
      <Link href="/shorts" className="text-[12.5px] text-[#787774] hover:text-[#111111] transition-colors">
        ← Shorts
      </Link>

      <div className="flex items-start justify-between">
        <div>
          <h1 className="text-xl font-bold text-[#111111]">{short.title}</h1>
          <p className="mt-1 text-[13px] text-[#787774]">
            {short.creator ? `@${short.creator}` : 'Sem criador'} · {short.canal?.name ?? '—'}
            {short.is_published
              ? <span className="ml-2 rounded-full bg-[#EDF3EC] px-2 py-0.5 text-[11px] font-medium text-[#346538]">ativo</span>
              : <span className="ml-2 rounded-full bg-[#F0F0EE] px-2 py-0.5 text-[11px] font-medium text-[#787774]">inativo</span>}
          </p>
        </div>
        {short.thumbnail_url && (
          <img
            src={short.thumbnail_url}
            alt={short.title}
            className="h-24 w-14 rounded object-cover"
          />
        )}
      </div>

      <ShortEditForm short={short} />
    </div>
  )
}
