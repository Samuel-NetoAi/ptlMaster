export interface AppUser {
  id: string
  name: string
  email: string
  avatar_url: string | null
  is_banned: boolean
  banned_at: string | null
  banned_reason: string | null
  created_at: string | null
}

export interface AdminUserItem {
  id: string
  name: string
  email: string
  avatar_url: string | null
  admin_role: string | null
  is_banned: boolean
  created_at: string | null
}

export interface UserListResponse {
  data: AppUser[]
  meta: {
    total: number
    per_page: number
    current_page: number
    last_page: number
  }
}

export interface AdminUserListResponse {
  data: AdminUserItem[]
}
