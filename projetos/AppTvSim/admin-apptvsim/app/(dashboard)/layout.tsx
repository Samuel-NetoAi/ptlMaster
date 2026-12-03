import { redirect } from 'next/navigation'
import { AdminUserProvider } from '@/contexts/AdminUserContext'
import { ConfirmDialogProvider } from '@/components/ui/ConfirmDialog'
import { Sidebar } from '@/components/layout/Sidebar'
import { Header } from '@/components/layout/Header'
import { fetchAdminUser } from '@/lib/fetchAdminUser'

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const user = await fetchAdminUser()
  if (!user) redirect('/login')

  return (
    <AdminUserProvider initialUser={user}>
      <ConfirmDialogProvider>
        <div className="flex h-screen bg-[#FBFBFA] text-[#111111]">
          <Sidebar />
          <div className="flex flex-col flex-1 overflow-hidden">
            <Header />
            <main className="flex-1 overflow-y-auto p-8">
              {children}
            </main>
          </div>
        </div>
      </ConfirmDialogProvider>
    </AdminUserProvider>
  )
}
