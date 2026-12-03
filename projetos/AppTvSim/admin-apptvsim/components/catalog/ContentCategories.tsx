'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import type { RelatedContentRef } from '@/types/short'

export interface EditorialCategory {
  id: number
  uuid: string
  name: string
  slug: string
  display_order: number
  is_active: boolean
  contents?: (RelatedContentRef & { is_published?: boolean })[]
  home_role?: 'hero' | 'highlights' | 'theme' | 'navigation'
}

export function ContentCategories({ canal, selected, onChange }: {
  canal: string
  selected: number[]
  onChange: (ids: number[]) => void
}) {
  const [categories, setCategories] = useState<EditorialCategory[]>([])
  const [error, setError] = useState(false)
  const [loading, setLoading] = useState(false)
  useEffect(() => {
    if (!canal) return
    const controller = new AbortController()
    setLoading(true)
    setError(false)
    setCategories([])
    fetch(`/api/admin/categories?canal=${encodeURIComponent(canal)}`, { signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw new Error('categories')
        return response.json()
      })
      .then((body) => setCategories(body.data))
      .catch(() => { if (!controller.signal.aborted) setError(true) })
      .finally(() => { if (!controller.signal.aborted) setLoading(false) })
    return () => controller.abort()
  }, [canal])
  return <section className="space-y-2 rounded border border-[#E8E8E6] p-3">
    <p className="text-sm font-medium">Carrosséis editoriais</p>
    <p className="text-xs text-[#787774]">Selecione várias categorias. O tipo e os gêneros também organizam o título automaticamente.</p>
    {loading && <p className="text-xs">Carregando categorias…</p>}
    {error && <p role="alert" className="text-xs text-red-700">Não foi possível carregar as categorias. As seleções existentes serão preservadas.</p>}
    {!loading && !error && categories.length === 0 && <p className="text-xs">Nenhuma categoria cadastrada neste canal.</p>}
    {categories.map((category) => <label key={category.id} className="flex items-center gap-2 text-sm">
      <input type="checkbox" checked={selected.includes(category.id)} onChange={(event) => onChange(event.target.checked
        ? [...selected, category.id] : selected.filter((id) => id !== category.id))} />
      {category.name}{!category.is_active && ' (oculta)'}
    </label>)}
    <Link href="/catalog/categories" className="inline-block text-xs underline">Organizar categorias e ordem dos carrosséis</Link>
  </section>
}
