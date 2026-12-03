import { ScheduleManager } from './ScheduleManager'
import { adminFetch } from '@/lib/adminFetch'
import type { Canal, CanalListResponse } from '@/types/canal'

async function fetchCanais(): Promise<Canal[]> {
  const json = await adminFetch<CanalListResponse>('/canais', { data: [] })
  return json.data
}

export default async function SchedulePage() {
  const canais = await fetchCanais()

  return <ScheduleManager canais={canais} />
}
