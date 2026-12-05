'use client'

import { useEffect, useId, useRef, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { useTranslations } from 'next-intl'
import { cn } from '@/lib/utils'

/**
 * The panel's modal dialog: the browser's own <dialog>, so the page behind is
 * out of reach, the focus stays inside and Escape closes it; the focus goes
 * back to what opened it. Shown while `open`; `onClose` is told when the
 * admin closes it (Escape, the close button), unless `busy`. A browser may
 * still close it while busy (a second Escape cannot be refused): `onClose`
 * is told then too, so the page's state follows what is on screen, and an
 * action that is running reports its result to the page, not to the dialog.
 * A dialog with steps passes `step`: when it changes, the focus goes to the
 * title, which then names the step (the control that had the focus is gone).
 */
export function Dialog({
  open,
  title,
  tone = 'default',
  busy = false,
  step,
  onClose,
  children,
}: {
  open: boolean
  title: string
  tone?: 'default' | 'danger'
  busy?: boolean
  step?: string
  onClose: () => void
  children: ReactNode
}) {
  const t = useTranslations('admin.user')
  const ref = useRef<HTMLDialogElement>(null)
  const titleRef = useRef<HTMLHeadingElement>(null)
  const shownStep = useRef(step)
  const id = useId()
  const latest = useRef({ open, onClose })
  useEffect(() => {
    latest.current = { open, onClose }
  })

  useEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    if (open && !dialog.open) dialog.showModal()
    if (!open && dialog.open) dialog.close()
  }, [open])

  useEffect(() => {
    if (shownStep.current === step) return
    shownStep.current = step
    if (open) titleRef.current?.focus()
  }, [step, open])

  return (
    <dialog
      ref={ref}
      aria-labelledby={id}
      onCancel={(e) => {
        e.preventDefault()
        if (!busy) onClose()
      }}
      // Closed by the browser itself while the page still has it open.
      onClose={() => latest.current.open && latest.current.onClose()}
      className="m-auto w-[min(32rem,calc(100vw-2rem))] rounded-[20px] border border-border/70 bg-card p-0 text-foreground shadow-card backdrop:bg-foreground/40"
    >
      {open && (
        <div className="flex flex-col gap-4 p-6">
          <div className="flex items-start justify-between gap-3">
            <h2 ref={titleRef} id={id} tabIndex={-1} className={cn('text-xl font-bold leading-snug outline-none', tone === 'danger' && 'text-destructive')}>
              {title}
            </h2>
            <button type="button" onClick={onClose} disabled={busy} className="-m-2 inline-flex size-11 shrink-0 items-center justify-center rounded-xl hover:bg-secondary disabled:opacity-50">
              <X aria-hidden className="size-5" />
              <span className="sr-only">{t('cancel')}</span>
            </button>
          </div>
          {children}
        </div>
      )}
    </dialog>
  )
}
