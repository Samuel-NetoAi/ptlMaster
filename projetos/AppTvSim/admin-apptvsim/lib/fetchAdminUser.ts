import { adminFetch } from '@/lib/adminFetch'
import type { AdminUser } from '@/types/auth'

/**
 * Sessão do admin autenticado, resolvida server-side pelo cookie
 * `admin_access_token`. Usada pelo layout do dashboard (redireciona pro
 * login sem sessão) e por páginas que precisam checar a role antes de
 * renderizar (ex.: /users, restrita a super_admin — ver
 * app/(dashboard)/users/page.tsx).
 */
export async function fetchAdminUser(): Promise<AdminUser | null> {
  const body = await adminFetch<{ data: AdminUser } | null>('/auth/me', null)
  return body?.data ?? null
}
