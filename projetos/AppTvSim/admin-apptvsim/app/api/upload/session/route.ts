import { cookies } from 'next/headers'

export async function POST(request: Request) {
  const cookieStore = await cookies()
  const token = cookieStore.get('admin_access_token')?.value

  if (!token) {
    return Response.json({ error: { code: 'UNAUTHENTICATED' } }, { status: 401 })
  }

  const body = await request.json()

  const apiRes = await fetch(`${process.env.API_URL}/api/admin/upload/session`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify(body),
  })

  const json = await apiRes.json()
  return Response.json(json, { status: apiRes.status })
}
