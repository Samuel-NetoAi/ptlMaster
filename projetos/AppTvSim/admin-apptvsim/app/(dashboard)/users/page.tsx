import { redirect } from 'next/navigation'
import type { AdminUserListResponse, AppUser, UserListResponse } from '@/types/user'
import { fetchAdminUser } from '@/lib/fetchAdminUser'
import { adminFetch } from '@/lib/adminFetch'
import { UsersTabs } from './UsersTabs'
import { UsersSearch } from './UsersSearch'

async function fetchUsers(search?: string): Promise<{ users: AppUser[]; total: number }> {
  const qs = search ? `?search=${encodeURIComponent(search)}&per_page=50` : '?per_page=50'
  const empty: UserListResponse = { data: [], meta: { total: 0, per_page: 50, current_page: 1, last_page: 1 } }
  const json = await adminFetch<UserListResponse>(`/users${qs}`, empty)
  return { users: json.data ?? [], total: json.meta?.total ?? 0 }
}

// Gestão de admins (Fase 1) — GET /admin/users/admins não pagina (lista
// pequena por natureza, ver AdminUserController::admins).
async function fetchAdmins(): Promise<{ admins: AdminUserListResponse['data'] }> {
  const json = await adminFetch<AdminUserListResponse>('/users/admins', { data: [] })
  return { admins: json.data ?? [] }
}

export default async function UsersPage({
  searchParams,
}: {
  searchParams: Promise<{ search?: string }>
}) {
  // Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
  // o Sidebar já escondia o link pra quem não é super_admin, mas a rota em
  // si ficava acessível por URL direta pra editor/viewer — o backend já
  // barra a ação (403 em admin:super_admin), mas a navegação chegava até
  // aqui mesmo assim. Guard explícito, mesmo padrão do layout do dashboard
  // (fetchAdminUser + redirect).
  const admin = await fetchAdminUser()
  if (admin?.admin_role !== 'super_admin') redirect('/')

  const { search } = await searchParams
  const [{ users, total }, { admins }] = await Promise.all([fetchUsers(search), fetchAdmins()])

  const searchSlot = <UsersSearch search={search} />

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-bold text-[#111111]">Usuários</h1>
          <p className="mt-1 text-[13px] text-[#787774]">Contas do app e administradores do painel.</p>
        </div>
      </div>

      <UsersTabs users={users} usersTotal={total} admins={admins} searchSlot={searchSlot} />
    </div>
  )
}
