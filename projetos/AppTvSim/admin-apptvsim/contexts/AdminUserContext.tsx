'use client'

import { createContext, useContext, ReactNode } from 'react'
import type { AdminUser } from '@/types/auth'

interface AdminUserContextValue {
  user: AdminUser
}

const AdminUserContext = createContext<AdminUserContextValue | null>(null)

export function AdminUserProvider({
  initialUser,
  children,
}: {
  initialUser: AdminUser
  children: ReactNode
}) {
  return (
    <AdminUserContext.Provider value={{ user: initialUser }}>
      {children}
    </AdminUserContext.Provider>
  )
}

export function useAdminUser(): AdminUserContextValue {
  const ctx = useContext(AdminUserContext)
  if (!ctx) throw new Error('useAdminUser deve ser usado dentro de AdminUserProvider')
  return ctx
}
