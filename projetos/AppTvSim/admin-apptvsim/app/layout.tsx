import type { Metadata } from 'next'
import './globals.css'

export const metadata: Metadata = {
  title: 'TV Sim Admin',
  description: 'Painel administrativo TV Sim Brasil',
}

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="pt-BR" className="h-full antialiased">
      <body className="min-h-full">{children}</body>
    </html>
  )
}
