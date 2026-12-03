'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'

export function RestoreContentButton({ contentId }: { contentId: string }) {
  const router = useRouter()
  const [busy, setBusy] = useState(false)

  async function handleRestore() {
    setBusy(true)
    await fetch(`/api/admin/contents/${contentId}/restore`, { method: 'POST' })
    setBusy(false)
    router.refresh()
  }

  return (
    <button
      type="button"
      onClick={handleRestore}
      disabled={busy}
      className="text-[12px] px-2 py-1 rounded-[5px] border border-[#B7D6B2] text-[#346538] hover:bg-[#EDF3EC] transition-colors disabled:opacity-50"
    >
      {busy ? '...' : 'Restaurar'}
    </button>
  )
}
