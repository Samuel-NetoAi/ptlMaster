import type { CanalRef } from './content'

export interface RelatedContentRef {
  id: string
  title: string
  type: string
  thumbnail_url: string | null
}

export interface ShortItem {
  id: string
  title: string
  synopsis: string
  creator: string | null
  hashtags: string[]
  thumbnail_url: string | null
  video_ref: string | null
  is_published: boolean
  feed_order: number | null
  canal: CanalRef | null
  related_content: RelatedContentRef | null
  deleted_at: string | null
  updated_at: string | null
}

export interface ShortListResponse {
  data: ShortItem[]
  meta: {
    total: number
    per_page: number
    current_page: number
    last_page: number
  }
}
