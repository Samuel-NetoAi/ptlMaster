import type { NextRequest } from 'next/server'
import { cookies } from 'next/headers'

export async function GET(
  _req: NextRequest,
  { params }: { params: Promise<{ guid: string }> },
) {
  const { guid } = await params

  const cookieStore = await cookies()
  const token = cookieStore.get('admin_access_token')?.value

  if (!token) {
    return Response.json({ error: { code: 'UNAUTHENTICATED' } }, { status: 401 })
  }

  const apiRes = await fetch(`${process.env.API_URL}/api/admin/upload/status/${guid}`, {
    headers: { Authorization: `Bearer ${token}` },
    cache: 'no-store',
  })

  const json = await apiRes.json()
  return Response.json(json, { status: apiRes.status })
}
