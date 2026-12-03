'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { RelatedContentPicker } from '@/components/catalog/RelatedContentPicker'
import { useCanais } from '@/lib/useCanais'
import type { EditorialCategory } from '@/components/catalog/ContentCategories'

export default function CategoriesPage() {
  const { canais, loading: loadingCanais, error: canaisError } = useCanais()
  const [canal, setCanal] = useState('')
  const [rows, setRows] = useState<EditorialCategory[]>([])
  const [name, setName] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(false)
  const [message, setMessage] = useState('')
  const activeCanal = canal || canais[0]?.id || ''
  useEffect(() => {
    if (!activeCanal) return
    const controller = new AbortController()
    setLoading(true)
    setError('')
    setRows([])
    fetch(`/api/admin/categories?canal=${encodeURIComponent(activeCanal)}`, { signal: controller.signal })
      .then(async (res) => { if (!res.ok) throw new Error(); return res.json() })
      .then((body) => setRows(body.data))
      .catch(() => { if (!controller.signal.aborted) setError('Não foi possível carregar os carrosséis. Confira se a atualização do painel e da API foi implantada.') })
      .finally(() => { if (!controller.signal.aborted) setLoading(false) })
    return () => controller.abort()
  }, [activeCanal])
  async function save(category?: EditorialCategory) {
    setBusy(true); setError(''); setMessage('')
    try {
      const response = await fetch(`/api/admin/categories${category ? `/${category.uuid}` : ''}`, {
        method: category ? 'PUT' : 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(category ? { name: category.name, display_order: category.display_order, is_active: category.is_active, home_role: category.home_role ?? 'theme', ...(category.contents ? { content_uuids: category.contents.map((item) => item.id) } : {}) } : { canal: activeCanal, name, display_order: (rows.at(-1)?.display_order ?? 0) + 10, is_active: true, home_role: 'theme' }),
      })
      const body = await response.json()
      if (!response.ok) throw new Error(body?.error?.message ?? 'Não foi possível salvar a categoria.')
      setRows((current) => [...current.filter((row) => row.id !== body.data.id), body.data]
        .sort((a, b) => a.display_order - b.display_order || a.id - b.id))
      if (!category) setName('')
      setMessage('Carrossel salvo. Atualize a Home do app; a exibição também depende dos títulos publicados e das regras de variedade.')
    } catch (err) { setError(err instanceof Error ? err.message : 'Erro ao salvar.') }
    finally { setBusy(false) }
  }
  function edit(id: number, patch: Partial<EditorialCategory>) {
    setRows((current) => current.map((row) => row.id === id ? { ...row, ...patch } : row))
  }
  return <main className="max-w-3xl space-y-5">
    <Link href="/catalog" className="text-sm underline">← Catálogo</Link>
    <h1 className="text-xl font-bold">Carrosséis da Home</h1>
    <p className="text-sm text-[#787774]">Organize os carrosséis por ordem crescente e escolha os títulos abaixo, na sequência de exibição. Um título pode pertencer a várias categorias. Hero mostra até 3 títulos; Destaques até 8. A Home mostra até 2 temas com pelo menos 4 títulos e variedade real. Categorias vazias ou ocultas não aparecem. Filmes, séries e documentários são filtros.</p>
    <label className="block text-sm">Canal
      <select value={activeCanal} disabled={busy || loadingCanais} onChange={(e) => { setCanal(e.target.value); setMessage('') }}>
        {canais.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
      </select>
    </label>
    {canaisError && <p role="alert">{canaisError}</p>}
    {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
    {message && <p role="status" className="text-sm text-green-700">{message}</p>}
    {loading && <p>Carregando…</p>}
    <form className="flex gap-3" onSubmit={(e) => { e.preventDefault(); void save() }}>
      <input className="min-w-0 flex-1 rounded border border-[#E8E8E6] bg-white px-3 py-2" aria-label="Nome da nova categoria" required maxLength={100} value={name} onChange={(e) => setName(e.target.value)} placeholder="Nova categoria" />
      <button className="rounded bg-[#111111] px-4 py-2 text-sm text-white disabled:opacity-40" disabled={busy || loading || !!error || !activeCanal || !name.trim()} type="submit">Criar categoria</button>
    </form>
    {!loading && !error && activeCanal && rows.length === 0 && <p>Nenhum carrossel cadastrado neste canal.</p>}
    {rows.map((row) => <fieldset disabled={busy} key={row.id} className="flex flex-wrap items-end gap-3 rounded border border-[#E8E8E6] p-3">
      <label className="flex min-w-56 flex-col gap-1 text-sm">Nome<input className="rounded border border-[#E8E8E6] bg-white px-3 py-2" maxLength={100} value={row.name} onChange={(e) => edit(row.id, { name: e.target.value })} /></label>
      <label className="flex flex-col gap-1 text-sm">Função na Home<select value={row.home_role ?? 'theme'} onChange={(e) => edit(row.id, { home_role: e.target.value as EditorialCategory['home_role'] })}>
        <option value="hero">Destaque principal (Hero)</option>
        <option value="highlights">Destaques</option>
        <option value="theme">Tema</option>
        <option value="navigation">Somente navegação</option>
      </select></label>
      <label className="flex flex-col gap-1 text-sm">Ordem<input type="number" min={0} max={100000} value={row.display_order} onChange={(e) => edit(row.id, { display_order: Number(e.target.value) })} /></label>
      <label className="text-sm"><input type="checkbox" checked={row.is_active} onChange={(e) => edit(row.id, { is_active: e.target.checked })} />Visível</label>
      <div className="w-full space-y-3 border-t border-[#E8E8E6] pt-3">
        {row.contents === undefined ? <p role="alert">A API ainda não oferece a seleção de títulos. Atualize o backend antes de organizar este carrossel.</p> : <>
          <p className="text-sm font-medium">{row.contents.filter((item) => item.is_published).length} publicados · {row.contents.length} títulos selecionados</p>
          <p className="text-xs text-[#787774]">{!row.is_active ? 'Oculto na Home.' : row.home_role === 'navigation' ? 'Disponível na navegação por tipo; não cria uma linha na Home.' : row.home_role === 'theme' && row.contents.filter((item) => item.is_published).length < 4 ? 'Tema precisa de pelo menos 4 títulos publicados. Gêneros correspondentes também podem acrescentar títulos no app.' : 'Seleção elegível para avaliação no app; temas semelhantes podem ser omitidos e há limite de 2 temas.'}</p>
          <ol className="space-y-2">{row.contents.map((item, index) => <li key={item.id} className="flex flex-wrap items-center gap-2 rounded bg-[#F7F6F3] p-2 text-sm">
            <span>{index + 1}.</span><Link className="flex-1 underline" href={`/catalog/${item.id}`}>{item.title}</Link>
            <span>{item.is_published === undefined ? 'A confirmar ao salvar' : item.is_published ? 'Publicado' : 'Rascunho'}</span>
            <button className="rounded border border-[#E8E8E6] px-3 py-1 disabled:opacity-30" type="button" aria-label={`Subir ${item.title}`} disabled={index === 0} onClick={() => {
              const items = [...row.contents!]; [items[index - 1], items[index]] = [items[index], items[index - 1]]; edit(row.id, { contents: items })
            }}>↑</button>
            <button className="rounded border border-[#E8E8E6] px-3 py-1 disabled:opacity-30" type="button" aria-label={`Descer ${item.title}`} disabled={index === row.contents!.length - 1} onClick={() => {
              const items = [...row.contents!]; [items[index + 1], items[index]] = [items[index], items[index + 1]]; edit(row.id, { contents: items })
            }}>↓</button>
            <button className="rounded border border-[#E8E8E6] px-3 py-1" type="button" onClick={() => edit(row.id, { contents: row.contents!.filter((entry) => entry.id !== item.id) })}>Remover da seleção</button>
          </li>)}</ol>
          <RelatedContentPicker canalId={activeCanal} value={null} onChange={(item) => {
            if (item && !row.contents!.some((entry) => entry.id === item.id)) edit(row.id, { contents: [...row.contents!, item] })
          }} />
          <p className="text-xs text-[#787774]">Adicionar ou remover aqui altera apenas este carrossel. Salve para aplicar. O estado de publicação é confirmado após salvar.</p>
        </>}
      </div>
      <button className="rounded bg-[#111111] px-4 py-2 text-sm text-white disabled:opacity-40" type="button" disabled={busy || !row.name.trim()} onClick={() => void save(row)}>Salvar</button>
    </fieldset>)}
  </main>
}
