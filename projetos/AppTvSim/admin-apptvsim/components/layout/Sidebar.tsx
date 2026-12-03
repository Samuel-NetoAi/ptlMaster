'use client'

import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { useAdminUser } from '@/contexts/AdminUserContext'
import type { AdminRole } from '@/types/auth'

interface NavItem {
  label: string
  href: string
  minRole?: AdminRole
}

const NAV_ITEMS: NavItem[] = [
  { label: 'Dashboard',  href: '/' },
  { label: 'Catálogo',   href: '/catalog' },
  { label: 'Carrosséis', href: '/catalog/categories' },
  { label: 'Shorts',     href: '/shorts' },
  { label: 'Organizar',  href: '/organize' },
  { label: 'Aparência',  href: '/channels' },
  { label: 'Grade Ao Vivo', href: '/schedule' },
  { label: 'Usuários',   href: '/users', minRole: 'super_admin' },
  { label: 'Métricas',   href: '/metrics' },
]

export function Sidebar() {
  const { user } = useAdminUser()
  const pathname = usePathname()

  const visible = NAV_ITEMS.filter(
    (item) => !item.minRole || user.admin_role === 'super_admin',
  )

  return (
    <aside className="w-52 shrink-0 flex flex-col border-r border-[#EAEAEA] bg-white">
      {/* Logo */}
      <div className="px-5 py-5 border-b border-[#EAEAEA]">
        <span className="text-[13px] font-mono font-semibold tracking-widest uppercase text-[#111111]">
          TV Sim
        </span>
        <span className="ml-2 text-[11px] font-mono uppercase tracking-widest text-[#ACACAC]">
          Admin
        </span>
      </div>

      {/* Nav */}
      <nav className="flex-1 px-2 py-4 space-y-0.5">
        {visible.map((item) => {
          const active =
            pathname === item.href ||
            (item.href !== '/' && pathname.startsWith(item.href) &&
              !visible.some((other) => other.href !== item.href && other.href.startsWith(item.href + '/') && pathname.startsWith(other.href)))
          return (
            <Link
              key={item.href}
              href={item.href}
              className={`flex items-center px-3 py-2 rounded-md text-[13.5px] font-medium transition-colors ${
                active
                  ? 'bg-[#F0F0EE] text-[#111111]'
                  : 'text-[#787774] hover:bg-[#F7F6F3] hover:text-[#111111]'
              }`}
            >
              {item.label}
            </Link>
          )
        })}
      </nav>

      {/* User footer */}
      <div className="px-4 py-4 border-t border-[#EAEAEA]">
        <p className="text-[12px] font-medium text-[#111111] truncate">{user.name}</p>
        <p className="text-[11px] text-[#ACACAC] capitalize">
          {user.admin_role?.replace('_', ' ') ?? 'admin'}
        </p>
      </div>
    </aside>
  )
}
