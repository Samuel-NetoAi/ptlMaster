import { LoginForm } from './LoginForm'

export const metadata = { title: 'Login — TV Sim Admin' }

export default function LoginPage() {
  return (
    <div className="min-h-screen bg-[#FBFBFA] flex items-center justify-center px-4">
      <div className="w-full max-w-sm">

        {/* Wordmark */}
        <div className="mb-8">
          <p className="text-[11px] font-mono uppercase tracking-[0.18em] text-[#ACACAC] mb-3">
            TV Sim Brasil
          </p>
          <h1 className="text-[28px] font-bold tracking-tight text-[#111111] leading-tight">
            Painel Admin
          </h1>
          <p className="mt-2 text-[14px] text-[#787774]">
            Acesso restrito a administradores.
          </p>
        </div>

        {/* Card */}
        <div className="bg-white border border-[#EAEAEA] rounded-xl p-6">
          <LoginForm />
        </div>

      </div>
    </div>
  )
}
