'use client'

import { useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { useCanais } from '@/lib/useCanais'
import { ContentCategories } from '@/components/catalog/ContentCategories'
import { Field } from '@/components/ui/Field'
import { ContentMetadataFields } from '@/components/catalog/ContentMetadataFields'

type ContentType = 'movie' | 'series' | 'doc' | 'miniseries'

export default function NewContentPage() {
  const router = useRouter()
  const { canais, loading: loadingCanais, error: canaisError } = useCanais()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [form, setForm] = useState({
    canal: '',
    title: '',
    type: 'movie' as ContentType,
    synopsis: '',
    release_year: new Date().getFullYear(),
    duration_minutes: '',
    rating: '',
    director: '',
    category_ids: [] as number[],
    genres: '',
    cast: '',
    participants: '',
    producers: '',
    rating_descriptors: '',
    production_company: '',
    rating_reason: '',
    is_premium: false,
    is_published: false,
  })

  function set<K extends keyof typeof form>(key: K, value: (typeof form)[K]) {
    setForm((f) => ({ ...f, [key]: value }))
  }

  useEffect(() => {
    if (canais.length > 0 && !form.canal) set('canal', canais[0].id)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [canais])

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setError(null)

    try {
      const res = await fetch('/api/admin/contents', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          category_ids: form.category_ids,
          canal: form.canal,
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
          is_premium: form.is_premium,
          is_published: form.is_published,
        }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? (res.status === 403 ? 'Você não tem permissão para esta ação.' : `Erro ${res.status}`))
      }

      router.push('/catalog')
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao criar conteúdo.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="max-w-2xl space-y-6">
      <div>
        <h1 className="text-xl font-bold text-[#111111]">Novo Conteúdo</h1>
        <p className="mt-1 text-[13px] text-[#787774]">Adicione um filme, série ou documentário ao catálogo.</p>
      </div>

      <form onSubmit={handleSubmit} className="space-y-4">
        <Field label="Canal *">
          <select
            required
            value={form.canal}
            onChange={(e) => { set('canal', e.target.value); set('category_ids', []) }}
            disabled={loadingCanais}
          >
            <option value="" disabled>
              {loadingCanais ? 'Carregando canais…' : 'Selecione um canal'}
            </option>
            {canais.map((c) => (
              <option key={c.id} value={c.id}>{c.name}</option>
            ))}
          </select>
          {canaisError && <p className="mt-1 text-[12.5px] text-[#9F2F2D]">{canaisError}</p>}
          {!loadingCanais && !canaisError && canais.length === 0 && (
            <p className="mt-1 text-[12.5px] text-[#9F2F2D]">Você não tem permissão de escrita em nenhum canal.</p>
          )}
        </Field>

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

        <ContentCategories canal={form.canal} selected={form.category_ids} onChange={(ids) => set('category_ids', ids)} />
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
            placeholder="Ex: John Doe"
          />
        </Field>

        <Field label="Gêneros (separados por vírgula)">
          <input
            value={form.genres}
            onChange={(e) => set('genres', e.target.value)}
            placeholder="Ex: Drama, Suspense, Comédia"
          />
        </Field>

        <Field label="Elenco (separados por vírgula)">
          <input
            value={form.cast}
            onChange={(e) => set('cast', e.target.value)}
            placeholder="Ex: Ator 1, Ator 2"
          />
        </Field>

      <ContentMetadataFields value={form} onChange={(key, value) => set(key, value)} />

        <div className="flex gap-6">
          <label className="flex items-center gap-2 text-[13px] text-[#111111] cursor-pointer">
            <input
              type="checkbox"
              checked={form.is_premium}
              onChange={(e) => set('is_premium', e.target.checked)}            />
            Premium
          </label>
          <label className="flex items-center gap-2 text-[13px] text-[#111111] cursor-pointer">
            <input
              type="checkbox"
              checked={form.is_published}
              onChange={(e) => set('is_published', e.target.checked)}            />
            Publicar imediatamente
          </label>
        </div>

        {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}

        <div className="flex gap-3 pt-2">
          <button
            type="submit"
            disabled={loading}
            className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
          >
            {loading ? 'Salvando...' : 'Criar conteúdo'}
          </button>
          <Link
            href="/catalog"
            className="rounded-[5px] border border-[#EAEAEA] px-4 py-2 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
          >
            Cancelar
          </Link>
        </div>
      </form>
    </div>
  )
}
