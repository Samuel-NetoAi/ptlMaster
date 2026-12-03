'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { useAdminUser } from '@/contexts/AdminUserContext'
import type { AdminRole } from '@/types/auth'
import type { AdminUserItem } from '@/types/user'
import { useConfirm } from '@/components/ui/ConfirmDialog'

const ROLE_LABEL: Record<AdminRole, string> = {
  super_admin: 'Super admin',
  editor: 'Editor',
  viewer: 'Visualizador',
}

const ROLE_BADGE_CLASS: Record<AdminRole, string> = {
  super_admin: 'bg-[#FBF3DB] text-[#956400]',
  editor: 'bg-[#E1F3FE] text-[#1F6C9F]',
  viewer: 'bg-[#F0F0EE] text-[#787774]',
}

interface Busy {
  id: string
  action: 'role' | 'remove' | 'reset'
}

function errorMessage(payload: unknown, fallback: string): string {
  if (!payload || typeof payload !== 'object') return fallback
  const error = (payload as { error?: { message?: string } }).error
  return error?.message ?? fallback
}

export function AdminsListClient({ admins: initialAdmins }: { admins: AdminUserItem[] }) {
  const router = useRouter()
  const { user: currentUser } = useAdminUser()
  const confirmDialog = useConfirm()
  const [admins, setAdmins] = useState(initialAdmins)
  const [busy, setBusy] = useState<Busy | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  function isBusy(id: string, action: Busy['action']): boolean {
    return busy?.id === id && busy.action === action
  }

  async function changeRole(admin: AdminUserItem, role: AdminRole) {
    if (role === admin.admin_role) return
    const confirmed = await confirmDialog(`Mudar o papel de ${admin.name} para ${ROLE_LABEL[role]}?`)
    if (!confirmed) return

    setBusy({ id: admin.id, action: 'role' })
    setError(null)
    setMessage(null)
    try {
      const res = await fetch(`/api/admin/users/${admin.id}/role`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ role }),
      })
      const body = await res.json().catch(() => null)
      if (!res.ok) {
        setError(errorMessage(body, `Não foi possível alterar o papel de ${admin.name}.`))
        return
      }
      setAdmins((prev) => prev.map((a) => (a.id === admin.id ? { ...a, admin_role: role } : a)))
      setMessage(`${admin.name} agora é ${ROLE_LABEL[role]}.`)
    } catch {
      setError('Falha de conexão — tente novamente.')
    } finally {
      setBusy(null)
    }
  }

  async function removeAccess(admin: AdminUserItem) {
    const confirmed = await confirmDialog({
      message: `Remover o acesso de admin de ${admin.name}? A conta volta a ser um usuário comum do app.`,
      confirmLabel: 'Remover acesso',
      tone: 'danger',
    })
    if (!confirmed) return

    setBusy({ id: admin.id, action: 'remove' })
    setError(null)
    setMessage(null)
    try {
      const res = await fetch(`/api/admin/users/${admin.id}/role`, { method: 'DELETE' })
      const body = await res.json().catch(() => null)
      if (!res.ok) {
        setError(errorMessage(body, `Não foi possível remover o acesso de ${admin.name}.`))
        return
      }
      setAdmins((prev) => prev.filter((a) => a.id !== admin.id))
      setMessage(`${admin.name} não é mais admin.`)
      router.refresh()
    } catch {
      setError('Falha de conexão — tente novamente.')
    } finally {
      setBusy(null)
    }
  }

  async function resetPassword(admin: AdminUserItem) {
    const confirmed = await confirmDialog(`Enviar redefinição de senha para ${admin.email}?`)
    if (!confirmed) return

    setBusy({ id: admin.id, action: 'reset' })
    setError(null)
    setMessage(null)
    try {
      const res = await fetch(`/api/admin/users/${admin.id}/reset-password`, { method: 'POST' })
      const body = await res.json().catch(() => null)
      if (!res.ok) {
        setError(errorMessage(body, `Não foi possível iniciar a redefinição de senha de ${admin.name}.`))
        return
      }
      setMessage(body?.data?.message ?? `Redefinição de senha enviada para ${admin.email}.`)
    } catch {
      setError('Falha de conexão — tente novamente.')
    } finally {
      setBusy(null)
    }
  }

  return (
    <div className="space-y-3">
      {error && (
        <p className="text-[13px] text-[#9F2F2D] bg-[#FDEBEC] border border-[#FDEBEC] rounded-md px-4 py-3">
          {error}
        </p>
      )}
      {message && (
        <p className="text-[13px] text-[#346538] bg-[#EDF3EC] border border-[#EDF3EC] rounded-md px-4 py-3">
          {message}
        </p>
      )}
      <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white">
        <table className="w-full text-[13px]">
          <thead>
            <tr className="border-b border-[#EAEAEA] bg-[#FAFAF8]">
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Nome</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">E-mail</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Papel</th>
              <th className="px-4 py-3 text-left text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Status</th>
              <th className="px-4 py-3 text-right text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Ações</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-[#EAEAEA]">
            {admins.map((admin) => {
              const isSelf = admin.id === currentUser.id
              const role = (admin.admin_role ?? 'viewer') as AdminRole
              return (
                <tr key={admin.id} className="hover:bg-[#FAFAF8] transition-colors">
                  <td className="px-4 py-3 font-medium text-[#111111]">{admin.name}</td>
                  <td className="px-4 py-3 text-[#787774]">{admin.email}</td>
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-2">
                      <span className={`rounded-full px-2.5 py-0.5 text-[11px] font-medium ${ROLE_BADGE_CLASS[role]}`}>
                        {ROLE_LABEL[role]}
                      </span>
                      <select
                        value={role}
                        onChange={(event) => changeRole(admin, event.target.value as AdminRole)}
                        disabled={isSelf || isBusy(admin.id, 'role')}
                        title={isSelf ? 'Você não pode alterar seu próprio papel.' : undefined}
                        className="text-[12px] py-1"
                      >
                        <option value="super_admin">Super admin</option>
                        <option value="editor">Editor</option>
                        <option value="viewer">Visualizador</option>
                      </select>
                    </div>
                  </td>
                  <td className="px-4 py-3">
                    {admin.is_banned ? (
                      <span className="rounded-full bg-[#FDEBEC] px-2.5 py-0.5 text-[11px] font-medium text-[#9F2F2D]">
                        banido
                      </span>
                    ) : (
                      <span className="rounded-full bg-[#EDF3EC] px-2.5 py-0.5 text-[11px] font-medium text-[#346538]">
                        ativo
                      </span>
                    )}
                  </td>
                  <td className="px-4 py-3">
                    <div className="flex justify-end gap-2">
                      <button
                        onClick={() => resetPassword(admin)}
                        disabled={isBusy(admin.id, 'reset')}
                        className="text-[12px] px-2.5 py-1 rounded-[4px] border border-[#EAEAEA] text-[#787774] hover:bg-[#F0F0EE] transition-colors disabled:opacity-40"
                      >
                        {isBusy(admin.id, 'reset') ? '…' : 'Resetar senha'}
                      </button>
                      <button
                        onClick={() => removeAccess(admin)}
                        disabled={isSelf || isBusy(admin.id, 'remove')}
                        title={isSelf ? 'Você não pode remover seu próprio acesso.' : undefined}
                        className="text-[12px] px-2.5 py-1 rounded-[4px] border border-[#FDEBEC] text-[#9F2F2D] hover:bg-[#FDEBEC] transition-colors disabled:opacity-40"
                      >
                        {isBusy(admin.id, 'remove') ? '…' : 'Remover acesso'}
                      </button>
                    </div>
                  </td>
                </tr>
              )
            })}
            {admins.length === 0 && (
              <tr>
                <td colSpan={5} className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
                  Nenhum administrador encontrado.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
    </div>
  )
}
