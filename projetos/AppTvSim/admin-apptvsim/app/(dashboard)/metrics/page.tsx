import type { DashboardData, TopContentItem } from '@/types/dashboard'
import { adminFetch } from '@/lib/adminFetch'

async function fetchDashboard(): Promise<DashboardData | null> {
  const body = await adminFetch<{ data: DashboardData } | null>('/dashboard', null)
  return body?.data ?? null
}

function StatCard({ label, value, sub }: { label: string; value: string | number; sub?: string }) {
  return (
    <div className="bg-white border border-[#EAEAEA] rounded-lg px-5 py-4">
      <p className="text-[11px] font-semibold uppercase tracking-[0.1em] text-[#ACACAC]">{label}</p>
      <p className="mt-1.5 text-[26px] font-bold tracking-tight text-[#111111]">{value}</p>
      {sub && <p className="mt-0.5 text-[12px] text-[#ACACAC]">{sub}</p>}
    </div>
  )
}

function TopTable({ title, items }: { title: string; items: TopContentItem[] }) {
  if (!items?.length) return null
  return (
    <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white">
      <div className="px-4 py-3 border-b border-[#EAEAEA] bg-[#FAFAF8]">
        <h3 className="text-[12px] font-semibold uppercase tracking-[0.08em] text-[#787774]">{title}</h3>
      </div>
      <table className="w-full text-[13px]">
        <thead>
          <tr className="border-b border-[#EAEAEA]">
            <th className="px-4 py-2 text-left text-[11px] font-semibold uppercase tracking-[0.06em] text-[#ACACAC] w-8">#</th>
            <th className="px-4 py-2 text-left text-[11px] font-semibold uppercase tracking-[0.06em] text-[#ACACAC]">Título</th>
            <th className="px-4 py-2 text-right text-[11px] font-semibold uppercase tracking-[0.06em] text-[#ACACAC]">Views</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-[#EAEAEA]">
          {items.map((item, i) => (
            <tr key={i} className="hover:bg-[#FAFAF8] transition-colors">
              <td className="px-4 py-2.5 text-[#ACACAC] font-mono text-[12px]">{i + 1}</td>
              <td className="px-4 py-2.5 text-[#111111] font-medium">{item.title}</td>
              <td className="px-4 py-2.5 text-right text-[#787774]">{item.views ?? item.score ?? '—'}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

function MiniChart({ title, points }: { title: string; points: { date: string; count: number }[] }) {
  const max = Math.max(...points.map((p) => p.count), 1)
  const recent = points.slice(-14)

  return (
    <div className="bg-white border border-[#EAEAEA] rounded-lg p-5">
      <h3 className="text-[12px] font-semibold uppercase tracking-[0.08em] text-[#787774] mb-4">{title}</h3>
      <div className="flex items-end gap-[3px] h-14">
        {recent.map((p) => (
          <div
            key={p.date}
            className="flex-1 bg-[#111111] rounded-t transition-all"
            style={{ height: `${(p.count / max) * 100}%`, minHeight: p.count > 0 ? '2px' : '0', opacity: 0.12 + (p.count / max) * 0.88 }}
            title={`${p.date}: ${p.count}`}
          />
        ))}
      </div>
      <div className="mt-2 flex justify-between text-[11px] text-[#ACACAC]">
        <span>{recent[0]?.date?.slice(5)}</span>
        <span>{recent[recent.length - 1]?.date?.slice(5)}</span>
      </div>
      <p className="mt-1 text-[11px] text-[#ACACAC]">
        Total (14 dias): {recent.reduce((s, p) => s + p.count, 0).toLocaleString('pt-BR')}
      </p>
    </div>
  )
}

function fmtMinutes(min: number): string {
  if (min < 60) return `${min}min`
  const h = Math.floor(min / 60)
  const m = min % 60
  return `${h}h${m > 0 ? ` ${m}min` : ''}`
}

export default async function MetricsPage() {
  const data = await fetchDashboard()

  if (!data) {
    return (
      <div className="space-y-3">
        <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">Métricas</h1>
        <p className="text-[13px] text-[#9F2F2D] bg-[#FDEBEC] border border-[#FDEBEC] rounded-md px-4 py-3">
          Não foi possível carregar as métricas. Verifique a conexão com a API.
        </p>
      </div>
    )
  }

  return (
    <div className="space-y-10 max-w-5xl">

      {/* Page header */}
      <div>
        <p className="text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC] mb-1">Visão geral</p>
        <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">Métricas</h1>
      </div>

      {/* Usuários — ausente (null) para quem não é super_admin: métrica global,
          não faz sentido particionar por canal (ver AdminDashboardController). */}
      {data.users && (
        <section>
          <h2 className="mb-3 text-[11px] font-semibold uppercase tracking-[0.1em] text-[#ACACAC]">Usuários</h2>
          <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
            <StatCard label="Total" value={data.users.total.toLocaleString('pt-BR')} />
            <StatCard label="DAU" value={data.users.dau.toLocaleString('pt-BR')} sub="ativos hoje" />
            <StatCard label="MAU" value={data.users.mau.toLocaleString('pt-BR')} sub="últimos 30 dias" />
            <StatCard label="Novos (7d)" value={data.users.new_last_7d.toLocaleString('pt-BR')} />
            <StatCard label="Novos (30d)" value={data.users.new_last_30d.toLocaleString('pt-BR')} />
          </div>
        </section>
      )}

      {/* Conteúdo */}
      <section>
        <h2 className="mb-3 text-[11px] font-semibold uppercase tracking-[0.1em] text-[#ACACAC]">Conteúdo</h2>
        <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
          <StatCard label="Minutos assistidos" value={fmtMinutes(data.content.total_minutes_watched)} sub="total acumulado" />
          <StatCard label="Visualizações" value={data.content.total_views.toLocaleString('pt-BR')} />
          <StatCard label="Publicados" value={data.content.total_published.toLocaleString('pt-BR')} />
        </div>
      </section>

      {/* Rankings */}
      <section>
        <h2 className="mb-3 text-[11px] font-semibold uppercase tracking-[0.1em] text-[#ACACAC]">Rankings</h2>
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          <TopTable title="Top 10 por visualizações" items={data.top_content ?? []} />
          <TopTable title="Trending agora" items={data.trending ?? []} />
        </div>
      </section>

      {/* Charts */}
      <section>
        <h2 className="mb-3 text-[11px] font-semibold uppercase tracking-[0.1em] text-[#ACACAC]">Últimos 30 dias</h2>
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          {data.registrations_chart && <MiniChart title="Novos cadastros" points={data.registrations_chart} />}
          <MiniChart title="Visualizações diárias" points={data.views_chart ?? []} />
        </div>
      </section>

    </div>
  )
}
