import { cookies } from 'next/headers'

/**
 * Fetch server-side pro backend admin autenticado — cookie → token →
 * Authorization header → JSON, com fallback silencioso (sem sessão, erro de
 * rede ou resposta não-ok). `path` é relativo a /api/admin (ex.: '/contents').
 */
export async function adminFetch<T>(path: string, fallback: T): Promise<T> {
  const cookieStore = await cookies()
  const token = cookieStore.get('admin_access_token')?.value
  if (!token) return fallback

  try {
    const res = await fetch(`${process.env.API_URL}/api/admin${path}`, {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
    })
    if (!res.ok) return fallback
    return (await res.json()) as T
  } catch {
    return fallback
  }
}
