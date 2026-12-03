export type VideoLibraryStatus = 'queued' | 'processing' | 'ready' | 'error'

export interface VideoLibraryLink {
  type: 'content' | 'episode'
  uuid: string
  title: string
  /** Filme/Série/Doc/etc para content; "Série T1E2" para episode. */
  context: string
}

export interface VideoLibraryItem {
  id: string
  title: string
  status: VideoLibraryStatus
  duration_seconds: number | null
  width: number | null
  height: number | null
  poster_url: string | null
  created_at: string | null
  organized: boolean
  linked_to: VideoLibraryLink[]
}

export interface VideoLibraryMeta {
  total: number
  per_page: number
  current_page: number
  last_page: number
}

export interface VideoLibraryResponse {
  data: VideoLibraryItem[]
  meta: VideoLibraryMeta
}
