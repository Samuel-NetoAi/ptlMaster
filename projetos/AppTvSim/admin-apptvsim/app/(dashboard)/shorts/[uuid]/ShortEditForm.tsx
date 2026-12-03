'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import type { RelatedContentRef, ShortItem } from '@/types/short'
import { RelatedContentPicker } from '@/components/catalog/RelatedContentPicker'
import { Field } from '@/components/ui/Field'

export function ShortEditForm({ short }: { short: ShortItem }) {
  const router = useRouter()
  const [loading, setLoading] = useState(false)
  const [toggling, setToggling] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState<string | null>(null)
  const [relatedContent, setRelatedContent] = useState<RelatedContentRef | null>(short.related_content)

  const [form, setForm] = useState({
    title: short.title,
    synopsis: short.synopsis ?? '',
    creator: short.creator ?? '',
    hashtags: (short.hashtags ?? []).join(', '),
    video_ref: short.video_ref ?? '',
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
      const res = await fetch(`/api/admin/shorts/${short.id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          title: form.title,
          synopsis: form.synopsis || null,
          creator: form.creator || null,
          hashtags: form.hashtags
            ? form.hashtags.split(',').map((s) => s.trim()).filter(Boolean)
            : [],
          video_ref: form.video_ref || null,
          related_content: relatedContent?.id ?? null,
        }),
      })

      if (!res.ok) {
        const json = await res.json().catch(() => ({}))
        throw new Error(json?.error?.message ?? (res.status === 403 ? 'Você não tem permissão para esta ação.' : `Erro ${res.status}`))
      }

      setSuccess('Short atualizado.')
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao salvar.')
    } finally {
      setLoading(false)
    }
  }

  async function toggleActive() {
    setToggling(true)
    setError(null)
    setSuccess(null)
    const action = short.is_published ? 'deactivate' : 'activate'

    try {
      const res = await fetch(`/api/admin/shorts/${short.id}/${action}`, { method: 'PATCH' })
      if (!res.ok) throw new Error(`Erro ${res.status}`)
      setSuccess(short.is_published ? 'Short desativado.' : 'Short ativado.')
      router.refresh()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao alterar status.')
    } finally {
      setToggling(false)
    }
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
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
        />
      </Field>

      <Field label="Hashtags (separadas por vírgula)">
        <input
          value={form.hashtags}
          onChange={(e) => set('hashtags', e.target.value)}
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
        <RelatedContentPicker canalId={short.canal?.id ?? ''} value={relatedContent} onChange={setRelatedContent} />
        <p className="mt-1 text-[11px] text-[#787774]">
          Filme, série ou doc que este short é um recorte — vira o botão &quot;Play&quot; do rail do Explorar no app.
        </p>
      </Field>

      {error && <p className="text-[12.5px] text-[#9F2F2D]">{error}</p>}
      {success && <p className="text-[12.5px] text-[#346538]">{success}</p>}

      <div className="flex flex-wrap gap-3 pt-2">
        <button
          type="submit"
          disabled={loading}
          className="rounded-[5px] bg-[#111111] px-4 py-2 text-[13px] font-medium text-white hover:bg-[#333333] disabled:opacity-50 transition-colors"
        >
          {loading ? 'Salvando...' : 'Salvar alterações'}
        </button>
        <button
          type="button"
          onClick={toggleActive}
          disabled={toggling}
          className={`rounded-[5px] px-4 py-2 text-[13px] font-medium transition-colors disabled:opacity-50 ${
            short.is_published
              ? 'border border-[#F5D66B] text-[#956400] hover:bg-[#FBF3DB]'
              : 'border border-[#B7D6B2] text-[#346538] hover:bg-[#EDF3EC]'
          }`}
        >
          {toggling ? '...' : short.is_published ? 'Desativar' : 'Ativar'}
        </button>
        <Link
          href="/shorts"
          className="rounded-[5px] border border-[#EAEAEA] px-4 py-2 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
        >
          Voltar
        </Link>
      </div>
    </form>
  )
}
