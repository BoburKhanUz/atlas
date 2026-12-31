import Image from 'next/image'
import { connection } from 'next/server'
import { getLocale, getTranslations } from 'next-intl/server'
import { ChevronDown, CloudSun, Globe } from 'lucide-react'
import { StoreBadges } from '@/components/landing/store-badges'
import { TryDays } from '@/components/landing/try-days'
import { GARMENTS, HERO_LOOK, WEEK, type Garment } from '@/components/landing/garments'
import { CONTACT_EMAIL } from '@/lib/contact'
import { FREE_DAILY_LIMITS } from '@/lib/landing/free-limits'
import { fetchStoreLinks } from '@/lib/landing/store-links'
import { manrope } from '@/lib/fonts'
import { defaultLocale, locales } from '@/i18n/config'
import s from './landing.module.css'

const SECTIONS = { try: 'sinab-koring', how: 'qanday-ishlaydi', faq: 'savollar', download: 'yuklab-olish' } as const

/** Each language in its own words. */
const LANGUAGES = { uz: 'O‘zbekcha', ru: 'Русский', en: 'English' } as const

const QUESTIONS = ['free', 'phones', 'age', 'languages', 'photos', 'stylist'] as const

const LEGAL_LINKS = [
  ['/privacy', 'footer.privacy'],
  ['/terms', 'footer.terms'],
  ['/delete-account', 'footer.deleteAccount'],
] as const

/**
 * The landing page (docs/plan/W0.md), built to the owner's canvas of 2026-12-31 with
 * the app's palette and font, in Uzbek, Russian or English (`/?lang=ru`). No session;
 * the one API call is the store links (fetchStoreLinks), read on the server for every
 * request (connection(): never rendered once at build time, so a saved link shows at
 * once).
 */
export async function LandingPage() {
  await connection()
  const [t, locale, storeLinks] = await Promise.all([getTranslations('landing'), getLocale(), fetchStoreLinks()])
  const badgeLabels = { googlePlay: t('stores.googlePlay'), appStore: t('stores.appStore'), soon: t('stores.soon') }
  const garment = (key: Garment) => t(`garments.${key}`)
  const logo = (
    <>
      <Image src="/landing/mark.png" alt="" width={36} height={36} />
      Lookly
    </>
  )

  return (
    <div className={`${manrope.className} ${s.page}`}>
      <header className={`${s.wrap} ${s.header}`}>
        <a href="#" aria-label={t('nav.home')} className={s.logo}>{logo}</a>
        <nav aria-label={t('nav.label')} className={s.links}>
          <ul>
            <li><a href={`#${SECTIONS.try}`}>{t('nav.try')}</a></li>
            <li><a href={`#${SECTIONS.how}`}>{t('nav.how')}</a></li>
            <li><a href={`#${SECTIONS.faq}`}>{t('nav.faq')}</a></li>
          </ul>
        </nav>
        <div className={s.headerEnd}>
          <details className={s.language}>
            <summary>
              <Globe aria-hidden />
              <span className="sr-only">{t('nav.language')}: </span>
              {LANGUAGES[locale]}
              <ChevronDown aria-hidden />
            </summary>
            <ul>
              {locales.map((l) => (
                <li key={l}>
                  {/* A plain link: the whole document, its lang included, comes in the new language. */}
                  <a href={l === defaultLocale ? '/' : `/?lang=${l}`} lang={l} hrefLang={l} aria-current={l === locale ? 'true' : undefined}>{LANGUAGES[l]}</a>
                </li>
              ))}
            </ul>
          </details>
          <a href={`#${SECTIONS.download}`} className={s.button}>{t('nav.download')}</a>
        </div>
      </header>

      <main>
        <section className={`${s.wrap} ${s.hero}`}>
          <div className={s.heroText}>
            <h1 className={s.h1}>{t('hero.title')}</h1>
            <p>{t('hero.text')}</p>
            <StoreBadges links={storeLinks} labels={badgeLabels} />
          </div>
          <div className={s.heroBoard}>
            <div role="img" aria-label={t('hero.imageAlt')} className={s.board}>
              {HERO_LOOK.map(([key, left, top, width]) => (
                <Image key={key} {...GARMENTS[key]} alt="" preload sizes="(max-width: 900px) 40vw, 240px" style={{ left: `${left}%`, top: `${top}%`, width: `${width}%` }} />
              ))}
            </div>
            <div className={s.today}>
              <span><CloudSun aria-hidden /></span>
              <p><b>{t('hero.today')}</b>{t('hero.weather')}</p>
            </div>
          </div>
        </section>

        <section id={SECTIONS.try} aria-labelledby="try-title" className={s.band}>
          <TryDays />
        </section>

        <section id={SECTIONS.how} aria-labelledby="how-title" className={`${s.wrap} ${s.section} ${s.how}`}>
          <h2 id="how-title" className={s.h2}>{t('how.title')}</h2>
          <ol className={s.steps}>
            {(['photo', 'outfit', 'save'] as const).map((step, i) => (
              <li key={step}>
                <Image src={`/landing/step-${step}.webp`} alt="" width={1170} height={878} sizes="(max-width: 900px) 132px, 400px" />
                <div>
                  <h3 className={s.h3}><span>{i + 1}.</span> {t(`how.${step}Title`)}</h3>
                  <p className={s.text}>{t(`how.${step}Text`)}</p>
                </div>
              </li>
            ))}
          </ol>
        </section>

        <section aria-labelledby="can-title" className={`${s.wrap} ${s.can}`}>
          <h2 id="can-title" className="sr-only">{t('can.title')}</h2>
          <div className={`${s.card} ${s.recognise}`}>
            <div className={s.recogniseBoard}><Image {...GARMENTS.coat} alt={garment('coat')} sizes="250px" /></div>
            <div className={s.stack}>
              <h3 className={s.h3}>{t('can.recogniseTitle')}</h3>
              <p className={s.text}>{t('can.recogniseText')}</p>
              <dl className={s.facts}>
                {(['type', 'color', 'season'] as const).map((fact) => (
                  <div key={fact}><dt>{t(`can.${fact}`)}</dt><dd>{t(`can.${fact}Value`)}</dd></div>
                ))}
              </dl>
            </div>
          </div>
          <div className={`${s.card} ${s.ask}`}>
            <div className={s.stack}>
              <h3 className={s.h3}>{t('can.askTitle')}</h3>
              <p className={s.text}>{t('can.askText')}</p>
            </div>
            <div className={s.chat}>
              <p>{t('can.question')}</p>
              <div className={s.answer}>
                <p>{t('can.answer')}</p>
                <ul>
                  {(['shirt', 'trousers', 'bag'] as const).map((key) => (
                    <li key={key}><Image {...GARMENTS[key]} alt={garment(key)} sizes="72px" /></li>
                  ))}
                </ul>
              </div>
            </div>
          </div>
          <div className={`${s.card} ${s.calendar}`}>
            <div className={s.stack}>
              <h3 className={s.h3}>{t('can.calendarTitle')}</h3>
              <p className={s.text}>{t('can.calendarText')}</p>
            </div>
            <ul className={s.week}>
              {WEEK.map(([day, date, ...worn]) => (
                <li key={day}>
                  <span>{t(`week.${day}`)} <b>{date}</b></span>
                  {worn.map((key) => <Image key={key} {...GARMENTS[key]} alt={garment(key)} sizes="72px" />)}
                </li>
              ))}
            </ul>
          </div>
        </section>

        <section aria-labelledby="free-title" className={`${s.wrap} ${s.freeWrap}`}>
          <div className={s.free}>
            <div className={s.stack}>
              <h2 id="free-title" className={s.h2}>{t('free.title')}</h2>
              <p className={s.lead}>{t('free.text')}</p>
            </div>
            <ul>
              {(['chat', 'outfit', 'photo'] as const).map((kind) => (
                <li key={kind}><b>{FREE_DAILY_LIMITS[kind]}</b>{t(`free.${kind}`)}</li>
              ))}
            </ul>
          </div>
        </section>

        <section id={SECTIONS.faq} aria-labelledby="faq-title" className={`${s.wrap} ${s.section} ${s.faq}`}>
          <div className={s.faqLeft}>
            <h2 id="faq-title" className={s.h2}>{t('faq.title')}</h2>
            <div className={`${s.card} ${s.privacy}`}>
              <Image src="/landing/shield.webp" alt="" width={296} height={348} sizes="72px" />
              <h3 className={s.h3}>{t('privacy.title')}</h3>
              <p className={s.text}>{t('privacy.text')}</p>
            </div>
          </div>
          <div>
            {QUESTIONS.map((k, i) => (
              <details key={k} open={i === 0}>
                <summary>{t(`faq.${k}Q`)}<ChevronDown aria-hidden /></summary>
                <p>{t(`faq.${k}A`)}</p>
              </details>
            ))}
          </div>
        </section>

        <section id={SECTIONS.download} aria-labelledby="download-title" className={`${s.wrap} ${s.endWrap}`}>
          <div className={s.end}>
            <div>
              <h2 id="download-title" className={s.h2}>{t('banner.title')}</h2>
              <StoreBadges links={storeLinks} labels={badgeLabels} />
            </div>
            <Image src="/landing/rack.webp" alt="" width={1170} height={878} sizes="(max-width: 900px) 90vw, 540px" />
          </div>
        </section>
      </main>

      <footer className={`${s.wrap} ${s.footer}`}>
        <span className={s.logo}>{logo}</span>
        <nav aria-label={t('footer.label')}>
          <ul>
            {/* Full page loads: these pages are Uzbek, and a client-side navigation would keep this page's `<html lang>`. */}
            {LEGAL_LINKS.map(([href, key]) => <li key={href}><a href={href}>{t(key)}</a></li>)}
            <li><a href={`mailto:${CONTACT_EMAIL}`}>{t('footer.contact')}</a></li>
          </ul>
        </nav>
        <p>{t('footer.copyright', { year: new Date().getFullYear() })}</p>
      </footer>
    </div>
  )
}
