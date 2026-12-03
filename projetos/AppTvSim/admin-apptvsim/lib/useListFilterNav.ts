'use client'

import { useRouter, usePathname } from 'next/navigation'

/**
 * Navega pra mesma rota com uma nova combinação de filtros na querystring —
 * chaves com valor undefined/vazio somem da URL (o que também zera a
 * paginação, já que "page" nunca é passado por quem filtra). Usado pelos
 * filtros de lista (Catálogo/Shorts/Usuários) pra trocar o antigo
 * `<form method="GET">` com botão "Filtrar" por navegação direta — mesmo
 * idioma de busca-com-debounce que os pickers (RelatedContentPicker,
 * VideoPicker) já usavam.
 */
export function useListFilterNav() {
  const router = useRouter()
  const pathname = usePathname()

  return function navigate(params: Record<string, string | undefined>) {
    const qs = new URLSearchParams()
    Object.entries(params).forEach(([key, value]) => {
      if (value) qs.set(key, value)
    })
    const query = qs.toString()
    router.push(query ? `${pathname}?${query}` : pathname)
  }
}
