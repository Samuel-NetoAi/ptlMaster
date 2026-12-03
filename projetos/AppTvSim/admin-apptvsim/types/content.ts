export type ContentType = 'movie' | 'series' | 'doc' | 'short' | 'miniseries'
export type ContentRating = 'L' | '10' | '12' | '14' | '16' | '18'

export interface CanalRef {
  id: string
  name: string
}

export interface ContentItem {
  id: string
  title: string
  type: ContentType
  thumbnail_url: string | null
  release_year: number
  is_premium: boolean
  is_published: boolean
  video_ref: string | null
  canal: CanalRef | null
  deleted_at: string | null
  updated_at: string | null
}

export interface ContentDetail extends ContentItem {
  synopsis: string
  banner_url: string | null
  duration_minutes: number | null
  rating: ContentRating | null
  category_ids?: number[]
  genres: string[]
  cast: string[]
  director: string | null
  participants: string[]
  producers: string[]
  production_company: string | null
  rating_descriptors: string[]
  rating_reason: string | null
  seasons: SeasonDetail[]
}

export interface SeasonDetail {
  id: string
  number: number
  title: string | null
  release_year: number | null
  deleted_at: string | null
  episodes: EpisodeDetail[]
}

export interface EpisodeDetail {
  id: string
  number: number
  title: string
  synopsis: string
  duration_minutes: number | null
  thumbnail_url: string | null
  video_ref: string | null
  deleted_at: string | null
}

export interface PaginatedMeta {
  total: number
  per_page: number
  current_page: number
  last_page: number
}

export interface ContentListResponse {
  data: ContentItem[]
  meta: PaginatedMeta
}
