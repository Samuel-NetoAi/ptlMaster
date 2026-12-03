import { cookies } from 'next/headers'

export async function POST(request: Request) {
  const body = await request.json()

  let apiRes: Response
  try {
    apiRes = await fetch(`${process.env.API_URL}/api/admin/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
      signal: AbortSignal.timeout(15000),
    })
  } catch {
    return Response.json({ error: {
      code: 'SERVICE_UNAVAILABLE',
      message: 'Não foi possível conectar ao servidor do painel. A API precisa estar disponível para entrar.',
    } }, { status: 503 })
  }

  const payload = await apiRes.json()

  if (!apiRes.ok) {
    return Response.json(payload, { status: apiRes.status })
  }

  const { data } = payload
  const isProd = process.env.NODE_ENV === 'production'
  const cookieStore = await cookies()

  cookieStore.set('admin_access_token', data.access_token, {
    httpOnly: true,
    sameSite: 'lax',
    secure: isProd,
    path: '/',
    expires: new Date(data.expires_at),
  })

  cookieStore.set('admin_refresh_token', data.refresh_token, {
    httpOnly: true,
    sameSite: 'lax',
    secure: isProd,
    path: '/',
    expires: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000),
  })

  return Response.json({ user: data.user })
}
