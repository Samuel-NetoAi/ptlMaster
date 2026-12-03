'use client'

import { useCallback, useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import { VideoPreviewButton } from '@/components/catalog/VideoPreviewButton'
import { Field } from '@/components/ui/Field'
import { useCanais } from '@/lib/useCanais'
import type { VideoLibraryItem, VideoLibraryMeta, VideoLibraryResponse } from '@/types/video-library'
import type { ContentItem, ContentListResponse } from '@/types/content'
import type { ShortItem, ShortListResponse } from '@/types/short'

type ContentType = 'movie' | 'series' | 'doc' | 'miniseries' | 'short'

interface EpisodeSearchItem {
  id: string
  title: string
  video_ref: string | null
  series_title: string | null
  season_number: number
  number: number
}

interface EpisodeSearchResponse {
  data: EpisodeSearchItem[]
}

const TYPE_LABEL: Record<ContentType, string> = {
  movie: 'Filme',
  doc: 'Documentário',
  miniseries: 'Minissérie',
  series: 'Série',
  short: 'Short',
}

const STATUS_STYLE: Record<VideoLibraryItem['status'], { label: string; className: string }> = {
  queued: { label: 'Na fila', className: 'bg-[#E1F3FE] text-[#1F6C9F]' },
  processing: { label: 'Processando', className: 'bg-[#FBF3DB] text-[#956400]' },
  ready: { label: 'Pronto', className: 'bg-[#EDF3EC] text-[#346538]' },
  error: { label: 'Erro', className: 'bg-[#FDEBEC] text-[#9F2F2D]' },
}

function formatLink(link: { title: string; context: string }): string {
  return `${link.title} (${link.context})`
}

function formatDuration(seconds: number | null): string {
  if (!seconds) return '—'
  const m = Math.floor(seconds / 60)
  const s = Math.round(seconds % 60)
  return `${m}:${String(s).padStart(2, '0')}`
}

export function OrganizePageClient() {
  const [items, setItems] = useState<VideoLibraryItem[]>([])
  const [meta, setMeta] = useState<VideoLibraryMeta | null>(null)
  const [search, setSearch] = useState('')
  const [page, setPage] = useState(1)
  const [loading, setLoading] = useState(false)
  const [unavailable, setUnavailable] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [organizingId, setOrganizingId] = useState<string | null>(null)

  const load = useCallback(async (search: string, page: number) => {
    setLoading(true)
    setError(null)
    setUnavailable(false)

    try {
      const qs = new URLSearchParams({ page: String(page), per_page: '20' })
      if (search.trim()) qs.set('search', search.trim())

      const res = await fetch(`/api/admin/videos?${qs.toString()}`, { cache: 'no-store' })

      if (res.status === 501) {
        setUnavailable(true)
        setItems([])
        setMeta(null)
        return
      }
      if (!res.ok) throw new Error(`Erro ${res.status}`)

      const json: VideoLibraryResponse = await res.json()
      setItems(json.data)
      setMeta(json.meta)
    } catch {
      setError('Não foi possível carregar a biblioteca de vídeos.')
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    const t = setTimeout(() => load(search, page), 300)
    return () => clearTimeout(t)
  }, [search, page, load])

  function handleSearch(value: string) {
    setSearch(value)
    setPage(1)
  }

  function handleOrganized() {
    setOrganizingId(null)
    load(search, page)
  }

  if (unavailable) {
    return (
      <div className="rounded-lg border border-[#FBF3DB] bg-[#FBF3DB]/40 px-4 py-6 text-[13px] text-[#956400]">
        Organização de vídeos não disponível — confirme que o backend está configurado com
        <code className="mx-1">VIDEO_PROVIDER=player_tvsim</code>.
      </div>
    )
  }

  return (
    <div className="space-y-4">
      <input
        value={search}
        onChange={(e) => handleSearch(e.target.value)}
        placeholder="Buscar por título…"
        className="max-w-sm"
      />

      {error && <p className="text-[13px] text-[#9F2F2D]">{error}</p>}

      <div className="border border-[#EAEAEA] rounded-lg overflow-hidden bg-white divide-y divide-[#EAEAEA]">
        {items.map((item) => (
          <div key={item.id} className="p-4">
            <div className="flex items-center gap-4">
              <div className="h-14 w-24 shrink-0 overflow-hidden rounded bg-[#F0F0EE]">
                {item.poster_url && (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={item.poster_url} alt="" className="h-full w-full object-cover" />
                )}
              </div>

              <div className="min-w-0 flex-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="truncate font-medium text-[#111111]">{item.title}</span>
                  <span className={`rounded-full px-2 py-0.5 text-[10px] font-semibold ${STATUS_STYLE[item.status].className}`}>
                    {STATUS_STYLE[item.status].label}
                  </span>
                  {item.organized ? (
                    <span className="rounded-full bg-[#F0F0EE] px-2 py-0.5 text-[10px] font-semibold text-[#787774]">
                      organizado
                    </span>
                  ) : (
                    <span className="rounded-full bg-[#E1F3FE] px-2 py-0.5 text-[10px] font-semibold text-[#1F6C9F]">
                      pendente
                    </span>
                  )}
                </div>
                <div className="mt-0.5 flex items-center gap-3 text-[12px] text-[#ACACAC]">
                  <span className="font-mono">{item.id}</span>
                  <span>{formatDuration(item.duration_seconds)}</span>
                  {item.width && item.height && <span>{item.width}×{item.height}</span>}
                </div>
                {item.linked_to.length > 0 && (
                  <p className="mt-1 text-[12px] text-[#346538]">
                    Vinculado a: {item.linked_to.map(formatLink).join(', ')}
                  </p>
                )}
              </div>

              <div className="flex shrink-0 items-center gap-2">
                {item.status === 'ready' && <VideoPreviewButton videoRef={item.id} />}
                <button
                  onClick={() => setOrganizingId(organizingId === item.id ? null : item.id)}
                  className="rounded-[5px] border border-[#EAEAEA] px-3 py-1 text-[12.5px] font-medium text-[#111111] hover:bg-[#F7F6F3] transition-colors"
                >
                  {organizingId === item.id ? 'Fechar' : item.organized ? 'Reorganizar' : 'Organizar'}
                </button>
              </div>
            </div>

            {organizingId === item.id && (
              <OrganizeItemForm item={item} onDone={handleOrganized} onCancel={() => setOrganizingId(null)} />
            )}
          </div>
        ))}

        {!loading && items.length === 0 && (
          <p className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
            {search ? 'Nenhum vídeo encontrado.' : 'Biblioteca vazia — peça pro Gustavo subir algo.'}
          </p>
        )}
      </div>

      {meta && meta.last_page > 1 && (
        <div className="flex items-center justify-between text-[12.5px] text-[#787774]">
          <span>Página {meta.current_page} de {meta.last_page} — {meta.total} vídeo(s)</span>
          <div className="flex gap-2">
            <button
              onClick={() => setPage((p) => Math.max(1, p - 1))}
              disabled={meta.current_page <= 1 || loading}
              className="rounded border border-[#EAEAEA] px-2.5 py-1 disabled:opacity-40"
            >
              ← Anterior
            </button>
            <button
              onClick={() => setPage((p) => Math.min(meta.last_page, p + 1))}
              disabled={meta.current_page >= meta.last_page || loading}
              className="rounded border border-[#EAEAEA] px-2.5 py-1 disabled:opacity-40"
            >
              Próxima →
            </button>
          </div>
        </div>
      )}
    </div>
  )
}

// ── Formulário de organização ────────────────────────────────────────────

function OrganizeItemForm({
  item,
  onDone,
  onCancel,
}: {
  item: VideoLibraryItem
  onDone: () => void
  onCancel: () => void
}) {
  const [mode, setMode] = useState<'create' | 'series' | 'link'>(item.organized ? 'link' : 'create')

  return (
    <div className="mt-3 rounded-lg border border-[#EAEAEA] bg-[#FAFAF8] p-4">
      {item.organized && (
        <p className="mb-3 rounded border border-[#FBF3DB] bg-[#FBF3DB]/40 px-3 py-2 text-[12px] text-[#956400]">
          Esse vídeo já está vinculado a {item.linked_to.map(formatLink).join(', ')}. Usar
          &quot;Vincular a existente&quot; move o vídeo pro novo alvo e desvincula o antigo
          automaticamente. &quot;Criar novo&quot; cria um registro separado e não mexe no vínculo
          atual.
        </p>
      )}
      <p className="mb-2 text-[11px] font-semibold uppercase tracking-[0.06em] text-[#787774]">
        O que já existe no Catálogo pra esse vídeo?
      </p>
      <div className="mb-3 grid grid-cols-3 gap-2">
        <button
          type="button"
          onClick={() => setMode('create')}
          className={`rounded-lg border p-3 text-left transition-colors ${
            mode === 'create' ? 'border-[#111111]' : 'border-[#EAEAEA] hover:border-[#ACACAC]'
          }`}
        >
          <p className="text-[12.5px] font-semibold text-[#111111]">Nada ainda — Criar novo</p>
          <p className="mt-0.5 text-[11.5px] leading-4 text-[#787774]">
            Filme, documentário, minissérie ou short que ainda não tem registro no catálogo.
          </p>
        </button>
        <button
          type="button"
          onClick={() => setMode('series')}
          className={`rounded-lg border p-3 text-left transition-colors ${
            mode === 'series' ? 'border-[#111111]' : 'border-[#EAEAEA] hover:border-[#ACACAC]'
          }`}
        >
          <p className="text-[12.5px] font-semibold text-[#111111]">Série — organizar como episódio</p>
          <p className="mt-0.5 text-[11.5px] leading-4 text-[#787774]">
            Escolha a série e você vai direto pra tela dela com esse vídeo já selecionado.
          </p>
        </button>
        <button
          type="button"
          onClick={() => setMode('link')}
          className={`rounded-lg border p-3 text-left transition-colors ${
            mode === 'link' ? 'border-[#111111]' : 'border-[#EAEAEA] hover:border-[#ACACAC]'
          }`}
        >
          <p className="text-[12.5px] font-semibold text-[#111111]">Já existe — Vincular a existente</p>
          <p className="mt-0.5 text-[11.5px] leading-4 text-[#787774]">
            O registro (ou episódio) já foi criado no Catálogo e só falta o vídeo.
          </p>
        </button>
      </div>

      {mode === 'create' && <CreateForm item={item} onDone={onDone} onCancel={onCancel} />}
      {mode === 'series' && <SeriesPickerForm item={item} onCancel={onCancel} />}
      {mode === 'link' && <LinkExistingForm item={item} onDone={onDone} onCancel={onCancel} />}
    </div>
  )
}

function CreateForm({ item, onDone, onCancel }: { item: VideoLibraryItem; onDone: () => void; onCancel: () => void }) {
  const router = useRouter()
  const { canais, loading: loadingCanais, error: canaisError } = useCanais()
  const [canal, setCanal] = useState('')
  const [type, setType] = useState<ContentType>('movie')
  const [title, setTitle] = useState(item.title)
  const [releaseYear, setReleaseYear] = useState(new Date().getFullYear())
  const [isPublished, setIsPublished] = useState(false)
  const [thumbnail, setThumbnail] = useState<File | null>(null)
  const [thumbnailPreview, setThumbnailPreview] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (canais.length > 0 && !canal) setCanal(canais[0].id)
  }, [canais, canal])

  useEffect(() => {
    if (!thumbnail) {
      setThumbnailPreview(null)
      return
    }
    const url = URL.createObjectURL(thumbnail)
    setThumbnailPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [thumbnail])

  function handleThumbnailChange(e: React.ChangeEvent<HTMLInputElement>) {
    setThumbnail(e.target.files?.[0] ?? null)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setError(null)

    const isShort = type === 'short'
    // Só Short pode ficar sem capa manual — nesse caso usa o poster que o
    // provider já gera pro vídeo. Os outros tipos continuam exigindo capa.
    const usePosterFallback = isShort && !thumbnail
    if (!thumbnail && !usePosterFallback) {
      setError('Selecione uma capa — conteúdo sem capa não aparece no app.')
      return
    }
    if (usePosterFallback && !item.poster_url) {
      setError('Esse vídeo ainda não tem prévia gerada pelo provider — envie uma capa manual ou aguarde o processamento terminar.')
      return
    }

    setLoading(true)

    const endpoint = isShort ? '/api/admin/shorts' : '/api/admin/contents'
    let createdId: string | null = null

    try {
      const body = isShort
        ? {
            canal,
            title,
            video_ref: item.id,
            is_published: isPublished,
            ...(usePosterFallback ? { thumbnail_url: item.poster_url } : {}),
          }
        : { canal, title, type, release_year: releaseYear, video_ref: item.id, is_published: isPublished }

      const res = await fetch(endpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      const { data } = await res.json()
      createdId = data.id

      if (thumbnail) {
        const thumbForm = new FormData()
        thumbForm.append('image', thumbnail)
        const thumbRes = await fetch(`${endpoint}/${data.id}/thumbnail`, {
          method: 'POST',
          body: thumbForm,
        })

        if (!thumbRes.ok) {
          const json = await thumbRes.json().catch(() => ({}))
          throw new Error(json?.error?.message ?? `Erro ${thumbRes.status} ao enviar a capa`)
        }
      }

      router.refresh()
      onDone()
      router.push(isShort ? `/shorts/${data.id}` : `/catalog/${data.id}`)
    } catch (err) {
      // Desfaz a criação se a capa falhou — evita deixar conteúdo sem capa
      // (mesmo bug que fez o vídeo organizado não aparecer no app).
      if (createdId) {
        await fetch(`${endpoint}/${createdId}`, { method: 'DELETE' }).catch(() => {})
      }
      setError(err instanceof Error ? err.message : 'Erro ao criar.')
    } finally {
      setLoading(false)
    }
  }

  const canSubmitWithoutThumbnail = type === 'short' && Boolean(item.poster_url)

  return (
    <form onSubmit={handleSubmit} className="space-y-3">
      <Field label="Canal">
        <select
          required
          value={canal}
          onChange={(e) => setCanal(e.target.value)}
          disabled={loadingCanais}
        >
          <option value="" disabled>
            {loadingCanais ? 'Carregando canais…' : 'Selecione um canal'}
          </option>
          {canais.map((c) => (
            <option key={c.id} value={c.id}>{c.name}</option>
          ))}
        </select>
        {canaisError && <p className="mt-1 text-[12px] text-[#9F2F2D]">{canaisError}</p>}
        {!loadingCanais && !canaisError && canais.length === 0 && (
          <p className="mt-1 text-[12px] text-[#9F2F2D]">Você não tem permissão de escrita em nenhum canal.</p>
        )}
      </Field>

      <div className="grid grid-cols-2 gap-3">
        <Field label="Tipo">
          <select value={type} onChange={(e) => setType(e.target.value as ContentType)}>
            {(['movie', 'doc', 'miniseries', 'short'] as ContentType[]).map((t) => (
              <option key={t} value={t}>{TYPE_LABEL[t]}</option>
            ))}
          </select>
        </Field>

        {type !== 'short' && (
          <Field label="Ano">
            <input
              type="number"
              min={1900}
              max={2100}
              value={releaseYear}
              onChange={(e) => setReleaseYear(parseInt(e.target.value))}
            />
          </Field>
        )}
      </div>

      <Field label="Título">
        <input required value={title} onChange={(e) => setTitle(e.target.value)} />
      </Field>

      <Field label={`Capa${canSubmitWithoutThumbnail ? '' : ' *'}`}>
        <div className="flex items-center gap-3">
          {(thumbnailPreview ?? (canSubmitWithoutThumbnail ? item.poster_url : null)) && (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={thumbnailPreview ?? item.poster_url ?? undefined}
              alt=""
              className="h-16 w-11 rounded object-cover"
            />
          )}
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            onChange={handleThumbnailChange}
            className="flex-1 text-[13px]"
          />
        </div>
        <p className="mt-1 text-[11px] text-[#787774]">
          {canSubmitWithoutThumbnail
            ? 'Opcional pra Short — sem capa manual, usa a prévia que o provider já gerou pro vídeo.'
            : 'Obrigatória — conteúdo sem capa é filtrado e não aparece no app.'}
        </p>
      </Field>

      <label className="flex items-center gap-2 text-[13px] text-[#111111]">
        <input type="checkbox" checked={isPublished} onChange={(e) => setIsPublished(e.target.checked)} />
        Publicar imediatamente
      </label>

      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}

      <div className="flex gap-2 pt-1">
        <button
          type="submit"
          disabled={loading || (!thumbnail && !canSubmitWithoutThumbnail)}
          className="rounded-[5px] bg-[#111111] px-3.5 py-1.5 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Criando…' : 'Criar e vincular'}
        </button>
        <button
          type="button"
          onClick={onCancel}
          className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-1.5 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

// Não cria episódio aqui — só acha a série e manda pra tela dela (catalog/[uuid])
// com o vídeo pré-preenchido. Temporada/episódio usam o formulário que já existe
// lá (testado em produção) em vez de duplicar essa lógica em /organize.
function SeriesPickerForm({ item, onCancel }: { item: VideoLibraryItem; onCancel: () => void }) {
  const router = useRouter()
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<ContentItem[]>([])
  const [searching, setSearching] = useState(false)

  useEffect(() => {
    if (!query.trim()) {
      setResults([])
      return
    }

    const t = setTimeout(async () => {
      setSearching(true)
      try {
        const qs = new URLSearchParams({ search: query.trim(), per_page: '10' })
        const [seriesRes, miniseriesRes] = await Promise.all([
          fetch(`/api/admin/contents?type=series&${qs.toString()}`, { cache: 'no-store' }),
          fetch(`/api/admin/contents?type=miniseries&${qs.toString()}`, { cache: 'no-store' }),
        ])
        const series: ContentListResponse = seriesRes.ok ? await seriesRes.json() : { data: [], meta: { total: 0, per_page: 0, current_page: 1, last_page: 1 } }
        const miniseries: ContentListResponse = miniseriesRes.ok ? await miniseriesRes.json() : { data: [], meta: { total: 0, per_page: 0, current_page: 1, last_page: 1 } }

        setResults([...series.data, ...miniseries.data].filter((c) => !c.deleted_at))
      } finally {
        setSearching(false)
      }
    }, 300)

    return () => clearTimeout(t)
  }, [query])

  function handlePick(series: ContentItem) {
    const qs = new URLSearchParams({ prefill_video: item.id, prefill_title: item.title })
    if (item.duration_seconds) qs.set('prefill_duration', String(item.duration_seconds))
    router.push(`/catalog/${series.id}?${qs.toString()}`)
  }

  return (
    <div className="space-y-3">
      <p className="text-[12px] text-[#787774]">
        Busque a série ou minissérie — na tela dela, o vídeo já vem selecionado, só falta
        escolher (ou criar) a temporada e o episódio.
      </p>
      <input
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        placeholder="Buscar por título…"
      />

      {searching && <p className="text-[12px] text-[#ACACAC]">Buscando…</p>}

      {results.length > 0 && (
        <div className="divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((r) => (
            <button
              key={r.id}
              type="button"
              onClick={() => handlePick(r)}
              className="flex w-full items-center justify-between px-3 py-2 text-left text-[13px] hover:bg-[#F7F6F3] transition-colors"
            >
              <span className="text-[#111111]">{r.title}</span>
              <span className="text-[11px] uppercase tracking-wide text-[#ACACAC]">
                {TYPE_LABEL[r.type]}
                {r.canal ? ` · ${r.canal.name}` : ''}
              </span>
            </button>
          ))}
        </div>
      )}

      <button
        type="button"
        onClick={onCancel}
        className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-1.5 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
      >
        Cancelar
      </button>
    </div>
  )
}

function LinkExistingForm({ item, onDone, onCancel }: { item: VideoLibraryItem; onDone: () => void; onCancel: () => void }) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<Array<{ type: 'content' | 'episode'; uuid: string; title: string; subtitle: string }>>([])
  const [searching, setSearching] = useState(false)
  const [linking, setLinking] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!query.trim()) {
      setResults([])
      return
    }

    const t = setTimeout(async () => {
      setSearching(true)
      try {
        const qs = new URLSearchParams({ search: query.trim(), per_page: '10' })
        const [contentsRes, shortsRes, episodesRes] = await Promise.all([
          fetch(`/api/admin/contents?${qs.toString()}`, { cache: 'no-store' }),
          fetch(`/api/admin/shorts?${qs.toString()}`, { cache: 'no-store' }),
          fetch(`/api/admin/episodes?${qs.toString()}`, { cache: 'no-store' }),
        ])
        const contents: ContentListResponse = contentsRes.ok ? await contentsRes.json() : { data: [] }
        const shorts: ShortListResponse = shortsRes.ok ? await shortsRes.json() : { data: [] }
        const episodes: EpisodeSearchResponse = episodesRes.ok ? await episodesRes.json() : { data: [] }

        const missingVideo = (c: ContentItem | ShortItem) => !c.video_ref

        setResults([
          ...contents.data.filter(missingVideo).map((c) => ({
            type: 'content' as const, uuid: c.id, title: c.title, subtitle: c.type,
          })),
          ...shorts.data.filter(missingVideo).map((s) => ({
            type: 'content' as const, uuid: s.id, title: s.title, subtitle: 'short',
          })),
          ...episodes.data.filter((e) => !e.video_ref).map((e) => ({
            type: 'episode' as const,
            uuid: e.id,
            title: e.title,
            subtitle: `${e.series_title ?? '?'} T${e.season_number}E${e.number}`,
          })),
        ])
      } finally {
        setSearching(false)
      }
    }, 300)

    return () => clearTimeout(t)
  }, [query])

  async function handleLink(target: { type: 'content' | 'episode'; uuid: string; title: string }) {
    setLinking(target.uuid)
    setError(null)
    try {
      const res = await fetch('/api/upload/link', {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ video_ref: item.id, target_type: target.type, target_id: target.uuid }),
      })
      if (!res.ok) throw new Error(`Erro ${res.status}`)
      onDone()
    } catch {
      setError('Não foi possível vincular.')
    } finally {
      setLinking(null)
    }
  }

  return (
    <div className="space-y-3">
      <p className="text-[12px] text-[#787774]">
        Busca por filme, documentário, minissérie, short ou episódio de série sem vídeo ainda.
      </p>
      <input
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        placeholder="Buscar por título…"
      />

      {searching && <p className="text-[12px] text-[#ACACAC]">Buscando…</p>}
      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}

      {results.length > 0 && (
        <div className="divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((r) => (
            <button
              key={`${r.type}-${r.uuid}`}
              onClick={() => handleLink(r)}
              disabled={linking === r.uuid}
              className="flex w-full items-center justify-between px-3 py-2 text-left text-[13px] hover:bg-[#F7F6F3] disabled:opacity-50 transition-colors"
            >
              <span className="text-[#111111]">{r.title}</span>
              <span className="text-[11px] uppercase tracking-wide text-[#ACACAC]">
                {linking === r.uuid ? 'vinculando…' : r.subtitle}
              </span>
            </button>
          ))}
        </div>
      )}

      <button
        type="button"
        onClick={onCancel}
        className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-1.5 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
      >
        Cancelar
      </button>
    </div>
  )
}
