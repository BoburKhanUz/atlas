import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { CONTACT_EMAIL, DELETION_REQUEST_DAYS } from '@/lib/contact'
import { routes } from '@/lib/routes'

/**
 * The public page the stores ask for (Google Play's account deletion
 * requirement): how to delete a Lookly account in the app, what goes with it,
 * and how to ask for it without the app.
 */
export function DeleteAccountView() {
  const t = useTranslations('deleteAccount')
  const tCommon = useTranslations('common')
  const steps = [t('inApp.step1'), t('inApp.step2'), t('inApp.step3'), t('inApp.step4')]
  const subject = encodeURIComponent(t('byEmail.subject'))

  return (
    <main className="min-h-screen bg-background">
      <article className="max-w-2xl mx-auto px-6 py-12">
        <Link href={routes.home()} className="text-sm text-muted-foreground hover:text-foreground transition-colors">
          {tCommon('goHome')}
        </Link>

        <h1 className="display-lg text-foreground mt-6 mb-4">{t('title')}</h1>
        <p className="text-foreground leading-relaxed">{t('intro')}</p>

        <section aria-labelledby="in-app" className="mt-10">
          <h2 id="in-app" className="text-lg font-semibold text-foreground mb-3">{t('inApp.title')}</h2>
          <ol className="list-decimal pl-5 space-y-2 text-foreground leading-relaxed">
            {steps.map((s) => (
              <li key={s}>{s}</li>
            ))}
          </ol>
        </section>

        <section aria-labelledby="what" className="mt-10">
          <h2 id="what" className="text-lg font-semibold text-foreground mb-3">{t('what.title')}</h2>
          <p className="text-foreground leading-relaxed">{t('what.body')}</p>
          <p className="text-foreground leading-relaxed mt-3">
            {t('what.backups')}{' '}
            <Link href={routes.privacy()} className="font-medium underline underline-offset-2">
              {t('what.privacyLink')}
            </Link>
          </p>
        </section>

        <section aria-labelledby="by-email" className="mt-10">
          <h2 id="by-email" className="text-lg font-semibold text-foreground mb-3">{t('byEmail.title')}</h2>
          <p className="text-foreground leading-relaxed">{t('byEmail.body', { days: DELETION_REQUEST_DAYS })}</p>
          <p className="mt-4">
            <a href={`mailto:${CONTACT_EMAIL}?subject=${subject}`} className="font-semibold text-primary underline underline-offset-2">
              {CONTACT_EMAIL}
            </a>
          </p>
          <p className="text-sm text-muted-foreground leading-relaxed mt-3">{t('byEmail.note')}</p>
        </section>
      </article>
    </main>
  )
}
