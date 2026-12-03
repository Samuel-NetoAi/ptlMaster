'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import type { AdminRole } from '@/types/auth'
import type { AppUser } from '@/types/user'
import { useConfirm } from '@/components/ui/ConfirmDialog'

interface Busy {
  id: string
  action: 'ban' | 'promote'
}

export function UsersListClient({ users }: { users: AppUser[] }) {
  const router = useRouter()
  const confirmDialog = useConfirm()
  const [busy, setBusy] = useState<Busy | null>(null)
  const [error, setError] = useState<string | null>(null)

  function isBusy(id: string, action: Busy['action']): boolean {
    return busy?.id === id && busy.action === action
  }

  // Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
  // o backend já protege certo (403 pra quem não é super_admin), mas o
  // botão não checava a resposta — um clique que tomava 403 só limpava o
  // spinner e chamava router.refresh(), fingindo que a ação funcionou.
  async function toggleBan(user: AppUser) {
    const action = user.is_banned ? 'unban' : 'ban'
    const msg = user.is_banned
      ? `Desbanir ${user.name}?`
      : `Banir ${user.name}? O usuário perderá acesso imediatamente.`
    const confirmed = await confirmDialog({ message: msg, confirmLabel: user.is_banned ? 'Desbanir' : 'Banir', tone: user.is_banned ? 'default' : 'danger' })
    if (!confirmed) return

    setBusy({ id: user.id, action: 'ban' })
    setError(null)
    try {
      const res = await fetch(`/api/admin/users/${user.id}/${action}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({}),
      })
      if (!res.ok) {
        const body = await res.json().catch(() => null)
        const fallback = action === 'ban' ? 'banir' : 'desbanir'
        setError(body?.error?.message ?? `Não foi possível ${fallback} ${user.name}.`)
        return
      }
    } catch {
      setError('Falha de conexão — tente novamente.')
      return
    } finally {
      setBusy(null)
    }
    router.refresh()
  }

  // "Tornar admin" reusa o mesmo PATCH .../role que promove qualquer
  // usuário (ver AdminUserController::updateRole) — é o único jeito de
  // criar o primeiro admin na Fase 1, já que convite/aceite ficou fora
  // desta entrega. router.refresh() porque a promoção move o usuário pra
  // a aba "Administradores", que veio de um fetch separado no server.
  async function promote(user: AppUser, role: AdminRole) {
    const roleLabel = { super_admin: 'Super admin', editor: 'Editor', viewer: 'Visualizador' }[role]
    const confirmed = await confirmDialog(`Tornar ${user.name} admin com papel "${roleLabel}"?`)
    if (!confirmed) return

    setBusy({ id: user.id, action: 'promote' })
    setError(null)
    try {
      const res = await fetch(`/api/admin/users/${user.id}/role`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ role }),
      })
      if (!res.ok) {
        const body = await res.json().catch(() => null)
        setError(body?.error?.message ?? `Não foi possível tornar ${user.name} admin.`)
        return
      }
    } catch {
      setError('Falha de conexão — tente novamente.')
      return
    } finally {
      setBusy(null)
    }
    router.refresh()
  }

  return (
    <div className="space-y-3">
      {error && (
        <p className="text-[13px] text-[#9F2F2D] bg-[#FDEBEC] border border-[#FDEBEC] rounded-md px-4 py-3">
          {error}
        </p>
      )}
      <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white">
        <table className="w-full text-[13px]">
          <thead>
            <tr className="border-b border-[#EAEAEA] bg-[#FAFAF8]">
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Nome</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">E-mail</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Cadastro</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Status</th>
              <th className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Ações</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-[#EAEAEA]">
            {users.map((u) => (
              <tr key={u.id} className="hover:bg-[#FAFAF8] transition-colors">
                <td className="px-4 py-3 font-medium text-[#111111]">{u.name}</td>
                <td className="px-4 py-3 text-[#787774]">{u.email}</td>
                <td className="px-4 py-3 text-[12px] text-[#ACACAC] font-mono">
                  {u.created_at ? new Date(u.created_at).toLocaleDateString('pt-BR') : '—'}
                </td>
                <td className="px-4 py-3">
                  {u.is_banned ? (
                    <span
                      className="rounded-full bg-[#FDEBEC] px-2.5 py-0.5 text-[11px] font-medium text-[#9F2F2D]"
                      title={u.banned_reason ?? undefined}
                    >
                      banido
                    </span>
                  ) : (
                    <span className="rounded-full bg-[#EDF3EC] px-2.5 py-0.5 text-[11px] font-medium text-[#346538]">
                      ativo
                    </span>
                  )}
                </td>
                <td className="px-4 py-3">
                  <div className="flex justify-end items-center gap-2">
                    <select
                      defaultValue=""
                      onChange={(event) => {
                        const role = event.target.value as AdminRole
                        event.target.value = ''
                        if (role) promote(u, role)
                      }}
                      disabled={isBusy(u.id, 'promote')}
                      title="Tornar esta conta um admin do painel"
                      className="text-[12px] py-1"
                    >
                      <option value="">Tornar admin…</option>
                      <option value="super_admin">Super admin</option>
                      <option value="editor">Editor</option>
                      <option value="viewer">Visualizador</option>
                    </select>
                    <button
                      onClick={() => toggleBan(u)}
                      disabled={isBusy(u.id, 'ban')}
                      className={`text-[12px] px-2.5 py-1 rounded-[4px] border transition-colors disabled:opacity-40 ${
                        u.is_banned
                          ? 'border-[#EDF3EC] text-[#346538] hover:bg-[#EDF3EC]'
                          : 'border-[#FDEBEC] text-[#9F2F2D] hover:bg-[#FDEBEC]'
                      }`}
                    >
                      {isBusy(u.id, 'ban') ? '…' : u.is_banned ? 'Desbanir' : 'Banir'}
                    </button>
                  </div>
                </td>
              </tr>
            ))}
            {users.length === 0 && (
              <tr>
                <td colSpan={5} className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
                  Nenhum usuário encontrado.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
    </div>
  )
}
