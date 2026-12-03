'use client'

import { useRouter } from 'next/navigation'
import { useCanais } from '@/lib/useCanais'
import type { Canal } from '@/types/canal'

export function Header() {
  const router = useRouter()
  const { canais, loading } = useCanais()

  async function handleLogout() {
    await fetch('/api/auth/logout', { method: 'POST' })
    router.push('/login')
  }

  return (
    <header className="h-12 bg-white border-b border-[#EAEAEA] flex items-center justify-between px-8 gap-5 shrink-0">
      <CanalIndicator canais={canais} loading={loading} />
      <button
        onClick={handleLogout}
        className="text-[12.5px] text-[#787774] hover:text-[#111111] transition-colors"
      >
        Sair
      </button>
    </header>
  )
}

// Só informativo (quais canais este admin pode escrever) — não é um
// seletor de "canal atual", porque essa noção não existe no backend: cada
// tela filtra/escolhe canal explicitamente (ver AuthorizesCanalWrites).
// Existe pra reduzir o risco de editar pensando estar em outro canal quando
// o admin tem acesso a mais de um.
function CanalIndicator({ canais, loading }: { canais: Canal[]; loading: boolean }) {
  if (loading) return <span className="h-4 w-24 rounded bg-[#F0F0EE] animate-pulse" />
  if (canais.length === 0) return <span />

  const label = canais.length === 1 ? canais[0].name : `${canais.length} canais`

  return (
    <span
      className="flex items-center gap-1.5 text-[12px] text-[#787774]"
      title={canais.length > 1 ? canais.map((c) => c.name).join(', ') : undefined}
    >
      <span className="h-1.5 w-1.5 rounded-full bg-[#346538]" />
      {label}
    </span>
  )
}
