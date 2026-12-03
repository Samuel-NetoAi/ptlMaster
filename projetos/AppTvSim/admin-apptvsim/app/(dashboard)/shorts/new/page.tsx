'use client'

import { useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { useCanais } from '@/lib/useCanais'
import { RelatedContentPicker } from '@/components/catalog/RelatedContentPicker'
import { Field } from '@/components/ui/Field'
import type { RelatedContentRef } from '@/types/short'

export default function NewShortPage() {
  const router = useRouter()
  const { canais, loading: loadingCanais, error: canaisError } = useCanais()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [relatedContent, setRelatedContent] = useState<RelatedContentRef | null>(null)

  const [form, setForm] = useState({
    canal: '',
    title: '',
    synopsis: '',
    creator: '',
    hashtags: '',
    video_ref: '',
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
      const res = await fetch('/api/admin/shorts', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          canal: form.canal,
          title: form.title,
          synopsis: form.synopsis || null,
          creator: form.creator || null,
          hashtags: form.hashtags
            ? form.hashtags.split(',').map((s) => s.trim()).filter(Boolean)
            : [],
          video_ref: form.video_ref || null,
          is_published: form.is_published,
          related_content: relatedContent?.id ?? null,
        }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? (res.status === 403 ? 'Você não tem permissão para esta ação.' : `Erro ${res.status}`))
      }

      router.push('/shorts')
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao criar short.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="max-w-2xl space-y-6">
      <div>
        <h1 className="text-xl font-bold text-[#111111]">Novo Short</h1>
        <p className="mt-1 text-[13px] text-[#787774]">Adicione um vídeo curto ao feed.</p>
      </div>

      <form onSubmit={handleSubmit} className="space-y-4">
        <Field label="Canal *">
          <select
            required
            value={form.canal}
            onChange={(e) => {
              set('canal', e.target.value)
              setRelatedContent(null)
            }}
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

        <Field label="Sinopse / Descrição">
          <textarea
            rows={3}
            value={form.synopsis}
            onChange={(e) => set('synopsis', e.target.value)}
          />
        </Field>

        <Field label="Criador / Canal">
          <input
            value={form.creator}
            onChange={(e) => set('creator', e.target.value)}
            placeholder="Ex: @meucanal"
          />
        </Field>

        <Field label="Hashtags (separadas por vírgula)">
          <input
            value={form.hashtags}
            onChange={(e) => set('hashtags', e.target.value)}
            placeholder="Ex: futebol, gol, esporte"
          />
        </Field>

        <Field label="Video Ref (ID no provider)">
          <input
            value={form.video_ref}
            onChange={(e) => set('video_ref', e.target.value)}
            placeholder="ID do vídeo no provider — ou use Organizar vídeos"
            spellCheck={false}
          />
        </Field>

        <Field label="Conteúdo relacionado (opcional)">
          <RelatedContentPicker canalId={form.canal} value={relatedContent} onChange={setRelatedContent} />
          <p className="mt-1 text-[11px] text-[#787774]">
            Filme, série ou doc que este short é um recorte — vira o botão &quot;Play&quot; do rail do Explorar no app.
          </p>
        </Field>

        <label className="flex items-center gap-2 text-[13px] text-[#111111] cursor-pointer">
          <input
            type="checkbox"
            checked={form.is_published}
            onChange={(e) => set('is_published', e.target.checked)}
          />
          Ativar no feed imediatamente
        </label>

        {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}

        <div className="flex gap-3 pt-2">
          <button
            type="submit"
            disabled={loading}
            className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
          >
            {loading ? 'Salvando...' : 'Criar short'}
          </button>
          <Link
            href="/shorts"
            className="rounded-[5px] border border-[#EAEAEA] px-4 py-2 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
          >
            Cancelar
          </Link>
        </div>
      </form>
    </div>
  )
}
