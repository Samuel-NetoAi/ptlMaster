'use client'

import { useEffect, useMemo, useState, type CSSProperties, type FormEvent } from 'react'
import { useAdminUser } from '@/contexts/AdminUserContext'
import { useConfirm } from '@/components/ui/ConfirmDialog'
import { Field } from '@/components/ui/Field'
import { useCanais } from '@/lib/useCanais'
import type {
  Canal,
  ChannelThemeBase,
  ChannelThemeTokens,
  ChannelThemeVersion,
  ChannelThemeWorkspace,
  ChannelThemeWorkspaceResponse,
} from '@/types/canal'

const TOKEN_LABELS: Array<[keyof ChannelThemeTokens, string]> = [
  ['primary', 'Principal'],
  ['secondary', 'Secundária'],
  ['background', 'Fundo'],
  ['surface', 'Superfície'],
  ['text_primary', 'Texto principal'],
  ['text_secondary', 'Texto secundário'],
  ['border', 'Borda'],
  ['on_primary', 'Sobre a principal'],
  ['indicator', 'Indicador'],
]

const HEX_PATTERN = /^#[0-9A-Fa-f]{6}$/

function relativeLuminance(hex: string): number {
  if (!HEX_PATTERN.test(hex)) return 0
  const channels = [1, 3, 5].map((index) => {
    const value = Number.parseInt(hex.slice(index, index + 2), 16) / 255
    return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  })
  return (0.2126 * channels[0]) + (0.7152 * channels[1]) + (0.0722 * channels[2])
}

function contrastRatio(first: string, second: string): number {
  const a = relativeLuminance(first)
  const b = relativeLuminance(second)
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}

function logoForWeb(canal: Canal): string | null {
  const candidate = canal.header_logo_url || canal.logo_url
  return candidate && (candidate.startsWith('http://') || candidate.startsWith('https://') || candidate.startsWith('/'))
    ? candidate
    : null
}

function errorMessage(payload: unknown): string {
  if (!payload || typeof payload !== 'object') return 'Não foi possível concluir a operação.'
  const error = (payload as { error?: { message?: string; details?: Record<string, string[]> } }).error
  const firstDetail = error?.details ? Object.values(error.details).flat()[0] : null
  return firstDetail || error?.message || 'Não foi possível concluir a operação.'
}

export function ChannelThemeEditor() {
  const { user } = useAdminUser()
  const confirmDialog = useConfirm()
  const { canais, loading: loadingCanais, error: canaisError, reload } = useCanais()
  const [selectedId, setSelectedId] = useState('')
  const [workspace, setWorkspace] = useState<ChannelThemeWorkspace | null>(null)
  const [workingTheme, setWorkingTheme] = useState<ChannelThemeBase | null>(null)
  const [loading, setLoading] = useState(false)
  const [saving, setSaving] = useState(false)
  const [dirty, setDirty] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [showNewChannel, setShowNewChannel] = useState(false)
  const [creatingChannel, setCreatingChannel] = useState(false)
  const [logoFile, setLogoFile] = useState<File | null>(null)
  const [togglingFeatured, setTogglingFeatured] = useState(false)
  const canEdit = user.admin_role === 'super_admin' || user.admin_role === 'editor'
  const isSuperAdmin = user.admin_role === 'super_admin'

  useEffect(() => {
    if (!selectedId && canais.length > 0) setSelectedId(canais[0].id)
  }, [canais, selectedId])

  useEffect(() => {
    if (!selectedId) return
    const controller = new AbortController()
    setLoading(true)
    setError(null)
    setMessage(null)

    fetch(`/api/admin/canais/${selectedId}/theme`, { cache: 'no-store', signal: controller.signal })
      .then(async (response) => {
        const body = await response.json()
        if (!response.ok) throw new Error(errorMessage(body))
        const next = (body as ChannelThemeWorkspaceResponse).data
        setWorkspace(next)
        setWorkingTheme(next.draft || next.published || next.template)
        setDirty(false)
      })
      .catch((reason: unknown) => {
        if (!controller.signal.aborted) setError(reason instanceof Error ? reason.message : 'Não foi possível carregar o tema.')
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false)
      })

    return () => controller.abort()
  }, [selectedId])

  const selectedCanal = workspace?.canal || canais.find((canal) => canal.id === selectedId) || null
  const contrastChecks = useMemo(() => {
    if (!workingTheme) return []
    const { tokens } = workingTheme
    return [
      ['Marca/fundo', contrastRatio(tokens.primary, tokens.background), 3],
      ['Texto/fundo', contrastRatio(tokens.text_primary, tokens.background), 4.5],
      ['Texto secundário/fundo', contrastRatio(tokens.text_secondary, tokens.background), 3],
      ['Texto/botão', contrastRatio(tokens.on_primary, tokens.primary), 4.5],
    ] as Array<[string, number, number]>
  }, [workingTheme])
  const validHex = workingTheme
    ? Object.values(workingTheme.tokens).every((value) => HEX_PATTERN.test(value))
    : false
  const safeContrast = contrastChecks.every(([, ratio, minimum]) => ratio >= minimum)

  function updateToken(token: keyof ChannelThemeTokens, value: string) {
    if (!workingTheme) return
    setWorkingTheme({
      ...workingTheme,
      source: 'manual',
      tokens: { ...workingTheme.tokens, [token]: value.toUpperCase() },
    })
    setDirty(true)
    setMessage(null)
  }

  async function request(path: string, init: RequestInit): Promise<ChannelThemeVersion> {
    setSaving(true)
    setError(null)
    setMessage(null)
    try {
      const response = await fetch(path, {
        ...init,
        headers: { 'Content-Type': 'application/json' },
      })
      const body = await response.json()
      if (!response.ok) throw new Error(errorMessage(body))
      return body.data as ChannelThemeVersion
    } finally {
      setSaving(false)
    }
  }

  async function createTemplateDraft() {
    if (!selectedId) return
    if (workspace?.draft) {
      const confirmed = await confirmDialog('Substituir os ajustes atuais pelo template da TV Sim Brasil?')
      if (!confirmed) return
    }
    try {
      const draft = await request(`/api/admin/canais/${selectedId}/theme/draft/template`, {
        method: 'POST',
        body: JSON.stringify({}),
      })
      setWorkspace((current) => current ? { ...current, draft } : current)
      setWorkingTheme(draft)
      setDirty(false)
      setMessage(`Rascunho v${draft.version} gerado a partir da TV Sim Brasil.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível gerar o rascunho.')
    }
  }

  async function saveDraft() {
    if (!selectedId || !workingTheme || !validHex || !safeContrast) return
    try {
      const draft = await request(`/api/admin/canais/${selectedId}/theme/draft`, {
        method: 'PUT',
        body: JSON.stringify({
          version: workspace?.draft?.version,
          source: 'manual',
          representative_color: workingTheme.representative_color,
          tokens: workingTheme.tokens,
          layout: workingTheme.layout,
        }),
      })
      setWorkspace((current) => current ? { ...current, draft } : current)
      setWorkingTheme(draft)
      setDirty(false)
      setMessage(`Rascunho v${draft.version} salvo.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível salvar o rascunho.')
    }
  }

  async function publish() {
    const draft = workspace?.draft
    if (!selectedId || !draft || dirty) return
    try {
      const published = await request(`/api/admin/canais/${selectedId}/theme/publish`, {
        method: 'POST',
        body: JSON.stringify({ version: draft.version }),
      })
      setWorkspace((current) => current ? { ...current, draft: null, published } : current)
      setWorkingTheme(published)
      setMessage(`Tema v${published.version} publicado.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível publicar o tema.')
    }
  }

  async function createChannel(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = new FormData(event.currentTarget)
    setCreatingChannel(true)
    setError(null)
    try {
      const response = await fetch('/api/admin/canais', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          name: form.get('name'),
          slug: form.get('slug'),
          color: form.get('color'),
          tagline: form.get('tagline') || null,
          visibility: form.get('visibility'),
          display_order: Number(form.get('display_order') || 0),
        }),
      })
      const body = await response.json()
      if (!response.ok) throw new Error(errorMessage(body))
      const canal = body.data as Canal
      await reload()
      setSelectedId(canal.id)
      setShowNewChannel(false)
      setMessage(`Canal ${canal.name} criado. Envie a logo para gerar a paleta.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível criar o canal.')
    } finally {
      setCreatingChannel(false)
    }
  }

  async function toggleFeatured() {
    if (!selectedId || !selectedCanal) return
    const next = !selectedCanal.featured_in_launcher
    setTogglingFeatured(true)
    setError(null)
    setMessage(null)
    try {
      const response = await fetch(`/api/admin/canais/${selectedId}/featured`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ featured_in_launcher: next }),
      })
      const body = await response.json()
      if (!response.ok) throw new Error(errorMessage(body))
      const canal = body.data as Canal
      await reload()
      setWorkspace((current) => current ? { ...current, canal } : current)
      setMessage(next ? `${canal.name} agora aparece no launcher do app.` : `${canal.name} saiu do launcher do app.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível atualizar o destaque do canal.')
    } finally {
      setTogglingFeatured(false)
    }
  }

  async function uploadLogo() {
    if (!selectedId || !logoFile) return
    setSaving(true)
    setError(null)
    setMessage(null)
    try {
      const form = new FormData()
      form.set('image', logoFile)
      const response = await fetch(`/api/admin/canais/${selectedId}/logo`, {
        method: 'POST',
        body: form,
      })
      const body = await response.json()
      if (!response.ok) throw new Error(errorMessage(body))
      const result = body.data as { canal: Canal; draft: ChannelThemeVersion }
      setWorkspace((current) => current ? { ...current, canal: result.canal, draft: result.draft } : current)
      setWorkingTheme(result.draft)
      setLogoFile(null)
      setDirty(false)
      await reload()
      setMessage(`Logo processada. Paleta da versão ${result.draft.version} pronta para revisão.`)
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : 'Não foi possível processar a logo.')
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="space-y-5">
      <div className="rounded-lg border border-[#EAEAEA] bg-white p-4">
        <div className="flex flex-wrap items-end justify-between gap-3">
          <div className="w-full max-w-md">
            <label htmlFor="channel-theme-canal" className="mb-1.5 block text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">
              Canal
            </label>
            <select
              id="channel-theme-canal"
              value={selectedId}
              onChange={(event) => setSelectedId(event.target.value)}
              disabled={loadingCanais || saving}
            >
              {canais.map((canal) => (
                <option key={canal.id} value={canal.id}>
                  {canal.name}{canal.theme_version ? ` · tema v${canal.theme_version}` : ' · sem tema publicado'}
                </option>
              ))}
            </select>
          </div>
          <div className="flex items-end gap-3">
            {isSuperAdmin && selectedCanal && (
              <label className="flex items-center gap-2 text-[13px] font-medium text-[#111111]">
                <input
                  type="checkbox"
                  checked={selectedCanal.featured_in_launcher}
                  disabled={togglingFeatured || (!selectedCanal.featured_in_launcher && !selectedCanal.theme_version)}
                  onChange={toggleFeatured}
                />
                Em destaque no launcher
              </label>
            )}
            {user.admin_role === 'super_admin' && (
              <button
                type="button"
                onClick={() => setShowNewChannel((visible) => !visible)}
                className="rounded-[5px] bg-[#111111] px-3.5 py-2 text-[13px] font-medium text-white hover:bg-[#333333]"
              >
                {showNewChannel ? 'Cancelar cadastro' : 'Novo canal'}
              </button>
            )}
          </div>
        </div>
        {isSuperAdmin && selectedCanal && !selectedCanal.featured_in_launcher && !selectedCanal.theme_version && (
          <p className="mt-2 text-[12px] text-[#787774]">Publique um tema antes de colocar este canal em destaque.</p>
        )}
        {(canaisError || (canais.length === 0 && !loadingCanais)) && (
          <p className="mt-2 text-[12px] text-[#9F2F2D]">{canaisError || 'Nenhum canal disponível.'}</p>
        )}
      </div>

      {showNewChannel && (
        <form onSubmit={createChannel} className="rounded-lg border border-[#EAEAEA] bg-white p-5">
          <div className="mb-4">
            <h2 className="text-[16px] font-semibold text-[#111111]">Cadastrar novo canal</h2>
            <p className="mt-0.5 text-[12.5px] text-[#787774]">Depois do cadastro, envie a logo para gerar a primeira paleta automaticamente.</p>
          </div>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <Field label="Nome">
              <input name="name" type="text" required maxLength={120} placeholder="Canal Exemplo" />
            </Field>
            <Field label="Slug">
              <input name="slug" type="text" required pattern="[a-z0-9]+(?:-[a-z0-9]+)*" placeholder="canal-exemplo" />
            </Field>
            <Field label="Cor de fallback">
              <input name="color" type="text" required pattern="#[0-9A-Fa-f]{6}" defaultValue="#17C984" className="font-mono uppercase" />
            </Field>
            <Field label="Tagline" className="sm:col-span-2">
              <input name="tagline" type="text" maxLength={160} placeholder="Descrição curta do canal" />
            </Field>
            <Field label="Ordem">
              <input name="display_order" type="number" min={0} defaultValue={10} />
            </Field>
            <Field label="Visibilidade">
              <select name="visibility" defaultValue="public">
                <option value="public">Público</option>
                <option value="private">Privado</option>
              </select>
            </Field>
          </div>
          <button type="submit" disabled={creatingChannel} className="mt-4 rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white disabled:opacity-40">
            {creatingChannel ? 'Cadastrando…' : 'Cadastrar canal'}
          </button>
        </form>
      )}

      {loading && <div className="rounded-lg border border-[#EAEAEA] bg-white p-10 text-center text-[13px] text-[#ACACAC]">Carregando aparência…</div>}

      {!loading && workingTheme && selectedCanal && (
        <div className="grid items-start gap-5 xl:grid-cols-[minmax(0,1fr)_390px]">
          <section className="space-y-5 rounded-lg border border-[#EAEAEA] bg-white p-5">
            <div className="flex flex-wrap items-start justify-between gap-3 border-b border-[#EAEAEA] pb-4">
              <div>
                <h2 className="text-[16px] font-semibold text-[#111111]">Paleta de {selectedCanal.name}</h2>
                <p className="mt-0.5 text-[12.5px] text-[#787774]">
                  Template estrutural fixo: TV Sim Brasil · esquema {workingTheme.layout.schema_version}
                </p>
              </div>
              <div className="flex gap-2 text-[11px]">
                {workspace?.draft && <span className="rounded-full bg-[#FBF3DB] px-2.5 py-1 text-[#956400]">Rascunho v{workspace.draft.version}</span>}
                {workspace?.published && <span className="rounded-full bg-[#EDF3EC] px-2.5 py-1 text-[#346538]">Publicado v{workspace.published.version}</span>}
              </div>
            </div>

            <div className="grid gap-x-5 gap-y-4 sm:grid-cols-2">
              {TOKEN_LABELS.map(([token, label]) => {
                const value = workingTheme.tokens[token]
                return (
                  <label key={token} className="block">
                    <span className="mb-1.5 block text-[11px] font-semibold uppercase tracking-[0.06em] text-[#787774]">{label}</span>
                    <span className="flex items-center gap-2">
                      <input
                        type="color"
                        value={HEX_PATTERN.test(value) ? value : '#000000'}
                        onChange={(event) => updateToken(token, event.target.value)}
                        disabled={!canEdit || saving}
                        className="h-9 w-11 cursor-pointer rounded border border-[#EAEAEA] bg-white p-1 disabled:cursor-not-allowed"
                      />
                      <input
                        type="text"
                        value={value}
                        onChange={(event) => updateToken(token, event.target.value)}
                        disabled={!canEdit || saving}
                        aria-invalid={!HEX_PATTERN.test(value)}
                        className="font-mono uppercase"
                      />
                    </span>
                  </label>
                )
              })}
            </div>

            <div className="rounded-md border border-dashed border-[#D8D8D4] p-4">
              <p className="text-[12px] font-semibold text-[#111111]">Logo e geração automática</p>
              <p className="mt-0.5 text-[11.5px] text-[#787774]">PNG, JPEG ou WebP de até 5 MB. O upload extrai a cor representativa e cria um rascunho para revisão.</p>
              <div className="mt-3 flex flex-wrap items-center gap-2">
                <input
                  type="file"
                  accept="image/png,image/jpeg,image/webp"
                  onChange={(event) => setLogoFile(event.target.files?.[0] || null)}
                  disabled={!canEdit || saving}
                  className="max-w-sm text-[12px] text-[#787774] file:mr-3 file:rounded file:border-0 file:bg-[#F0F0EE] file:px-3 file:py-1.5 file:text-[12px] file:font-medium"
                />
                <button
                  type="button"
                  onClick={uploadLogo}
                  disabled={!canEdit || saving || !logoFile}
                  className="rounded-[5px] border border-[#111111] px-3.5 py-2 text-[12px] font-medium text-[#111111] disabled:opacity-40"
                >
                  Enviar logo e gerar paleta
                </button>
              </div>
            </div>

            <div className="rounded-md bg-[#FAFAF8] p-3">
              <p className="mb-2 text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Contraste antes de publicar</p>
              <div className="grid gap-2 sm:grid-cols-2">
                {contrastChecks.map(([label, ratio, minimum]) => {
                  const passes = ratio >= minimum
                  return (
                    <div key={label} className="flex items-center justify-between text-[12px]">
                      <span className="text-[#787774]">{label}</span>
                      <span className={passes ? 'text-[#346538]' : 'text-[#9F2F2D]'}>
                        {ratio.toFixed(2)}:1 {passes ? '✓' : `(mín. ${minimum}:1)`}
                      </span>
                    </div>
                  )
                })}
              </div>
            </div>

            {error && <p role="alert" className="rounded-md bg-[#FDEBEC] px-3 py-2 text-[12.5px] text-[#9F2F2D]">{error}</p>}
            {message && <p className="rounded-md bg-[#EDF3EC] px-3 py-2 text-[12.5px] text-[#346538]">{message}</p>}
            {!canEdit && <p className="text-[12px] text-[#787774]">Seu perfil é somente leitura. A prévia continua disponível.</p>}

            <div className="flex flex-wrap gap-2 border-t border-[#EAEAEA] pt-4">
              <button
                type="button"
                onClick={createTemplateDraft}
                disabled={!canEdit || saving}
                className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-2 text-[13px] font-medium text-[#111111] hover:bg-[#F7F6F3] disabled:cursor-not-allowed disabled:opacity-40"
              >
                Gerar base TV Sim
              </button>
              <button
                type="button"
                onClick={saveDraft}
                disabled={!canEdit || saving || !validHex || !safeContrast || (!dirty && Boolean(workspace?.draft))}
                className="rounded-[5px] border border-[#111111] px-3.5 py-2 text-[13px] font-medium text-[#111111] hover:bg-[#F0F0EE] disabled:cursor-not-allowed disabled:opacity-40"
              >
                Salvar rascunho
              </button>
              <button
                type="button"
                onClick={publish}
                disabled={!canEdit || saving || !workspace?.draft || dirty}
                title={dirty ? 'Salve os ajustes antes de publicar.' : undefined}
                className="rounded-[5px] bg-[#111111] px-3.5 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:cursor-not-allowed disabled:opacity-40"
              >
                Publicar tema
              </button>
            </div>
          </section>

          <ChannelPreview canal={selectedCanal} theme={workingTheme} />
        </div>
      )}

      {!loading && error && !workingTheme && (
        <p role="alert" className="rounded-lg border border-[#F5C6C7] bg-[#FDEBEC] p-4 text-[13px] text-[#9F2F2D]">{error}</p>
      )}
    </div>
  )
}

function ChannelPreview({ canal, theme }: { canal: Canal; theme: ChannelThemeBase }) {
  const tokens = theme.tokens
  const logo = logoForWeb(canal)
  const style = {
    '--preview-primary': tokens.primary,
    '--preview-secondary': tokens.secondary,
    '--preview-bg': tokens.background,
    '--preview-surface': tokens.surface,
    '--preview-text': tokens.text_primary,
    '--preview-muted': tokens.text_secondary,
    '--preview-border': tokens.border,
    '--preview-on-primary': tokens.on_primary,
  } as CSSProperties

  return (
    <aside className="xl:sticky xl:top-6">
      <p className="mb-2 text-[11px] font-semibold uppercase tracking-[0.08em] text-[#787774]">Prévia do esqueleto TV Sim</p>
      <div
        style={style}
        className="mx-auto h-[680px] w-[360px] max-w-full overflow-hidden rounded-[28px] border-[7px] border-[#191919] bg-[var(--preview-bg)] text-[var(--preview-text)] shadow-xl"
      >
        <div className="flex h-full flex-col">
          <div className="flex items-center justify-between border-b border-[var(--preview-border)] px-4 py-4">
            <div className="flex h-7 max-w-[190px] items-center">
              {logo ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={logo} alt={canal.name} className="max-h-7 max-w-full object-contain object-left" />
              ) : (
                <span className="text-[17px] font-black tracking-tight">{canal.name.toUpperCase()}</span>
              )}
            </div>
            <div className="flex items-center gap-3">
              <span className="grid grid-cols-2 gap-1" aria-hidden="true">
                {[0, 1, 2, 3].map((item) => <i key={item} className="block h-2 w-2 rounded-sm border border-[var(--preview-muted)]" />)}
              </span>
              <span className="grid h-8 w-8 place-items-center rounded-full border border-[var(--preview-border)] bg-[var(--preview-surface)] text-[11px]">A</span>
            </div>
          </div>

          <div className="flex gap-6 overflow-hidden px-3 pt-4 text-[12px] font-semibold whitespace-nowrap">
            <span className="border-b-2 border-[var(--preview-primary)] pb-2">Sugestões para Você</span>
            <span className="pb-2 text-[var(--preview-muted)]">Séries de Comédia</span>
            <span className="pb-2 text-[var(--preview-muted)]">Filmes</span>
          </div>

          <div className="mx-3 mt-3 flex h-[285px] flex-col justify-end overflow-hidden rounded-[22px] border border-[var(--preview-border)] bg-[linear-gradient(145deg,var(--preview-surface),var(--preview-primary))] p-4">
            <span className="mb-auto w-max rounded-full bg-[var(--preview-primary)] px-2.5 py-1 text-[9px] font-bold text-[var(--preview-on-primary)]">ORIGINAL</span>
            <h3 className="text-[25px] font-black leading-tight">Destaque do canal</h3>
            <p className="mt-1 text-[11px] text-[var(--preview-muted)]">Série original · 2026 · 8 episódios</p>
            <div className="mt-3 flex items-center gap-2">
              <span className="rounded-full bg-[var(--preview-primary)] px-4 py-2 text-[11px] font-bold text-[var(--preview-on-primary)]">▶ Assistir</span>
              <span className="grid h-8 w-8 place-items-center rounded-full bg-black/25 text-lg">＋</span>
            </div>
          </div>

          <div className="px-3 pt-4">
            <h4 className="text-[15px] font-bold">Exclusivos da TV Sim</h4>
            <div className="mt-2 flex gap-2 overflow-hidden">
              {[0, 1, 2].map((item) => (
                <div key={item} className="h-[105px] min-w-[145px] rounded-xl border border-[var(--preview-border)] bg-[linear-gradient(135deg,var(--preview-surface),var(--preview-secondary))]" />
              ))}
            </div>
          </div>

          <div className="mt-auto mx-2 mb-2 grid grid-cols-5 rounded-full border border-[var(--preview-border)] bg-[var(--preview-surface)] px-1 py-2 text-center text-[8px] text-[var(--preview-muted)]">
            {['⌂|Início', '◉|Ao vivo', '◈|Explorar', '⌕|Buscar', '▣|Biblioteca'].map((item, index) => {
              const [icon, label] = item.split('|')
              return (
                <div key={label} className={index === 0 ? 'text-[var(--preview-primary)]' : ''}>
                  <span className={`mx-auto mb-0.5 grid h-5 w-8 place-items-center rounded-full text-[14px] ${index === 0 ? 'bg-[color-mix(in_srgb,var(--preview-primary)_16%,transparent)]' : ''}`}>{icon}</span>
                  {label}
                </div>
              )
            })}
          </div>
        </div>
      </div>
    </aside>
  )
}
