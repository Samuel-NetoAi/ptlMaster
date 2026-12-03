'use client'

import { useState, FormEvent } from 'react'
import { useRouter } from 'next/navigation'

export function LoginForm() {
  const router = useRouter()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)

  async function handleSubmit(e: FormEvent) {
    e.preventDefault()
    setError(null)
    setLoading(true)

    try {
      const res = await fetch('/api/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, password }),
      })

      if (res.ok) {
        router.push('/')
        router.refresh()
        return
      }

      const body = await res.json()
      const code = body?.error?.code

      if (code === 'SERVICE_UNAVAILABLE') {
        setError(body.error.message)
      } else if (code === 'FORBIDDEN') {
        setError(body.error.message ?? 'Acesso negado.')
      } else if (code === 'UNAUTHENTICATED') {
        setError('E-mail ou senha incorretos.')
      } else {
        setError('Erro inesperado. Tente novamente.')
      }
    } catch {
      setError('Falha de conexão. Verifique sua rede.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
      <div className="space-y-1.5">
        <label htmlFor="email" className="block text-[12px] font-medium uppercase tracking-[0.08em] text-[#787774]">
          E-mail
        </label>
        <input
          id="email"
          type="email"
          autoComplete="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="admin@example.test"
        />
      </div>

      <div className="space-y-1.5">
        <label htmlFor="password" className="block text-[12px] font-medium uppercase tracking-[0.08em] text-[#787774]">
          Senha
        </label>
        <input
          id="password"
          type="password"
          autoComplete="current-password"
          required
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          placeholder="••••••••"
        />
      </div>

      {error && (
        <p className="text-[13px] text-[#9F2F2D] bg-[#FDEBEC] border border-[#FDEBEC] rounded-md px-3 py-2">
          {error}
        </p>
      )}

      <button
        type="submit"
        disabled={loading}
        className="w-full bg-[#111111] hover:bg-[#333333] active:scale-[0.98] disabled:opacity-40 disabled:cursor-not-allowed text-white text-[13.5px] font-medium py-2.5 px-4 rounded-[5px] transition-all"
      >
        {loading ? 'Entrando…' : 'Entrar'}
      </button>
    </form>
  )
}
