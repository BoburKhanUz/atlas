import Image from 'next/image'
import { storeLink, type StoreLinks } from '@/lib/landing/store-links'
import s from './landing.module.css'

export interface StoreBadgeLabels {
  googlePlay: string
  appStore: string
  soon: string
}

/** Both pictures have the same frame: Apple's badge is widened to Google's proportions (owner, 2026-12-31). */
const SIZE = { width: 161, height: 48 }

/**
 * The official store badges, side by side at every width. A badge with a link leads to
 * its store; one without is a picture with a "Tez kunda" tag on its corner.
 */
export function StoreBadges({ links, labels }: { links: StoreLinks; labels: StoreBadgeLabels }) {
  const badges = [
    { key: 'google-play', href: storeLink(links.googlePlay, 'play.google.com'), src: '/landing/google-play-uz.png', alt: labels.googlePlay },
    { key: 'app-store', href: storeLink(links.appStore, 'apps.apple.com'), src: '/landing/app-store.svg', alt: labels.appStore },
  ]
  return (
    <ul className={s.badges}>
      {badges.map((b) => {
        const image = <Image src={b.src} alt={b.alt} {...SIZE} />
        return <li key={b.key}>{b.href ? <a href={b.href} rel="noopener">{image}</a> : <>{image}<span>{labels.soon}</span></>}</li>
      })}
    </ul>
  )
}
