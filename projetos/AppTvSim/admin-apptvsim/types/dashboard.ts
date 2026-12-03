export interface DashboardData {
  // Ausentes (null) para editor/viewer — métrica global de usuários não é
  // particionada por canal (ver AdminDashboardController::index).
  users: {
    total: number
    dau: number
    mau: number
    new_last_7d: number
    new_last_30d: number
  } | null
  content: {
    total_minutes_watched: number
    total_views: number
    total_published: number
  }
  top_content: TopContentItem[]
  trending: TopContentItem[]
  registrations_chart: ChartPoint[] | null
  views_chart: ChartPoint[]
}

export interface TopContentItem {
  id?: string
  title: string
  views?: number
  score?: number
}

export interface ChartPoint {
  date: string
  count: number
}
