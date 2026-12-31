'use client'

import { useState } from 'react'
import Image from 'next/image'
import { Check, Cloud } from 'lucide-react'
import { useTranslations } from 'next-intl'
import { DAY_KEYS, DAY_LOOKS, GARMENT_KEYS, GARMENTS, type Day, type Placed } from './garments'
import s from './landing.module.css'

/** "Olti kiyim, uch xil kun": the chosen day lights up its clothes and fills the phone with its outfit. */
export function TryDays() {
  const t = useTranslations('landing')
  const [day, setDay] = useState<Day>('work')
  const look: readonly Placed[] = DAY_LOOKS[day]
  const used = new Set(look.map(([garment]) => garment))

  return (
    <div className={`${s.wrap} ${s.try}`}>
      <div className={s.tryLeft}>
        <div className={s.stack}>
          <h2 id="try-title" className={s.h2}>{t('try.title')}</h2>
          <p className={s.lead}>{t('try.text')}</p>
        </div>
        <div role="group" aria-labelledby="try-title" className={s.days}>
          {DAY_KEYS.map((key) => (
            <button key={key} type="button" aria-pressed={key === day} onClick={() => setDay(key)} className={s.day}>
              {t(`try.days.${key}.name`)}, {t(`try.days.${key}.temp`)}
            </button>
          ))}
        </div>
        <ul className={s.tiles}>
          {GARMENT_KEYS.map((key) => (
            <li key={key} data-used={used.has(key)}>
              <span className={s.tileBox}>
                <Image src={GARMENTS[key].src} alt="" fill sizes="(max-width: 900px) 30vw, 200px" />
              </span>
              {t(`garments.${key}`)}
            </li>
          ))}
        </ul>
      </div>
      <div className={s.phone}>
        <div className={s.phoneTop}>
          <p>
            <span>{t(`try.days.${day}.date`)}</span>
            <b>{t('try.greeting')}</b>
          </p>
          <p className={s.temp}><Cloud aria-hidden />{t(`try.days.${day}.temp`)}</p>
        </div>
        <div className={s.phoneCard}>
          <div className={s.board}>
            {look.map(([key, left, top, width]) => (
              <Image key={key} {...GARMENTS[key]} alt={t(`garments.${key}`)} sizes="180px" style={{ left: `${left}%`, top: `${top}%`, width: `${width}%` }} />
            ))}
          </div>
          <p aria-live="polite" className={s.why}>
            <b>{t('hero.today')}</b>
            <span>{t(`try.days.${day}.why`)}</span>
          </p>
          <div aria-hidden className={s.phoneActions}>
            <span><Check />{t('try.worn')}</span>
            <span>{t('try.view')}</span>
          </div>
        </div>
      </div>
    </div>
  )
}
