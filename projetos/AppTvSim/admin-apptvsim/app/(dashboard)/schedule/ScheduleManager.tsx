'use client'

import { useCallback, useEffect, useMemo, useState } from 'react'
import { useRouter } from 'next/navigation'
import { useAdminUser } from '@/contexts/AdminUserContext'
import { useConfirm } from '@/components/ui/ConfirmDialog'
import type { Canal } from '@/types/canal'
import type { Horario, HorarioListResponse } from '@/types/horario'
import { BlockForm } from './BlockForm'

const DAY_LABELS = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'] as const

async function responseError(response: Response, fallback: string): Promise<string> {
  const json = await response.json().catch(() => null)
  return json?.error?.message ?? fallback
}

function blockTitle(horario: Horario): string {
  if (horario.type === 'comercial') return 'Intervalo comercial'
  if (horario.content) return horario.content.title
  if (horario.episode) {
    const series = horario.episode.series_title ?? 'Série'
    const season = horario.episode.season_number ?? '—'
    return `${series} T${season}E${horario.episode.number} — ${horario.episode.title}`
  }
  return 'Conteúdo indisponível'
}

export function ScheduleManager({ canais }: { canais: Canal[] }) {
  const router = useRouter()
  const confirmDialog = useConfirm()
  const { user } = useAdminUser()
  const canEdit = user.admin_role === 'super_admin' || user.admin_role === 'editor'
  const [canalId, setCanalId] = useState(canais.length === 1 ? canais[0].id : '')
  // Valor inicial determinístico evita divergência de hidratação entre o
  // fuso do servidor e o navegador; logo após montar, usa o dia local real.
  const [day, setDay] = useState(0)
  const [horarios, setHorarios] = useState<Horario[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [showNewForm, setShowNewForm] = useState(false)
  const [editingId, setEditingId] = useState<string | null>(null)
  const [deletingId, setDeletingId] = useState<string | null>(null)

  const loadSchedule = useCallback(async (selectedCanal: string, signal?: AbortSignal) => {
    if (!selectedCanal) {
      setHorarios([])
      setError(null)
      return
    }

    setLoading(true)
    setError(null)
    try {
      const qs = new URLSearchParams({ canal: selectedCanal })
      const response = await fetch(`/api/admin/horarios?${qs.toString()}`, {
        cache: 'no-store',
        signal,
      })
      if (!response.ok) {
        throw new Error(await responseError(response, `Erro ${response.status} ao carregar a grade.`))
      }
      const json: HorarioListResponse = await response.json()
      setHorarios(json.data)
    } catch (caught) {
      if (!signal?.aborted) {
        setHorarios([])
        setError(caught instanceof Error ? caught.message : 'Não foi possível carregar a grade.')
      }
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [])

  useEffect(() => {
    setDay(new Date().getDay())
  }, [])

  useEffect(() => {
    const controller = new AbortController()
    void loadSchedule(canalId, controller.signal)
    return () => controller.abort()
  }, [canalId, loadSchedule])

  const selectedCanal = canais.find((canal) => canal.id === canalId)
  const dayBlocks = useMemo(
    () => horarios.filter((horario) => horario.day_of_week === day),
    [day, horarios],
  )

  function selectCanal(nextCanalId: string) {
    setCanalId(nextCanalId)
    setEditingId(null)
    setShowNewForm(false)
  }

  function selectDay(nextDay: number) {
    setDay(nextDay)
    setEditingId(null)
    setShowNewForm(false)
  }

  async function afterMutation() {
    setEditingId(null)
    setShowNewForm(false)
    await loadSchedule(canalId)
    router.refresh()
  }

  async function deleteBlock(horario: Horario) {
    const confirmed = await confirmDialog({
      title: 'Excluir bloco da grade?',
      message: `${horario.start_time}–${horario.end_time} — ${blockTitle(horario)}`,
      confirmLabel: 'Excluir',
      tone: 'danger',
    })
    if (!confirmed) return

    setDeletingId(horario.id)
    setError(null)
    try {
      const response = await fetch(`/api/admin/horarios/${horario.id}`, { method: 'DELETE' })
      if (!response.ok) {
        throw new Error(await responseError(response, `Erro ${response.status} ao excluir o bloco.`))
      }
      await afterMutation()
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : 'Não foi possível excluir o bloco.')
    } finally {
      setDeletingId(null)
    }
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <h1 className="text-[22px] font-bold tracking-tight text-[#111111]">Grade Ao Vivo</h1>
          <p className="mt-0.5 text-[13px] text-[#787774]">
            Monte a programação semanal recorrente do canal.
          </p>
        </div>
        {canais.length > 1 && (
          <label className="flex items-center gap-2 text-[12.5px] font-medium text-[#787774]">
            Canal
            <select value={canalId} onChange={(event) => selectCanal(event.target.value)}>
              <option value="">Selecione um canal</option>
              {canais.map((canal) => (
                <option key={canal.id} value={canal.id}>{canal.name}</option>
              ))}
            </select>
          </label>
        )}
      </div>

      {canais.length === 0 ? (
        <EmptyState message="Nenhum canal disponível para montar a grade." />
      ) : !canalId ? (
        <EmptyState message="Selecione um canal para visualizar e editar a grade." />
      ) : (
        <div className="space-y-4">
          {canais.length === 1 && selectedCanal && (
            <p className="text-[12.5px] font-medium text-[#787774]">Canal: {selectedCanal.name}</p>
          )}

          <div className="flex gap-1 overflow-x-auto border-b border-[#EAEAEA]">
            {DAY_LABELS.map((label, index) => (
              <DayTab
                key={label}
                label={label}
                active={day === index}
                onClick={() => selectDay(index)}
              />
            ))}
          </div>

          {error && (
            <div className="flex items-center justify-between gap-4 rounded-[5px] border border-[#F5C2C0] bg-[#FDEBEC] px-3 py-2 text-[12.5px] text-[#9F2F2D]">
              <span>{error}</span>
              <button
                type="button"
                onClick={() => void loadSchedule(canalId)}
                className="shrink-0 font-medium underline underline-offset-2"
              >
                Tentar novamente
              </button>
            </div>
          )}

          <div className="overflow-hidden rounded-lg border border-[#EAEAEA] bg-white">
            {loading ? (
              <p className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">Carregando programação…</p>
            ) : (
              <div className="divide-y divide-[#EAEAEA]">
                {dayBlocks.map((horario) =>
                  editingId === horario.id ? (
                    <div key={horario.id} className="p-3">
                      <BlockForm
                        canalId={canalId}
                        day={day}
                        horario={horario}
                        onSaved={afterMutation}
                        onCancel={() => setEditingId(null)}
                      />
                    </div>
                  ) : (
                    <ScheduleRow
                      key={horario.id}
                      horario={horario}
                      canEdit={canEdit}
                      deleting={deletingId === horario.id}
                      onEdit={() => {
                        setShowNewForm(false)
                        setEditingId(horario.id)
                      }}
                      onDelete={() => void deleteBlock(horario)}
                    />
                  ),
                )}

                {dayBlocks.length === 0 && !showNewForm && (
                  <p className="px-4 py-10 text-center text-[13px] text-[#ACACAC]">
                    Nenhum bloco cadastrado para {DAY_LABELS[day].toLowerCase()}.
                  </p>
                )}

                {showNewForm && (
                  <div className="p-3">
                    <BlockForm
                      canalId={canalId}
                      day={day}
                      onSaved={afterMutation}
                      onCancel={() => setShowNewForm(false)}
                    />
                  </div>
                )}
              </div>
            )}
          </div>

          {canEdit && !loading && !showNewForm && (
            <button
              type="button"
              onClick={() => {
                setEditingId(null)
                setShowNewForm(true)
              }}
              className="rounded-[5px] border border-[#EAEAEA] px-3 py-1.5 text-[12px] font-medium text-[#787774] transition-colors hover:bg-[#F7F6F3]"
            >
              + Adicionar bloco
            </button>
          )}
        </div>
      )}
    </div>
  )
}

function DayTab({ label, active, onClick }: { label: string; active: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`-mb-px shrink-0 border-b-2 px-3.5 py-2 text-[13px] font-medium transition-colors ${
        active
          ? 'border-[#111111] text-[#111111]'
          : 'border-transparent text-[#787774] hover:text-[#111111]'
      }`}
    >
      {label}
    </button>
  )
}

function ScheduleRow({
  horario,
  canEdit,
  deleting,
  onEdit,
  onDelete,
}: {
  horario: Horario
  canEdit: boolean
  deleting: boolean
  onEdit: () => void
  onDelete: () => void
}) {
  const thumbnail = horario.content?.thumbnail_url ?? horario.episode?.thumbnail_url

  return (
    <div className="flex items-center gap-3 px-4 py-3 transition-colors hover:bg-[#FAFAF8]">
      <p className="w-28 shrink-0 font-mono text-[12px] font-medium text-[#787774]">
        {horario.start_time}–{horario.end_time}
      </p>
      {thumbnail ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={thumbnail} alt="" className="h-11 w-[70px] shrink-0 rounded object-cover" />
      ) : (
        <div className="h-11 w-[70px] shrink-0 rounded bg-[#F0F0EE]" aria-hidden="true" />
      )}
      <p
        className={`min-w-0 flex-1 truncate text-[13px] ${
          horario.type === 'comercial' ? 'italic text-[#787774]' : 'font-medium text-[#111111]'
        }`}
      >
        {blockTitle(horario)}
      </p>
      {canEdit && (
        <div className="flex shrink-0 items-center gap-3">
          <button
            type="button"
            onClick={onEdit}
            disabled={deleting}
            className="text-[12px] font-medium text-[#787774] transition-colors hover:text-[#111111] disabled:opacity-50"
          >
            Editar
          </button>
          <button
            type="button"
            onClick={onDelete}
            disabled={deleting}
            className="text-[12px] font-medium text-[#9F2F2D] transition-colors hover:text-[#7A2422] disabled:opacity-50"
          >
            {deleting ? 'Excluindo…' : 'Excluir'}
          </button>
        </div>
      )}
    </div>
  )
}

function EmptyState({ message }: { message: string }) {
  return (
    <div className="rounded-lg border border-[#EAEAEA] bg-white px-4 py-12 text-center text-[13px] text-[#ACACAC]">
      {message}
    </div>
  )
}
