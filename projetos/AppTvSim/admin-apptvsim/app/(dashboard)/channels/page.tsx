import { ChannelThemeEditor } from './ChannelThemeEditor'

export default function ChannelsPage() {
  return (
    <div className="space-y-6">
      <div>
        <p className="mb-1 text-[11px] font-mono uppercase tracking-[0.14em] text-[#ACACAC]">
          Fase 7
        </p>
        <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">
          Aparência dos canais
        </h1>
        <p className="mt-0.5 max-w-3xl text-[13px] text-[#787774]">
          Use o layout da TV Sim Brasil, revise a paleta do canal e publique somente depois de conferir a prévia.
        </p>
      </div>

      <ChannelThemeEditor />
    </div>
  )
}
