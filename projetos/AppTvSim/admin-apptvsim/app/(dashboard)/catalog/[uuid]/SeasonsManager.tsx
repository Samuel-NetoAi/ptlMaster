'use client'

import { useEffect, useState } from 'react'
import { useRouter, usePathname } from 'next/navigation'
import { VideoPreviewButton } from '@/components/catalog/VideoPreviewButton'
import { Field } from '@/components/ui/Field'
import { useConfirm } from '@/components/ui/ConfirmDialog'
import type { ContentType, EpisodeDetail, SeasonDetail } from '@/types/content'
import type { VideoLibraryItem, VideoLibraryResponse } from '@/types/video-library'

export function SeasonsManager({
  contentId,
  contentType,
  seasons,
  initialVideoRef,
  initialVideoTitle,
  initialDurationSeconds,
}: {
  contentId: string
  contentType: ContentType
  seasons: SeasonDetail[]
  initialVideoRef?: string
  initialVideoTitle?: string
  initialDurationSeconds?: number
}) {
  const router = useRouter()

  // Reorder sempre manda a lista ATIVA inteira (nunca um subconjunto) — o
  // endpoint recalcula display_order a partir da posição de cada id no
  // array recebido, então mandar só os dois trocados reatribuiria posições
  // absolutas (1,2) e colidiria com o display_order de quem ficou de fora.
  const activeSeasons = seasons.filter((s) => !s.deleted_at)

  async function moveSeason(seasonId: string, direction: 'up' | 'down') {
    const idx = activeSeasons.findIndex((s) => s.id === seasonId)
    const swapWith = direction === 'up' ? idx - 1 : idx + 1
    if (idx < 0 || swapWith < 0 || swapWith >= activeSeasons.length) return

    const ids = activeSeasons.map((s) => s.id)
    ;[ids[idx], ids[swapWith]] = [ids[swapWith], ids[idx]]

    await fetch(`/api/admin/contents/${contentId}/seasons/reorder`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids }),
    })
    router.refresh()
  }

  if (contentType !== 'series' && contentType !== 'miniseries') return null

  return (
    <div className="pt-4 border-t border-[#EAEAEA] space-y-3">
      <h2 className="text-[13px] font-semibold text-[#111111]">Temporadas</h2>
      {initialVideoRef && (
        <p className="rounded border border-[#E1F3FE] bg-[#E1F3FE]/40 px-3 py-2 text-[12px] text-[#1F6C9F]">
          Vídeo {initialVideoTitle ? `"${initialVideoTitle}"` : ''} pronto pra virar episódio —
          escolha (ou crie) a temporada abaixo e clique em &quot;+ Adicionar episódio&quot;.
        </p>
      )}
      {seasons.map((season) => {
        const activeIdx = activeSeasons.findIndex((s) => s.id === season.id)
        return (
          <SeasonBlock
            key={season.id}
            contentId={contentId}
            season={season}
            initialVideoRef={initialVideoRef}
            initialVideoTitle={initialVideoTitle}
            initialDurationSeconds={initialDurationSeconds}
            onMoveUp={activeIdx > 0 ? () => moveSeason(season.id, 'up') : undefined}
            onMoveDown={activeIdx >= 0 && activeIdx < activeSeasons.length - 1 ? () => moveSeason(season.id, 'down') : undefined}
          />
        )
      })}
      <NewSeasonForm contentId={contentId} nextNumber={seasons.length + 1} />
    </div>
  )
}

function SeasonBlock({
  contentId,
  season,
  initialVideoRef,
  initialVideoTitle,
  initialDurationSeconds,
  onMoveUp,
  onMoveDown,
}: {
  contentId: string
  season: SeasonDetail
  initialVideoRef?: string
  initialVideoTitle?: string
  initialDurationSeconds?: number
  onMoveUp?: () => void
  onMoveDown?: () => void
}) {
  const router = useRouter()
  const confirmDialog = useConfirm()
  const [showEpisodeForm, setShowEpisodeForm] = useState(false)
  const [editing, setEditing] = useState(false)
  const [busy, setBusy] = useState(false)

  async function handleDelete() {
    const confirmed = await confirmDialog({
      title: `Excluir a temporada T${season.number}?`,
      message: 'Os episódios não são apagados junto — só a temporada some da lista até restaurar.',
      confirmLabel: 'Excluir',
      tone: 'danger',
    })
    if (!confirmed) return
    setBusy(true)
    await fetch(`/api/admin/contents/${contentId}/seasons/${season.id}`, { method: 'DELETE' })
    setBusy(false)
    router.refresh()
  }

  async function handleRestore() {
    setBusy(true)
    await fetch(`/api/admin/contents/${contentId}/seasons/${season.id}/restore`, { method: 'POST' })
    setBusy(false)
    router.refresh()
  }

  if (season.deleted_at) {
    return (
      <div className="rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-3 py-3 opacity-70">
        <div className="flex items-center justify-between gap-2">
          <p className="text-[13px] text-[#787774] font-medium">
            T{season.number}
            {season.title ? ` — ${season.title}` : ''}
            <span className="ml-2 rounded-full bg-[#FDEBEC] px-2 py-0.5 text-[10px] font-semibold text-[#9F2F2D]">excluída</span>
          </p>
          <button
            type="button"
            onClick={handleRestore}
            disabled={busy}
            className="shrink-0 text-[12px] font-medium text-[#346538] hover:text-[#254726] transition-colors disabled:opacity-50"
          >
            {busy ? '...' : 'Restaurar'}
          </button>
        </div>
      </div>
    )
  }

  if (editing) {
    return (
      <SeasonEditForm
        contentId={contentId}
        season={season}
        onDone={() => setEditing(false)}
        onCancel={() => setEditing(false)}
      />
    )
  }

  const activeEpisodes = season.episodes.filter((e) => !e.deleted_at)

  async function moveEpisode(episodeId: string, direction: 'up' | 'down') {
    const idx = activeEpisodes.findIndex((e) => e.id === episodeId)
    const swapWith = direction === 'up' ? idx - 1 : idx + 1
    if (idx < 0 || swapWith < 0 || swapWith >= activeEpisodes.length) return

    const ids = activeEpisodes.map((e) => e.id)
    ;[ids[idx], ids[swapWith]] = [ids[swapWith], ids[idx]]

    await fetch(`/api/admin/contents/${contentId}/seasons/${season.id}/episodes/reorder`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids }),
    })
    router.refresh()
  }

  return (
    <div className="space-y-3 rounded-[5px] border border-[#EAEAEA] bg-white px-3 py-3">
      <div className="flex items-center justify-between gap-2">
        <p className="text-[13px] text-[#111111] font-medium">
          T{season.number}
          {season.title ? ` — ${season.title}` : ''}
          <span className="ml-2 text-[11px] text-[#ACACAC]">({activeEpisodes.length} episódios)</span>
        </p>
        <div className="flex shrink-0 items-center gap-3">
          <MoveButtons onMoveUp={onMoveUp} onMoveDown={onMoveDown} />
          <button
            type="button"
            onClick={() => setEditing(true)}
            className="text-[12px] font-medium text-[#787774] hover:text-[#111111] transition-colors"
          >
            Editar
          </button>
          <button
            type="button"
            onClick={handleDelete}
            disabled={busy}
            className="text-[12px] font-medium text-[#9F2F2D] hover:text-[#7A2422] transition-colors disabled:opacity-50"
          >
            Excluir
          </button>
        </div>
      </div>

      {season.episodes.map((episode) => {
        const activeIdx = activeEpisodes.findIndex((e) => e.id === episode.id)
        return (
          <EpisodeRow
            key={episode.id}
            contentId={contentId}
            seasonId={season.id}
            episode={episode}
            onMoveUp={activeIdx > 0 ? () => moveEpisode(episode.id, 'up') : undefined}
            onMoveDown={activeIdx >= 0 && activeIdx < activeEpisodes.length - 1 ? () => moveEpisode(episode.id, 'down') : undefined}
          />
        )
      })}

      {showEpisodeForm ? (
        <NewEpisodeForm
          contentId={contentId}
          seasonId={season.id}
          nextNumber={activeEpisodes.length + 1}
          initialVideoRef={initialVideoRef}
          initialVideoTitle={initialVideoTitle}
          initialDurationSeconds={initialDurationSeconds}
          onDone={() => setShowEpisodeForm(false)}
          onCancel={() => setShowEpisodeForm(false)}
        />
      ) : (
        <button
          type="button"
          onClick={() => setShowEpisodeForm(true)}
          className="text-[12px] font-medium text-[#111111] hover:text-[#787774] transition-colors"
        >
          + Adicionar episódio
        </button>
      )}
    </div>
  )
}

function SeasonEditForm({
  contentId,
  season,
  onDone,
  onCancel,
}: {
  contentId: string
  season: SeasonDetail
  onDone: () => void
  onCancel: () => void
}) {
  const router = useRouter()
  const [number, setNumber] = useState(season.number)
  const [title, setTitle] = useState(season.title ?? '')
  const [releaseYear, setReleaseYear] = useState(season.release_year ?? new Date().getFullYear())
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)

    try {
      const res = await fetch(`/api/admin/contents/${contentId}/seasons/${season.id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ number, title, release_year: releaseYear }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      router.refresh()
      onDone()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao salvar temporada.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <form
      onSubmit={handleSubmit}
      className="space-y-2 rounded-[5px] border border-[#EAEAEA] bg-white px-3 py-3"
    >
      <div className="grid grid-cols-2 gap-2">
        <Field label="Número">
          <input
            type="number"
            min={1}
            required
            value={number}
            onChange={(e) => setNumber(parseInt(e.target.value))}
          />
        </Field>
        <Field label="Ano">
          <input
            type="number"
            min={1900}
            max={2100}
            required
            value={releaseYear}
            onChange={(e) => setReleaseYear(parseInt(e.target.value))}
          />
        </Field>
      </div>
      <Field label="Título">
        <input required value={title} onChange={(e) => setTitle(e.target.value)} />
      </Field>
      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      <div className="flex gap-2">
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Salvando…' : 'Salvar temporada'}
        </button>
        <button
          type="button"
          onClick={onCancel}
          className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

function EpisodeRow({
  contentId,
  seasonId,
  episode,
  onMoveUp,
  onMoveDown,
}: {
  contentId: string
  seasonId: string
  episode: EpisodeDetail
  onMoveUp?: () => void
  onMoveDown?: () => void
}) {
  const router = useRouter()
  const confirmDialog = useConfirm()
  const [editing, setEditing] = useState(false)
  const [busy, setBusy] = useState(false)

  const base = `/api/admin/contents/${contentId}/seasons/${seasonId}/episodes/${episode.id}`

  async function handleDelete() {
    const confirmed = await confirmDialog({
      message: `Excluir o episódio E${episode.number} — ${episode.title}?`,
      confirmLabel: 'Excluir',
      tone: 'danger',
    })
    if (!confirmed) return
    setBusy(true)
    await fetch(base, { method: 'DELETE' })
    setBusy(false)
    router.refresh()
  }

  async function handleRestore() {
    setBusy(true)
    await fetch(`${base}/restore`, { method: 'POST' })
    setBusy(false)
    router.refresh()
  }

  if (episode.deleted_at) {
    return (
      <div className="flex items-center justify-between gap-2 border-t border-[#EAEAEA] pt-3 opacity-70">
        <p className="text-[12px] font-medium text-[#787774]">
          E{episode.number} — {episode.title}
          <span className="ml-2 rounded-full bg-[#FDEBEC] px-2 py-0.5 text-[10px] font-semibold text-[#9F2F2D]">excluído</span>
        </p>
        <button
          type="button"
          onClick={handleRestore}
          disabled={busy}
          className="shrink-0 text-[11.5px] font-medium text-[#346538] hover:text-[#254726] transition-colors disabled:opacity-50"
        >
          {busy ? '...' : 'Restaurar'}
        </button>
      </div>
    )
  }

  if (editing) {
    return (
      <EpisodeEditForm
        contentId={contentId}
        seasonId={seasonId}
        episode={episode}
        onDone={() => setEditing(false)}
        onCancel={() => setEditing(false)}
      />
    )
  }

  return (
    <div className="space-y-2 border-t border-[#EAEAEA] pt-3">
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 min-w-0">
          {episode.thumbnail_url && (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={episode.thumbnail_url} alt="" className="h-10 w-16 shrink-0 rounded object-cover" />
          )}
          <p className="flex items-center gap-2 text-[12px] font-medium text-[#111111]">
            E{episode.number} — {episode.title}
            {!episode.video_ref && (
              <span className="rounded-full bg-[#E1F3FE] px-2 py-0.5 text-[10px] font-semibold text-[#1F6C9F]">
                sem vídeo
              </span>
            )}
          </p>
        </div>
        <div className="flex shrink-0 items-center gap-3">
          <MoveButtons onMoveUp={onMoveUp} onMoveDown={onMoveDown} />
          <button
            type="button"
            onClick={() => setEditing(true)}
            className="text-[11.5px] font-medium text-[#787774] hover:text-[#111111] transition-colors"
          >
            Editar
          </button>
          <button
            type="button"
            onClick={handleDelete}
            disabled={busy}
            className="text-[11.5px] font-medium text-[#9F2F2D] hover:text-[#7A2422] transition-colors disabled:opacity-50"
          >
            Excluir
          </button>
        </div>
      </div>
    </div>
  )
}

function EpisodeEditForm({
  contentId,
  seasonId,
  episode,
  onDone,
  onCancel,
}: {
  contentId: string
  seasonId: string
  episode: EpisodeDetail
  onDone: () => void
  onCancel: () => void
}) {
  const router = useRouter()
  const [number, setNumber] = useState(episode.number)
  const [title, setTitle] = useState(episode.title)
  const [durationMinutes, setDurationMinutes] = useState(episode.duration_minutes ?? 0)
  const [videoRef, setVideoRef] = useState<string | null>(episode.video_ref)
  const [thumbnail, setThumbnail] = useState<File | null>(null)
  const [thumbnailPreview, setThumbnailPreview] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!thumbnail) {
      setThumbnailPreview(null)
      return
    }
    const url = URL.createObjectURL(thumbnail)
    setThumbnailPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [thumbnail])

  const base = `/api/admin/contents/${contentId}/seasons/${seasonId}/episodes/${episode.id}`

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)

    try {
      const res = await fetch(base, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          number,
          title,
          duration_minutes: durationMinutes,
          video_ref: videoRef,
        }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      if (thumbnail) {
        const thumbForm = new FormData()
        thumbForm.append('image', thumbnail)
        const thumbRes = await fetch(`${base}/thumbnail`, { method: 'POST', body: thumbForm })
        if (!thumbRes.ok) {
          const json = await thumbRes.json().catch(() => ({}))
          throw new Error(json?.error?.message ?? `Erro ${thumbRes.status} ao enviar a capa`)
        }
      }

      router.refresh()
      onDone()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao salvar episódio.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <form
      onSubmit={handleSubmit}
      className="space-y-2 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-3 py-3"
    >
      <div className="grid grid-cols-2 gap-2">
        <Field label="Número">
          <input
            type="number"
            min={1}
            required
            value={number}
            onChange={(e) => setNumber(parseInt(e.target.value))}
          />
        </Field>
        <Field label="Duração (min)">
          <input
            type="number"
            min={1}
            required
            value={durationMinutes}
            onChange={(e) => setDurationMinutes(parseInt(e.target.value))}
          />
        </Field>
      </div>
      <Field label="Título">
        <input required value={title} onChange={(e) => setTitle(e.target.value)} />
      </Field>
      <Field label="Vídeo">
        <VideoPicker selected={videoRef ? { id: videoRef } : null} onSelect={(v) => setVideoRef(v.id)} />
      </Field>
      <Field label="Trocar capa (opcional)">
        <div className="flex items-center gap-3">
          {(thumbnailPreview ?? episode.thumbnail_url) && (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={thumbnailPreview ?? episode.thumbnail_url ?? undefined} alt="" className="h-12 w-8 rounded object-cover" />
          )}
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            onChange={(e) => setThumbnail(e.target.files?.[0] ?? null)}
            className="flex-1 text-[12px]"
          />
        </div>
      </Field>
      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      <div className="flex gap-2">
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Salvando…' : 'Salvar episódio'}
        </button>
        <button
          type="button"
          onClick={onCancel}
          className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

function NewSeasonForm({ contentId, nextNumber }: { contentId: string; nextNumber: number }) {
  const router = useRouter()
  const [open, setOpen] = useState(false)
  const [number, setNumber] = useState(nextNumber)
  const [title, setTitle] = useState('')
  const [releaseYear, setReleaseYear] = useState(new Date().getFullYear())
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  if (!open) {
    return (
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F7F6F3] transition-colors"
      >
        + Adicionar temporada
      </button>
    )
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)

    try {
      const res = await fetch(`/api/admin/contents/${contentId}/seasons`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ number, title, release_year: releaseYear }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      router.refresh()
      setOpen(false)
      setTitle('')
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao criar temporada.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <form
      onSubmit={handleSubmit}
      className="space-y-2 rounded-[5px] border border-[#EAEAEA] bg-white px-3 py-3"
    >
      <div className="grid grid-cols-2 gap-2">
        <Field label="Número">
          <input
            type="number"
            min={1}
            required
            value={number}
            onChange={(e) => setNumber(parseInt(e.target.value))}
          />
        </Field>
        <Field label="Ano">
          <input
            type="number"
            min={1900}
            max={2100}
            required
            value={releaseYear}
            onChange={(e) => setReleaseYear(parseInt(e.target.value))}
          />
        </Field>
      </div>
      <Field label="Título">
        <input required value={title} onChange={(e) => setTitle(e.target.value)} />
      </Field>
      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      <div className="flex gap-2">
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Criando…' : 'Criar temporada'}
        </button>
        <button
          type="button"
          onClick={() => setOpen(false)}
          className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

function NewEpisodeForm({
  contentId,
  seasonId,
  nextNumber,
  initialVideoRef,
  initialVideoTitle,
  initialDurationSeconds,
  onDone,
  onCancel,
}: {
  contentId: string
  seasonId: string
  nextNumber: number
  initialVideoRef?: string
  initialVideoTitle?: string
  initialDurationSeconds?: number
  onDone: () => void
  onCancel: () => void
}) {
  const router = useRouter()
  const pathname = usePathname()
  const [number, setNumber] = useState(nextNumber)
  const [title, setTitle] = useState('')
  const [durationMinutes, setDurationMinutes] = useState(
    initialDurationSeconds ? Math.round(initialDurationSeconds / 60) : 0,
  )
  const [selectedVideo, setSelectedVideo] = useState<{ id: string; title?: string } | null>(
    initialVideoRef ? { id: initialVideoRef, title: initialVideoTitle } : null,
  )
  const [thumbnail, setThumbnail] = useState<File | null>(null)
  const [thumbnailPreview, setThumbnailPreview] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  // Episódio já criado (com capa), mas o PATCH de vínculo do vídeo falhou —
  // guarda o id pra oferecer só um botão de retry, em vez de reapresentar o
  // formulário inteiro e arriscar criar um segundo episódio duplicado.
  const [needsLinkRetry, setNeedsLinkRetry] = useState<string | null>(null)

  useEffect(() => {
    if (!thumbnail) {
      setThumbnailPreview(null)
      return
    }
    const url = URL.createObjectURL(thumbnail)
    setThumbnailPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [thumbnail])

  const base = `/api/admin/contents/${contentId}/seasons/${seasonId}/episodes`

  // Some com o vídeo pré-preenchido da URL depois de usado, pra não
  // reaparecer selecionado num 2º episódio criado na mesma visita.
  function clearPrefillFromUrl() {
    if (initialVideoRef) router.replace(pathname)
  }

  // Vincular por aqui (em vez de embutir video_ref direto no POST de
  // criação) reaproveita o dedupe que só existe em /upload/link — sem isso,
  // um vídeo já vinculado a outro episódio/conteúdo ficaria "vinculado" nos
  // dois ao mesmo tempo, sem aviso nenhum.
  async function linkVideo(episodeId: string, videoId: string) {
    const res = await fetch('/api/upload/link', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ video_ref: videoId, target_type: 'episode', target_id: episodeId }),
    })
    if (!res.ok) throw new Error(`Erro ${res.status}`)
  }

  async function handleRetryLink() {
    if (!needsLinkRetry || !selectedVideo) return
    setLoading(true)
    setError(null)
    try {
      await linkVideo(needsLinkRetry, selectedVideo.id)
      router.refresh()
      clearPrefillFromUrl()
      onDone()
    } catch {
      setError('Não foi possível vincular o vídeo. Tente de novo, ou vincule depois em Organizar.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setError(null)

    if (!thumbnail) {
      setError('Selecione uma capa pro episódio.')
      return
    }

    setLoading(true)

    let createdId: string | null = null

    try {
      const res = await fetch(base, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ number, title, duration_minutes: durationMinutes }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      const { data } = await res.json()
      createdId = data.id

      const thumbForm = new FormData()
      thumbForm.append('image', thumbnail)
      const thumbRes = await fetch(`${base}/${data.id}/thumbnail`, {
        method: 'POST',
        body: thumbForm,
      })

      if (!thumbRes.ok) {
        const json = await thumbRes.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${thumbRes.status} ao enviar a capa`)
      }

      if (selectedVideo) {
        try {
          await linkVideo(data.id, selectedVideo.id)
        } catch {
          // Episódio+capa já existem e são válidos (fica "sem vídeo" até
          // vincular) — não desfaz, só oferece retry.
          setNeedsLinkRetry(data.id)
          setError('Episódio criado, mas não foi possível vincular o vídeo ainda.')
          router.refresh()
          return
        }
      }

      router.refresh()
      clearPrefillFromUrl()
      onDone()
    } catch (err) {
      // Desfaz o episódio se a criação ou a capa falharem — mesmo raciocínio
      // do fluxo de criação em /organize.
      if (createdId) {
        await fetch(`${base}/${createdId}`, { method: 'DELETE' }).catch(() => {})
      }
      setError(err instanceof Error ? err.message : 'Erro ao criar episódio.')
    } finally {
      setLoading(false)
    }
  }

  if (needsLinkRetry) {
    return (
      <div className="space-y-2 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-3 py-3">
        <p className="text-[12.5px] text-[#111111]">Episódio criado — falta só vincular o vídeo.</p>
        {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
        <div className="flex gap-2">
          <button
            type="button"
            onClick={handleRetryLink}
            disabled={loading}
            className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
          >
            {loading ? 'Vinculando…' : 'Tentar vincular o vídeo de novo'}
          </button>
          <button
            type="button"
            onClick={() => {
              clearPrefillFromUrl()
              onDone()
            }}
            className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
          >
            Fechar — vincular depois em Organizar
          </button>
        </div>
      </div>
    )
  }

  return (
    <form
      onSubmit={handleSubmit}
      className="space-y-2 rounded-[5px] border border-[#EAEAEA] bg-[#FAFAF8] px-3 py-3"
    >
      <div className="grid grid-cols-2 gap-2">
        <Field label="Número">
          <input
            type="number"
            min={1}
            required
            value={number}
            onChange={(e) => setNumber(parseInt(e.target.value))}
          />
        </Field>
        <Field label="Duração (min)">
          <input
            type="number"
            min={1}
            required
            value={durationMinutes}
            onChange={(e) => setDurationMinutes(parseInt(e.target.value))}
          />
        </Field>
      </div>
      <Field label="Título">
        <input required value={title} onChange={(e) => setTitle(e.target.value)} />
      </Field>
      <Field label="Vídeo">
        <VideoPicker
          selected={selectedVideo}
          onSelect={(v) => setSelectedVideo({ id: v.id, title: v.title })}
        />
      </Field>
      <Field label="Capa *">
        <div className="flex items-center gap-3">
          {thumbnailPreview && (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={thumbnailPreview} alt="" className="h-12 w-8 rounded object-cover" />
          )}
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            onChange={(e) => setThumbnail(e.target.files?.[0] ?? null)}
            className="flex-1 text-[12px]"
          />
        </div>
      </Field>
      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      <div className="flex gap-2">
        <button
          type="submit"
          disabled={loading || !thumbnail}
          className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Criando…' : 'Criar episódio'}
        </button>
        <button
          type="button"
          onClick={onCancel}
          className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Cancelar
        </button>
      </div>
    </form>
  )
}

// Busca na biblioteca de vídeo e deixa escolher um item — usado tanto na
// criação quanto na edição de episódio. Quando já tem um vídeo selecionado
// (por id, com ou sem título já conhecido), mostra um chip com "Trocar" em
// vez do campo de busca; sem título conhecido (edição, onde só temos o
// video_ref salvo) cai pro id truncado, igual às listagens de Catálogo/Shorts.
function VideoPicker({
  selected,
  onSelect,
}: {
  selected: { id: string; title?: string } | null
  onSelect: (video: VideoLibraryItem) => void
}) {
  const [browsing, setBrowsing] = useState(!selected)
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<VideoLibraryItem[]>([])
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
        const res = await fetch(`/api/admin/videos?${qs.toString()}`, { cache: 'no-store' })
        if (!res.ok) {
          setResults([])
          return
        }
        const json: VideoLibraryResponse = await res.json()
        // Só vídeo ainda não organizado — vídeo já vinculado a outro alvo
        // reorganiza-se em /organize, que avisa e desvincula o antigo.
        setResults(json.data.filter((v) => !v.organized))
      } finally {
        setSearching(false)
      }
    }, 300)

    return () => clearTimeout(t)
  }, [query])

  if (selected && !browsing) {
    return (
      <div className="flex items-center justify-between gap-2 rounded-[5px] border border-[#EAEAEA] bg-white px-2.5 py-1.5">
        <div className="flex min-w-0 items-center gap-2">
          <span className="truncate text-[13px] text-[#111111]">
            {selected.title ?? `${selected.id.slice(0, 8)}…`}
          </span>
          <VideoPreviewButton videoRef={selected.id} />
        </div>
        <button
          type="button"
          onClick={() => setBrowsing(true)}
          className="shrink-0 text-[11.5px] font-medium text-[#787774] hover:text-[#111111] transition-colors"
        >
          Trocar
        </button>
      </div>
    )
  }

  return (
    <div className="space-y-1">
      <input
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        placeholder="Buscar na biblioteca — opcional, dá pra linkar depois em Organizar"
        spellCheck={false}
      />
      {selected && (
        <button
          type="button"
          onClick={() => setBrowsing(false)}
          className="text-[11.5px] font-medium text-[#787774] hover:text-[#111111] transition-colors"
        >
          Cancelar troca
        </button>
      )}
      {searching && <p className="text-[11px] text-[#ACACAC]">Buscando…</p>}
      {!searching && results.length > 0 && (
        <div className="divide-y divide-[#EAEAEA] rounded-[5px] border border-[#EAEAEA] bg-white">
          {results.map((v) => (
            <button
              key={v.id}
              type="button"
              onClick={() => {
                onSelect(v)
                setQuery('')
                setResults([])
                setBrowsing(false)
              }}
              className="flex w-full items-center justify-between gap-2 px-2.5 py-1.5 text-left text-[12.5px] hover:bg-[#F7F6F3] transition-colors"
            >
              <span className="truncate text-[#111111]">{v.title}</span>
              <span className="shrink-0 text-[11px] text-[#ACACAC]">{formatDuration(v.duration_seconds)}</span>
            </button>
          ))}
        </div>
      )}
    </div>
  )
}

// Setas em vez de drag-and-drop: sem dependência nova, acessível por
// teclado, e o cálculo de troca fica trivial (swap com o vizinho ativo).
// Ausentes (undefined) nas pontas da lista — mais claro que desabilitado.
function MoveButtons({ onMoveUp, onMoveDown }: { onMoveUp?: () => void; onMoveDown?: () => void }) {
  if (!onMoveUp && !onMoveDown) return null

  return (
    <div className="flex items-center gap-0.5">
      <button
        type="button"
        onClick={onMoveUp}
        disabled={!onMoveUp}
        title="Mover pra cima"
        className="rounded border border-[#EAEAEA] px-1.5 py-0.5 text-[11px] text-[#787774] hover:bg-[#F0F0EE] disabled:cursor-not-allowed disabled:opacity-30 transition-colors"
      >
        ↑
      </button>
      <button
        type="button"
        onClick={onMoveDown}
        disabled={!onMoveDown}
        title="Mover pra baixo"
        className="rounded border border-[#EAEAEA] px-1.5 py-0.5 text-[11px] text-[#787774] hover:bg-[#F0F0EE] disabled:cursor-not-allowed disabled:opacity-30 transition-colors"
      >
        ↓
      </button>
    </div>
  )
}

function formatDuration(seconds: number | null): string {
  if (!seconds) return '—'
  const m = Math.floor(seconds / 60)
  const s = Math.round(seconds % 60)
  return `${m}:${String(s).padStart(2, '0')}`
}
