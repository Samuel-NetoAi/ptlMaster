import { cookies } from 'next/headers'

export async function POST() {
  const cookieStore = await cookies()
  const accessToken = cookieStore.get('admin_access_token')?.value

  if (accessToken) {
    await fetch(`${process.env.API_URL}/api/admin/auth/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${accessToken}` },
    }).catch(() => {})
  }

  cookieStore.delete('admin_access_token')
  cookieStore.delete('admin_refresh_token')

  return new Response(null, { status: 204 })
}
