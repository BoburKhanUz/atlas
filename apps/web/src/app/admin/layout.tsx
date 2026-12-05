import type { Metadata } from 'next'
import { getTranslations } from 'next-intl/server'
import { manrope } from '@/lib/fonts'

/**
 * The admin panel (docs/plan/B8.md, W2): pages that talk to the Go admin API
 * from the browser. The session cookie is limited to /api/admin, so these
 * pages hold no data on the server; the API decides who sees what. Not
 * indexed (also X-Robots-Tag, next.config.ts) and never framed.
 */
export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('admin')
  return { title: { default: t('metaTitle'), template: `%s — Lookly ${t('signIn.subtitle')}` }, robots: { index: false, follow: false } }
}

export default function AdminLayout({ children }: { children: React.ReactNode }) {
  return <div className={`${manrope.className} min-h-screen bg-background text-foreground`}>{children}</div>
}
