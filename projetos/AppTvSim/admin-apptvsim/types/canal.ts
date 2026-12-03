export interface Canal {
  id: string
  slug: string
  name: string
  logo_url: string | null
  header_logo_url: string | null
  color: string | null
  tagline: string | null
  display_order: number
  is_active: boolean
  featured_in_launcher: boolean
  theme_version?: number | null
}

export interface CanalListResponse {
  data: Canal[]
}

export interface ChannelThemeTokens {
  primary: string
  secondary: string
  background: string
  surface: string
  text_primary: string
  text_secondary: string
  border: string
  on_primary: string
  indicator: string
}

export interface ChannelThemeLayout {
  template: 'tv-sim-brasil'
  schema_version: number
  home_order: Array<'hero' | 'exclusives' | 'topTen' | 'continueWatching'>
}

export interface ChannelThemeBase {
  source: 'template' | 'generated' | 'manual'
  representative_color: string | null
  tokens: ChannelThemeTokens
  layout: ChannelThemeLayout
}

export interface ChannelThemeVersion extends ChannelThemeBase {
  id: string
  version: number
  status: 'draft' | 'published' | 'archived'
  published_at: string | null
  updated_at: string | null
}

export interface ChannelThemeWorkspace {
  canal: Canal
  template: ChannelThemeBase
  draft: ChannelThemeVersion | null
  published: ChannelThemeVersion | null
}

export interface ChannelThemeWorkspaceResponse {
  data: ChannelThemeWorkspace
}
