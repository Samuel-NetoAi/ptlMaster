import { useCallback, useEffect, useState } from 'react'
import type { Canal, CanalListResponse } from '@/types/canal'

/**
 * Canais em que o admin autenticado pode escrever — alimenta o seletor de
 * canal nos formulários de criação de conteúdo/short. Ver GET /admin/canais
 * (CanalController::adminIndex).
 */
export function useCanais() {
  const [canais, setCanais] = useState<Canal[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async (signal?: AbortSignal) => {
    setLoading(true)
    setError(null)
      try {
        const res = await fetch('/api/admin/canais', { cache: 'no-store', signal })
        if (!res.ok) throw new Error(`Erro ${res.status}`)
        const json: CanalListResponse = await res.json()
        setCanais(json.data)
      } catch {
        if (!signal?.aborted) setError('Não foi possível carregar os canais.')
      } finally {
        if (!signal?.aborted) setLoading(false)
      }
  }, [])

  useEffect(() => {
    const controller = new AbortController()
    void load(controller.signal)
    return () => controller.abort()
  }, [load])

  return { canais, loading, error, reload: load }
}
