'use client'

import { useId, type ComponentProps, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { ChartNoAxesColumn, CircleCheck, Info, RotateCw, type LucideIcon } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

/** The page behind the panel: the design's soft lavender wash. */
export const BACKDROP = 'bg-[linear-gradient(135deg,var(--lilac)_0%,var(--background)_45%,var(--secondary)_100%)]'

/** The mark, the name and the "Admin" tag (the approved design's top left). */
export function Brand() {
  const t = useTranslations('admin.shell')
  return (
    <p className="flex items-center gap-2.5">
      <img src="/logo.png" alt="" width={36} height={36} className="size-9 rounded-[10px]" />
      <span className="text-[22px] font-extrabold tracking-tight text-primary">Lookly</span>
      <span className="rounded-full bg-secondary px-2.5 py-0.5 text-sm font-semibold text-primary">{t('brandTag')}</span>
    </p>
  )
}

/** The panel's card surface (the approved design: white, round, a soft violet shadow). */
export const CARD = 'rounded-[20px] border border-border/70 bg-card shadow-card'

/** The panel's card: a titled region (its title is its accessible name), with the design's icon before the title. */
export function Card({ title, icon: Icon, children, className }: { title: string; icon?: LucideIcon; children: ReactNode; className?: string }) {
  const id = useId()
  return (
    <section aria-labelledby={id} className={cn(CARD, 'flex h-full min-w-0 flex-col gap-4 p-5', className)}>
      <div className="flex min-w-0 items-center gap-2.5">
        {Icon && <Icon aria-hidden className="size-6 shrink-0 text-primary" strokeWidth={1.75} />}
        <h2 id={id} className="text-[17px] font-bold leading-snug tracking-tight">
          {title}
        </h2>
      </div>
      {children}
    </section>
  )
}

const PILL_TONES = {
  success: 'bg-success-soft text-success',
  warning: 'bg-warning-soft text-warning',
  danger: 'bg-destructive-soft text-destructive',
  primary: 'bg-secondary text-primary',
  muted: 'bg-skeleton text-muted-foreground',
} as const

export type PillTone = keyof typeof PILL_TONES

/** A small rounded tag: a state, a share, a change. */
export function Pill({ tone, children, className, testId }: { tone: PillTone; children: ReactNode; className?: string; testId?: string }) {
  return (
    <span data-testid={testId} className={cn('inline-flex items-center gap-1 whitespace-nowrap rounded-full px-2.5 py-0.5 text-sm font-semibold', PILL_TONES[tone], className)}>
      {children}
    </span>
  )
}

/** A small grey line with an info icon under a card's figures. */
export function Note({ children }: { children: ReactNode }) {
  return (
    <p className="flex items-start gap-2 text-[13px] text-muted-foreground">
      <Info aria-hidden className="mt-0.5 size-4 shrink-0" />
      <span>{children}</span>
    </p>
  )
}

/** "Hozircha ma’lumot yo‘q" (story 18): nothing measured yet, not zeros as if measured. */
export function NoData({ className }: { className?: string }) {
  const t = useTranslations('admin.errors')
  return <p className={cn('text-sm text-muted-foreground', className)}>{t('noData')}</p>
}

/** A card with nothing to show yet: the same words, centred in the card's space so a row of cards stays even. */
export function EmptyState({ icon: Icon = ChartNoAxesColumn }: { icon?: LucideIcon }) {
  const t = useTranslations('admin.errors')
  return (
    <div className="flex flex-1 flex-col items-center justify-center gap-3 py-8 text-center">
      <span aria-hidden className="inline-flex size-12 items-center justify-center rounded-2xl bg-secondary text-primary">
        <Icon className="size-6" />
      </span>
      <p className="text-sm text-muted-foreground">{t('noData')}</p>
    </div>
  )
}

/** A failed load with "Qayta urinish" (story 30); without `onRetry` when trying again cannot help (a 404). */
export function LoadError({ message, onRetry, className }: { message: string; onRetry?: () => void; className?: string }) {
  const t = useTranslations('admin.errors')
  return (
    <div role="alert" className={cn('flex flex-wrap items-center justify-between gap-3 rounded-lg border border-destructive/30 bg-destructive-soft px-4 py-3', className)}>
      <div className="min-w-0">
        <p className="font-semibold text-destructive">{t('loadFailed')}</p>
        <p className="text-sm text-muted-foreground">{message}</p>
      </div>
      {onRetry && (
        <Button variant="outline" className="h-11 px-4" onClick={onRetry}>
          <RotateCw aria-hidden />
          {t('retry')}
        </Button>
      )}
    </div>
  )
}

/** A grey block standing in for content that is loading. */
export function Skeleton({ className }: { className?: string }) {
  return <div aria-hidden className={cn('animate-pulse rounded-lg bg-skeleton motion-reduce:animate-none', className)} />
}

/** A labelled text field of the panel's forms; its error is read with it. */
export function Field({ label, hint, className, ...input }: { label: string; hint?: string } & ComponentProps<'input'>) {
  const id = useId()
  const hintId = hint ? `${id}-hint` : undefined
  return (
    <div className={cn('flex flex-col gap-1.5', className)}>
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      <input
        id={id}
        className="h-11 w-full rounded-lg border border-input bg-card px-3 text-base outline-none transition-[box-shadow] focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 disabled:opacity-60 aria-invalid:border-destructive"
        {...input}
        aria-describedby={[hintId, input['aria-describedby']].filter(Boolean).join(' ') || undefined}
      />
      {hint && (
        <p id={hintId} className="text-sm text-muted-foreground">
          {hint}
        </p>
      )}
    </div>
  )
}

/** A form's refusal, announced when it appears. */
export function FormError({ message, id }: { message: string | null; id?: string }) {
  if (!message) return null
  return (
    <p id={id} role="alert" className="rounded-lg bg-destructive-soft px-3 py-2 text-sm font-medium text-destructive">
      {message}
    </p>
  )
}

/** A form's success, announced politely. */
export function FormDone({ message }: { message: string | null }) {
  if (!message) return null
  return (
    <p role="status" className="rounded-lg bg-success-soft px-3 py-2 text-sm font-medium text-success">
      {message}
    </p>
  )
}

/** The panel's main button: 44 px tall. */
export function PrimaryButton({ className, ...props }: ComponentProps<typeof Button>) {
  return <Button className={cn('h-11 px-5 text-base', className)} {...props} />
}

/** An action's result on a page: a polite note for success, an alert for a refusal. The live region stays, so a new note is read. */
export function Notice({ notice }: { notice: { tone: 'done' | 'refused'; text: string } | null }) {
  return (
    <>
      <div role="status">
        {notice?.tone === 'done' && (
          <p className="flex items-center gap-2 rounded-xl bg-success-soft px-4 py-3 font-semibold text-success">
            <CircleCheck aria-hidden className="size-5 shrink-0" />
            {notice.text}
          </p>
        )}
      </div>
      {notice?.tone === 'refused' && <FormError message={notice.text} />}
    </>
  )
}
