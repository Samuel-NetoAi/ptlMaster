'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import type { ShortItem } from '@/types/short'
import { VideoPreviewButton } from '@/components/catalog/VideoPreviewButton'
import { useConfirm } from '@/components/ui/ConfirmDialog'

export function ShortsListClient({ shorts }: { shorts: ShortItem[] }) {
  const router = useRouter()
  const confirmDialog = useConfirm()
  const [busy, setBusy] = useState<string | null>(null)

  async function toggleActive(short: ShortItem) {
    setBusy(short.id)
    const action = short.is_published ? 'deactivate' : 'activate'
    await fetch(`/api/admin/shorts/${short.id}/${action}`, { method: 'PATCH' })
    setBusy(null)
    router.refresh()
  }

  async function handleDelete(short: ShortItem) {
    const confirmed = await confirmDialog({ message: `Excluir "${short.title}"?`, confirmLabel: 'Excluir', tone: 'danger' })
    if (!confirmed) return
    setBusy(short.id)
    await fetch(`/api/admin/shorts/${short.id}`, { method: 'DELETE' })
    setBusy(null)
    router.refresh()
  }

  async function handleRestore(short: ShortItem) {
    setBusy(short.id)
    await fetch(`/api/admin/shorts/${short.id}/restore`, { method: 'POST' })
    setBusy(null)
    router.refresh()
  }

  return (
    <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white">
      <table className="w-full text-[13px]">
        <thead>
          <tr className="border-b border-[#EAEAEA] bg-[#FAFAF8]">
            <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Título</th>
            <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Canal</th>
            <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Criador</th>
            <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Vídeo</th>
            <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Status</th>
            <th className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Ações</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-[#EAEAEA]">
          {shorts.map((s) => {
            return (
            <tr key={s.id} className="hover:bg-[#FAFAF8] transition-colors">
              <td className="px-4 py-3">
                {s.deleted_at ? (
                  <span className="font-medium text-[#787774]">{s.title}</span>
                ) : (
                  <Link href={`/shorts/${s.id}`} className="font-medium text-[#111111] hover:text-[#787774] transition-colors">
                    {s.title}
                  </Link>
                )}
              </td>
              <td className="px-4 py-3 text-[#787774]">{s.canal?.name ?? '—'}</td>
              <td className="px-4 py-3 text-[12px] text-[#787774]">{s.creator ?? '—'}</td>
              <td className="px-4 py-3 font-mono text-[12px]">
                {s.video_ref ? (
                  <div className="flex items-center gap-2">
                    <span className="text-[#346538]">{s.video_ref.slice(0, 8)}…</span>
                    <VideoPreviewButton videoRef={s.video_ref} />
                  </div>
                ) : (
                  <span className="text-[#ACACAC]">—</span>
                )}
              </td>
              <td className="px-4 py-3">
                {s.deleted_at
                  ? <span className="rounded-full bg-[#FDEBEC] px-2.5 py-0.5 text-[11px] font-medium text-[#9F2F2D]">excluído</span>
                  : s.is_published
                  ? <span className="rounded-full bg-[#EDF3EC] px-2.5 py-0.5 text-[11px] font-medium text-[#346538]">ativo</span>
                  : <span className="rounded-full bg-[#F0F0EE] px-2.5 py-0.5 text-[11px] font-medium text-[#787774]">inativo</span>}
              </td>
              <td className="px-4 py-3 text-right">
                <div className="flex justify-end gap-2">
                  {!s.deleted_at && (
                    <button
                      onClick={() => toggleActive(s)}
                      disabled={busy === s.id}
                      className={`text-[12px] px-2 py-1 rounded-[5px] border transition-colors disabled:opacity-50 ${
                        s.is_published
                          ? 'border-[#F5D66B] text-[#956400] hover:bg-[#FBF3DB]'
                          : 'border-[#B7D6B2] text-[#346538] hover:bg-[#EDF3EC]'
                      }`}
                    >
                      {busy === s.id ? '...' : s.is_published ? 'Desativar' : 'Ativar'}
                    </button>
                  )}
                  {!s.deleted_at && (
                    <Link
                      href={`/shorts/${s.id}`}
                      className="text-[12px] px-2 py-1 rounded-[5px] border border-[#EAEAEA] text-[#787774] hover:bg-[#F0F0EE] transition-colors"
                    >
                      Editar
                    </Link>
                  )}
                  {s.deleted_at ? (
                    <button
                      onClick={() => handleRestore(s)}
                      disabled={busy === s.id}
                      className="text-[12px] px-2 py-1 rounded-[5px] border border-[#B7D6B2] text-[#346538] hover:bg-[#EDF3EC] transition-colors disabled:opacity-50"
                    >
                      {busy === s.id ? '...' : 'Restaurar'}
                    </button>
                  ) : (
                    <button
                      onClick={() => handleDelete(s)}
                      disabled={busy === s.id}
                      className="text-[12px] px-2 py-1 rounded-[5px] border border-[#F3B6B4] text-[#9F2F2D] hover:bg-[#FDEBEC] transition-colors disabled:opacity-50"
                    >
                      Excluir
                    </button>
                  )}
                </div>
              </td>
            </tr>
            )
          })}
          {shorts.length === 0 && (
            <tr>
              <td colSpan={7} className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
                Nenhum short cadastrado.
              </td>
            </tr>
          )}
        </tbody>
      </table>
    </div>
  )
}
