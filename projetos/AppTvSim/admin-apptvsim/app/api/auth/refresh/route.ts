import { cookies } from 'next/headers'

export async function POST() {
  const cookieStore = await cookies()
  const refreshToken = cookieStore.get('admin_refresh_token')?.value

  if (!refreshToken) {
    return Response.json({ error: { code: 'UNAUTHENTICATED' } }, { status: 401 })
  }

  const apiRes = await fetch(`${process.env.API_URL}/api/admin/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refresh_token: refreshToken }),
  })

  const payload = await apiRes.json()

  if (!apiRes.ok) {
    return Response.json(payload, { status: apiRes.status })
  }

  const { data } = payload
  const isProd = process.env.NODE_ENV === 'production'

  cookieStore.set('admin_access_token', data.access_token, {
    httpOnly: true,
    sameSite: 'lax',
    secure: isProd,
    path: '/',
    expires: new Date(data.expires_at),
  })

  return Response.json({ ok: true })
}
