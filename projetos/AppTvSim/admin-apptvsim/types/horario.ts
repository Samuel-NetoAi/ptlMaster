export type HorarioType = 'conteudo' | 'comercial'

export interface HorarioContent {
  id: string
  title: string
  type: 'movie' | 'doc' | 'short'
  thumbnail_url: string | null
}

export interface HorarioEpisode {
  id: string
  content_id: string
  title: string
  number: number
  thumbnail_url: string | null
  series_title: string | null
  season_number: number | null
}

export interface Horario {
  id: string
  type: HorarioType
  day_of_week: number
  start_time: string
  end_time: string
  content: HorarioContent | null
  episode: HorarioEpisode | null
  is_active: boolean
  updated_at: string | null
}

export interface HorarioListResponse {
  data: Horario[]
}

export interface HorarioEpisodeSearchItem {
  id: string
  title: string
  video_ref: string | null
  series_title: string | null
  season_number: number | null
  number: number
}

export interface HorarioEpisodeSearchResponse {
  data: HorarioEpisodeSearchItem[]
}

export type HorarioEpisodeSelection = Pick<
  HorarioEpisode,
  'id' | 'title' | 'number' | 'thumbnail_url' | 'series_title' | 'season_number'
>
