import { OrganizePageClient } from './OrganizePageClient'

export default function OrganizePage() {
  return (
    <div className="space-y-6">
      <div>
        <p className="text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC] mb-1">Passo 1</p>
        <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">Organizar vídeos</h1>
        <p className="mt-1 text-[13px] text-[#787774]">
          Vídeos já enviados ao provider — escolha o que cada um é (filme, documentário, minissérie,
          short) e vincule ao catálogo. Nenhum upload acontece aqui.
        </p>
      </div>

      <OrganizePageClient />
    </div>
  )
}
