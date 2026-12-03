import Link from 'next/link'

interface FlowStep {
  step: number
  title: string
  description: string
  href: string
  cta: string
}

const FLOW: FlowStep[] = [
  {
    step: 1,
    title: 'Organizar',
    description:
      'Ponto de partida de todo vídeo novo. Lista a biblioteca do provider de vídeo e deixa vincular cada item a um filme, série, documentário, minissérie, episódio ou short — seja criando um registro novo, seja religando um vídeo já organizado a um alvo diferente.',
    href: '/organize',
    cta: 'Ir pra Organizar',
  },
  {
    step: 2,
    title: 'Catálogo',
    description:
      'Depois de organizado, o conteúdo aparece aqui pra edição completa: metadados, capa, publicar/despublicar. Séries e minisséries também gerenciam temporadas e episódios nesta tela.',
    href: '/catalog',
    cta: 'Ir pro Catálogo',
  },
  {
    step: 3,
    title: 'Shorts',
    description:
      'Gestão própria, separada do Catálogo — vídeos curtos do feed têm campos e ações diferentes (ativar/desativar, ordem no feed).',
    href: '/shorts',
    cta: 'Ir pra Shorts',
  },
]

const OTHER_LINKS = [
  {
    title: 'Usuários',
    description: 'Contas do app (não confundir com contas do admin) — busca e detalhe.',
    href: '/users',
  },
  {
    title: 'Métricas',
    description: 'Números agregados de audiência e catálogo.',
    href: '/metrics',
  },
]

export default function DashboardPage() {
  return (
    <div className="space-y-8">
      <div>
        <p className="text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC] mb-1">
          Painel Admin
        </p>
        <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">TV Sim — como organizar conteúdo</h1>
        <p className="mt-0.5 text-[13px] text-[#787774]">
          Um vídeo passa por até 3 telas até virar conteúdo publicado no app. Segue a ordem:
        </p>
      </div>

      <div className="grid gap-4 md:grid-cols-3">
        {FLOW.map((item) => (
          <Link
            key={item.href}
            href={item.href}
            className="group flex flex-col rounded-lg border border-[#EAEAEA] bg-white p-5 hover:border-[#111111] transition-colors"
          >
            <span className="mb-3 flex h-7 w-7 items-center justify-center rounded-full bg-[#111111] text-[12px] font-semibold text-white">
              {item.step}
            </span>
            <h2 className="text-[15px] font-semibold text-[#111111]">{item.title}</h2>
            <p className="mt-1.5 flex-1 text-[12.5px] leading-5 text-[#787774]">{item.description}</p>
            <span className="mt-4 text-[12.5px] font-medium text-[#111111] group-hover:underline">
              {item.cta} →
            </span>
          </Link>
        ))}
      </div>

      <div>
        <h2 className="mb-3 text-[13px] font-semibold text-[#111111]">Outras telas</h2>
        <div className="grid gap-3 sm:grid-cols-2">
          {OTHER_LINKS.map((item) => (
            <Link
              key={item.href}
              href={item.href}
              className="flex items-center justify-between rounded-lg border border-[#EAEAEA] bg-white px-4 py-3 hover:border-[#111111] transition-colors"
            >
              <div>
                <p className="text-[13px] font-medium text-[#111111]">{item.title}</p>
                <p className="text-[12px] text-[#787774]">{item.description}</p>
              </div>
              <span className="text-[#ACACAC]">→</span>
            </Link>
          ))}
        </div>
      </div>
    </div>
  )
}
