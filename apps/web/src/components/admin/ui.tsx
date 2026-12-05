'use client'

import { useId, type ComponentProps, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { ChartNoAxesColumn, RotateCw, type LucideIcon } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

/** The panel's card: a titled region (its title is its accessible name). */
export function Card({ title, children, className }: { title: string; children: ReactNode; className?: string }) {
  const id = useId()
  return (
    <section aria-labelledby={id} className={cn('surface-card flex h-full min-w-0 flex-col gap-4 p-5', className)}>
      <h2 id={id} className="text-base font-semibold leading-snug">
        {title}
      </h2>
      {children}
    </section>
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

/** A failed load with "Qayta urinish" (story 30). */
export function LoadError({ message, onRetry, className }: { message: string; onRetry: () => void; className?: string }) {
  const t = useTranslations('admin.errors')
  return (
    <div role="alert" className={cn('flex flex-wrap items-center justify-between gap-3 rounded-lg border border-destructive/30 bg-destructive-soft px-4 py-3', className)}>
      <div className="min-w-0">
        <p className="font-semibold text-destructive">{t('loadFailed')}</p>
        <p className="text-sm text-muted-foreground">{message}</p>
      </div>
      <Button variant="outline" className="h-11 px-4" onClick={onRetry}>
        <RotateCw aria-hidden />
        {t('retry')}
      </Button>
    </div>
  )
}

/** A grey block standing in for content that is loading. */
export function Skeleton({ className }: { className?: string }) {
  return <div aria-hidden className={cn('animate-pulse rounded-lg bg-skeleton motion-reduce:animate-none', className)} />
}

/** A labelled text field of the panel's forms; its error is read with it. */
export function Field({
  label,
  hint,
  className,
  ...input
}: { label: string; hint?: string } & ComponentProps<'input'>) {
  const id = useId()
  const hintId = hint ? `${id}-hint` : undefined
  return (
    <div className={cn('flex flex-col gap-1.5', className)}>
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      <input
        id={id}
        aria-describedby={hintId}
        className="h-11 w-full rounded-lg border border-input bg-card px-3 text-base outline-none transition-[box-shadow] focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 disabled:opacity-60"
        {...input}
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
export function FormError({ message }: { message: string | null }) {
  if (!message) return null
  return (
    <p role="alert" className="rounded-lg bg-destructive-soft px-3 py-2 text-sm font-medium text-destructive">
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
