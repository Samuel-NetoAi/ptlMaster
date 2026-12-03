'use client'

import { createContext, useCallback, useContext, useRef, useState, type ReactNode } from 'react'

interface ConfirmOptions {
  title?: string
  message: string
  confirmLabel?: string
  cancelLabel?: string
  tone?: 'danger' | 'default'
}

type ConfirmFn = (options: ConfirmOptions | string) => Promise<boolean>

const ConfirmContext = createContext<ConfirmFn | null>(null)

/**
 * Substitui window.confirm() pelo diálogo custom abaixo — mesma API
 * (Promise<boolean>), mas estilizado como o resto do painel em vez de um
 * alert nativo do navegador.
 */
export function useConfirm(): ConfirmFn {
  const ctx = useContext(ConfirmContext)
  if (!ctx) throw new Error('useConfirm deve ser usado dentro de ConfirmDialogProvider')
  return ctx
}

export function ConfirmDialogProvider({ children }: { children: ReactNode }) {
  const [options, setOptions] = useState<ConfirmOptions | null>(null)
  const resolverRef = useRef<((value: boolean) => void) | null>(null)

  const confirmDialog = useCallback<ConfirmFn>((opts) => {
    const normalized = typeof opts === 'string' ? { message: opts } : opts
    setOptions(normalized)
    return new Promise<boolean>((resolve) => {
      resolverRef.current = resolve
    })
  }, [])

  function resolve(value: boolean) {
    resolverRef.current?.(value)
    resolverRef.current = null
    setOptions(null)
  }

  return (
    <ConfirmContext.Provider value={confirmDialog}>
      {children}
      {options && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 px-4"
          onClick={() => resolve(false)}
        >
          <div
            role="alertdialog"
            aria-modal="true"
            className="w-full max-w-sm rounded-lg border border-[#EAEAEA] bg-white p-5 shadow-xl"
            onClick={(e) => e.stopPropagation()}
          >
            {options.title && <h2 className="text-[15px] font-semibold text-[#111111]">{options.title}</h2>}
            <p className={`text-[13px] leading-5 text-[#787774] ${options.title ? 'mt-1.5' : ''}`}>{options.message}</p>
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => resolve(false)}
                className="rounded-[5px] border border-[#EAEAEA] px-3.5 py-1.5 text-[13px] font-medium text-[#787774] hover:bg-[#F0F0EE] transition-colors"
              >
                {options.cancelLabel ?? 'Cancelar'}
              </button>
              <button
                type="button"
                onClick={() => resolve(true)}
                autoFocus
                className={`rounded-[5px] px-3.5 py-1.5 text-[13px] font-medium text-white transition-colors ${
                  options.tone === 'danger' ? 'bg-[#9F2F2D] hover:bg-[#7A2422]' : 'bg-[#111111] hover:bg-[#333333]'
                }`}
              >
                {options.confirmLabel ?? 'Confirmar'}
              </button>
            </div>
          </div>
        </div>
      )}
    </ConfirmContext.Provider>
  )
}
