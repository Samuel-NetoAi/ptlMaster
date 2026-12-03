export type AdminRole = 'super_admin' | 'editor' | 'viewer'

export interface AdminUser {
  id: string
  name: string
  email: string
  is_admin: boolean
  admin_role: AdminRole | null
}

export interface TokenResponse {
  access_token: string
  refresh_token: string
  token_type: 'Bearer'
  expires_in: number
  expires_at: string
  user: AdminUser
}
