'use client'

import { useEffect, useRef, useState } from 'react'
import Hls from 'hls.js'

interface Props {
  videoRef: string
}

/**
 * Preview via <video> + hls.js, apontando pra URL que o Laravel resolve
 * (GET /api/admin/videos/{id}/preview) — não monta iframe nem depende de
 * libraryId de provider nenhum. O provider ativo decide a URL de verdade;
 * este componente só toca o que vier.
 */
export function VideoPreviewButton({ videoRef }: Props) {
  const [open, setOpen] = useState(false)
  const [previewUrl, setPreviewUrl] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const videoElRef = useRef<HTMLVideoElement | null>(null)
  const hlsRef = useRef<Hls | null>(null)

  async function handleOpen() {
    setOpen(true)
    setError(null)
    setPreviewUrl(null)
    setLoading(true)

    try {
      const res = await fetch(`/api/admin/videos/${encodeURIComponent(videoRef)}/preview`)
      if (!res.ok) throw new Error(`Erro ${res.status}`)
      const { data } = await res.json()
      if (!data?.preview_url) throw new Error('Provider não retornou URL de preview.')
      setPreviewUrl(data.preview_url)
    } catch {
      setError('Não foi possível carregar o preview.')
    } finally {
      setLoading(false)
    }
  }

  function handleClose() {
    setOpen(false)
    hlsRef.current?.destroy()
    hlsRef.current = null
    setPreviewUrl(null)
  }

  useEffect(() => {
    const video = videoElRef.current
    if (!previewUrl || !video) return

    if (video.canPlayType('application/vnd.apple.mpegurl')) {
      video.src = previewUrl
    } else if (Hls.isSupported()) {
      const hls = new Hls()
      hls.loadSource(previewUrl)
      hls.attachMedia(video)
      hlsRef.current = hls
    } else {
      setError('Este navegador não suporta reprodução HLS.')
    }

    return () => {
      hlsRef.current?.destroy()
      hlsRef.current = null
    }
  }, [previewUrl])

  return (
    <>
      <button
        onClick={handleOpen}
        title="Preview do vídeo"
        className="inline-flex items-center gap-1 rounded border border-[#EAEAEA] px-2 py-0.5 text-[11px] text-[#787774] transition-colors hover:bg-[#F0F0EE]"
      >
        ▶
      </button>

      {open && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/80"
          onClick={handleClose}
        >
          <div
            className="relative w-full max-w-3xl"
            onClick={(e) => e.stopPropagation()}
          >
            <button
              onClick={handleClose}
              className="absolute -top-7 right-0 text-sm text-white/60 hover:text-white"
            >
              ✕ Fechar
            </button>
            <div className="aspect-video w-full overflow-hidden rounded-lg bg-black flex items-center justify-center">
              {loading && <p className="text-sm text-white/60">Carregando…</p>}
              {error && <p className="text-sm text-red-400">{error}</p>}
              <video
                ref={videoElRef}
                className={previewUrl ? 'h-full w-full' : 'hidden'}
                controls
                autoPlay
                muted
              />
            </div>
          </div>
        </div>
      )}
    </>
  )
}
