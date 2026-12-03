'use client'

import { useState, type ReactNode } from 'react'
import type { AppUser, AdminUserItem } from '@/types/user'
import { UsersListClient } from './UsersListClient'
import { AdminsListClient } from './AdminsListClient'

type Tab = 'app' | 'admin'

export function UsersTabs({
  users,
  usersTotal,
  admins,
  searchSlot,
}: {
  users: AppUser[]
  usersTotal: number
  admins: AdminUserItem[]
  searchSlot: ReactNode
}) {
  const [tab, setTab] = useState<Tab>('app')

  return (
    <div className="space-y-4">
      <div className="flex gap-1 border-b border-[#EAEAEA]">
        <TabButton label={`Usuários do app (${usersTotal})`} active={tab === 'app'} onClick={() => setTab('app')} />
        <TabButton label={`Administradores (${admins.length})`} active={tab === 'admin'} onClick={() => setTab('admin')} />
      </div>

      {tab === 'app' && (
        <div className="space-y-4">
          {searchSlot}
          <UsersListClient users={users} />
        </div>
      )}

      {tab === 'admin' && <AdminsListClient admins={admins} />}
    </div>
  )
}

function TabButton({ label, active, onClick }: { label: string; active: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`px-3.5 py-2 text-[13px] font-medium border-b-2 -mb-px transition-colors ${
        active
          ? 'border-[#111111] text-[#111111]'
          : 'border-transparent text-[#787774] hover:text-[#111111]'
      }`}
    >
      {label}
    </button>
  )
}
