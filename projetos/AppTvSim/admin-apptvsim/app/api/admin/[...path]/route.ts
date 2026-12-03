import type { NextRequest } from 'next/server'
import { cookies } from 'next/headers'

async function proxy(
  req: NextRequest,
  { params }: { params: Promise<{ path: string[] }> },
) {
  const { path } = await params
  const cookieStore = await cookies()
  const token = cookieStore.get('admin_access_token')?.value

  if (!token) {
    return Response.json({ error: { code: 'UNAUTHENTICATED' } }, { status: 401 })
  }

  const url = new URL(req.url)
  const laravelUrl = `${process.env.API_URL}/api/admin/${path.join('/')}${url.search}`

  const headers: Record<string, string> = {
    Authorization: `Bearer ${token}`,
  }

  let body: ArrayBuffer | undefined
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    const ct = req.headers.get('content-type')
    if (ct) headers['Content-Type'] = ct
    // arrayBuffer (não text) — text() decodifica como UTF-8 e corrompe
    // uploads binários (multipart/form-data com imagem, ex. thumbnail).
    body = await req.arrayBuffer()
  }

  const apiRes = await fetch(laravelUrl, {
    method: req.method,
    headers,
    body,
    cache: 'no-store',
  })

  const responseBody = await apiRes.text()
  return new Response(responseBody, {
    status: apiRes.status,
    headers: { 'Content-Type': apiRes.headers.get('content-type') ?? 'application/json' },
  })
}

export const GET = proxy
export const POST = proxy
export const PUT = proxy
export const PATCH = proxy
export const DELETE = proxy
