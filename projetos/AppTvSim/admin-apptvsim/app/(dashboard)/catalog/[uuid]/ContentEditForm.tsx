'use client'

import { useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import type { ContentDetail } from '@/types/content'
import { ContentCategories } from '@/components/catalog/ContentCategories'
import { Field } from '@/components/ui/Field'
import { ContentMetadataFields } from '@/components/catalog/ContentMetadataFields'

type ContentType = 'movie' | 'series' | 'doc' | 'miniseries'

export function ContentEditForm({ content }: { content: ContentDetail }) {
  const router = useRouter()
  const [loading, setLoading] = useState(false)
  const [publishing, setPublishing] = useState(false)
  const [restoring, setRestoring] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState<string | null>(null)

  const [form, setForm] = useState({
    title: content.title,
    type: content.type as ContentType,
    synopsis: content.synopsis ?? '',
    release_year: content.release_year,
    duration_minutes: content.duration_minutes?.toString() ?? '',
    rating: content.rating ?? '',
    director: content.director ?? '',
    category_ids: content.category_ids ?? [],
    genres: (content.genres ?? []).join(', '),
    cast: (content.cast ?? []).join(', '),
    participants: (content.participants ?? []).join(', '),
    producers: (content.producers ?? []).join(', '),
    rating_descriptors: (content.rating_descriptors ?? []).join(', '),
    production_company: content.production_company ?? '',
    rating_reason: content.rating_reason ?? '',
    video_ref: content.video_ref ?? '',
    is_premium: content.is_premium,
  })

  function set<K extends keyof typeof form>(key: K, value: (typeof form)[K]) {
    setForm((f) => ({ ...f, [key]: value }))
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)
    setSuccess(null)

    try {
      const res = await fetch(`/api/admin/contents/${content.id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          ...(content.category_ids !== undefined ? { category_ids: form.category_ids } : {}),
          title: form.title,
          type: form.type,
          synopsis: form.synopsis || null,
          release_year: form.release_year,
          duration_minutes: form.duration_minutes ? parseInt(form.duration_minutes) : null,
          rating: form.rating || null,
          director: form.director || null,
          participants: form.participants.split(',').map((s) => s.trim()).filter(Boolean),
          producers: form.producers.split(',').map((s) => s.trim()).filter(Boolean),
          rating_descriptors: form.rating_descriptors.split(',').map((s) => s.trim()).filter(Boolean),
          production_company: form.production_company.trim() || null,
          rating_reason: form.rating_reason.trim() || null,
          genres: form.genres ? form.genres.split(',').map((s) => s.trim()).filter(Boolean) : [],
          cast: form.cast ? form.cast.split(',').map((s) => s.trim()).filter(Boolean) : [],
          video_ref: form.video_ref || null,
          is_premium: form.is_premium,
        }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? (res.status === 403 ? 'Você não tem permissão para esta ação.' : `Erro ${res.status}`))
      }

      setSuccess('Conteúdo atualizado.')
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao salvar.')
    } finally {
      setLoading(false)
    }
  }

  async function handleRestore() {
    setRestoring(true)
    setError(null)
    setSuccess(null)

    try {
      const res = await fetch(`/api/admin/contents/${content.id}/restore`, { method: 'POST' })
      if (!res.ok) throw new Error(`Erro ${res.status}`)
      setSuccess('Conteúdo restaurado.')
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao restaurar.')
    } finally {
      setRestoring(false)
    }
  }

  async function togglePublish() {
    setPublishing(true)
    setError(null)
    setSuccess(null)

    const action = content.is_published ? 'unpublish' : 'publish'
    try {
      const res = await fetch(`/api/admin/contents/${content.id}/${action}`, {
        method: 'PATCH',
      })
      if (!res.ok) throw new Error(`Erro ${res.status}`)
      setSuccess(content.is_published ? 'Conteúdo despublicado.' : 'Conteúdo publicado.')
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao alterar status.')
    } finally {
      setPublishing(false)
    }
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
      {content.deleted_at && (
        <div className="rounded-[5px] border border-[#F3B6B4] bg-[#FDEBEC] px-3 py-2.5 text-[12.5px] text-[#9F2F2D]">
          Este conteúdo foi excluído — restaure antes de editar ou publicar.
        </div>
      )}

      <fieldset disabled={Boolean(content.deleted_at)} className="m-0 min-w-0 space-y-4 border-0 p-0">
      <Field label="Título *">
        <input
          required
          value={form.title}
          onChange={(e) => set('title', e.target.value)}
        />
      </Field>

      <div className="grid grid-cols-2 gap-4">
        <Field label="Tipo *">
          <select value={form.type} onChange={(e) => set('type', e.target.value as ContentType)}>
            <option value="movie">Filme</option>
            <option value="series">Série</option>
            <option value="doc">Documentário</option>
            <option value="miniseries">Minissérie</option>
          </select>
        </Field>

        <Field label="Ano de Lançamento *">
          <input
            type="number"
            required
            min={1900}
            max={2100}
            value={form.release_year}
            onChange={(e) => set('release_year', parseInt(e.target.value))}
          />
        </Field>
      </div>

      {content.category_ids !== undefined && content.canal && <ContentCategories
        canal={content.canal.id} selected={form.category_ids} onChange={(ids) => set('category_ids', ids)} />}
      <Field label="Sinopse">
        <textarea
          rows={3}
          value={form.synopsis}
          onChange={(e) => set('synopsis', e.target.value)}
        />
      </Field>

      <div className="grid grid-cols-2 gap-4">
        <Field label="Duração (min)">
          <input
            type="number"
            min={1}
            value={form.duration_minutes}
            onChange={(e) => set('duration_minutes', e.target.value)}
          />
        </Field>

        <Field label="Classificação Indicativa">
          <select value={form.rating} onChange={(e) => set('rating', e.target.value)}>
            <option value="">Sem classificação</option>
            <option value="L">Livre</option>
            <option value="10">10+</option>
            <option value="12">12+</option>
            <option value="14">14+</option>
            <option value="16">16+</option>
            <option value="18">18+</option>
          </select>
        </Field>
      </div>

      <Field label="Diretor">
        <input
          value={form.director}
          onChange={(e) => set('director', e.target.value)}
        />
      </Field>

      <div className="grid grid-cols-2 gap-4">
        <Field label="Gêneros (separados por vírgula)">
          <input
            value={form.genres}
            onChange={(e) => set('genres', e.target.value)}
          />
        </Field>

        <Field label="Elenco (separados por vírgula)">
          <input
            value={form.cast}
            onChange={(e) => set('cast', e.target.value)}
          />
        </Field>
      </div>

      <ContentMetadataFields value={form} onChange={(key, value) => set(key, value)} />

      <Field label="Video Ref (ID no provider)">
        <input
          value={form.video_ref}
          onChange={(e) => set('video_ref', e.target.value)}
          placeholder="ID do vídeo no provider — ou use Organizar vídeos"
          spellCheck={false}
        />
      </Field>

      <ImageUploadField
        label="Capa (usada nas grades e cards)"
        uploadUrl={`/api/admin/contents/${content.id}/thumbnail`}
        currentUrl={content.thumbnail_url}
        emptyHint="Sem capa — conteúdo não aparece no app até enviar uma"
        aspectClassName="h-28 w-20"
      />

      <ImageUploadField
        label="Banner (imagem grande do carrossel da Home)"
        uploadUrl={`/api/admin/contents/${content.id}/banner`}
        currentUrl={content.banner_url}
        emptyHint="Sem banner — a série usa só a capa nas grades"
        aspectClassName="h-28 w-full"
      />

      <div className="flex gap-6">
        <label className="flex items-center gap-2 text-[13px] text-[#111111] cursor-pointer">
          <input
            type="checkbox"
            checked={form.is_premium}
            onChange={(e) => set('is_premium', e.target.checked)}
          />
          Premium
        </label>
      </div>
      </fieldset>

      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      {success && <p className="text-[12.5px] text-[#346538]">{success}</p>}

      <div className="flex flex-wrap gap-3 pt-2">
        {content.deleted_at ? (
          <button
            type="button"
            onClick={handleRestore}
            disabled={restoring}
            className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
          >
            {restoring ? 'Restaurando...' : 'Restaurar conteúdo'}
          </button>
        ) : (
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Salvando...' : 'Salvar alterações'}
        </button>
        )}
        {!content.deleted_at && (
        <button
          type="button"
          onClick={togglePublish}
          disabled={publishing}
          className={`rounded-[5px] px-4 py-2 text-[13px] font-medium transition-colors disabled:opacity-50 ${
            content.is_published
              ? 'border border-[#F5D66B] text-[#956400] hover:bg-[#FBF3DB]'
              : 'border border-[#B7D6B2] text-[#346538] hover:bg-[#EDF3EC]'
          }`}
        >
          {publishing ? '...' : content.is_published ? 'Despublicar' : 'Publicar'}
        </button>
        )}
        <Link
          href="/catalog"
          className="rounded-[5px] border border-[#EAEAEA] px-4 py-2 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Voltar ao catálogo
        </Link>
      </div>
    </form>
  )
}

// Independente do form principal: sobe assim que escolhido, igual à capa de
// episódio em SeasonsManager — não faz sentido amarrar isso ao submit dos
// campos de texto (imagem é um asset grande, upload separado evita perder o
// resto do form se ela falhar). Usado tanto pra capa quanto pra banner —
// mesma lógica, só muda endpoint/rótulo/proporção.
function ImageUploadField({
  label,
  uploadUrl,
  currentUrl,
  emptyHint,
  aspectClassName,
}: {
  label: string
  uploadUrl: string
  currentUrl: string | null
  emptyHint: string
  aspectClassName: string
}) {
  const router = useRouter()
  const [file, setFile] = useState<File | null>(null)
  const [preview, setPreview] = useState<string | null>(null)
  const [uploading, setUploading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState(false)

  useEffect(() => {
    if (!file) {
      setPreview(null)
      return
    }
    const url = URL.createObjectURL(file)
    setPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [file])

  async function handleUpload() {
    if (!file) return
    setUploading(true)
    setError(null)
    setSuccess(false)

    try {
      const body = new FormData()
      body.append('image', file)
      const res = await fetch(uploadUrl, {
        method: 'POST',
        body,
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? `Erro ${res.status}`)
      }

      setSuccess(true)
      setFile(null)
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao enviar a imagem.')
    } finally {
      setUploading(false)
    }
  }

  const shown = preview ?? currentUrl

  return (
    <Field label={label}>
      <div className="space-y-2">
        <div className={`overflow-hidden rounded-[5px] border border-[#EAEAEA] bg-[#F7F6F3] ${aspectClassName}`}>
          {shown ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={shown} alt="" className="h-full w-full object-cover" />
          ) : (
            <div className="flex h-full items-center justify-center px-2 text-center text-[12px] text-[#ACACAC]">
              {emptyHint}
            </div>
          )}
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            onChange={(e) => setFile(e.target.files?.[0] ?? null)}
            className="flex-1 text-[12px]"
          />
          <button
            type="button"
            onClick={handleUpload}
            disabled={!file || uploading}
            className="rounded-[5px] bg-[#111111] px-3 py-1.5 text-[12px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
          >
            {uploading ? 'Enviando…' : 'Enviar'}
          </button>
        </div>
        {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
        {success && <p className="text-[12.5px] text-[#346538]">Imagem atualizada.</p>}
      </div>
    </Field>
  )
}
