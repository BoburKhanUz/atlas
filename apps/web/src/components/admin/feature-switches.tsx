'use client'

import { useState } from 'react'
import { useTranslations } from 'next-intl'
import { adminSend, errorText } from '@/lib/admin/api'
import type { AdminFeatureSettings, AdminSettings } from '@/lib/admin/types'
import { Dialog } from './dialog'
import { Row, Switch } from './settings-fields'
import { FormDone, FormError, PrimaryButton } from './ui'

/**
 * Funksiyalar (P1.4, docs/plan/P1-admin-insights.md; SMS sign-in, docs/plan/B9.md; applied at once since W3): five
 * switches, the same for every platform. A switch is saved as soon as it is turned (PUT /settings/features with all
 * five). Turning one off asks first, naming what users lose; turning SMS sign-in on asks too, since every code is a
 * paid SMS. The server's own AI switch, and whether the server has an SMS provider, is shown beside its switch: the
 * feature works only when both are on. An Admin sees the values only.
 */
const FEATURES = ['stylist', 'colorProfile', 'visionAi', 'outfitAi', 'smsSignIn'] as const
type FeatureKey = (typeof FEATURES)[number]

export function FeatureSwitches({ features, editable, onSaved }: { features: AdminFeatureSettings; editable: boolean; onSaved: (parts: Partial<AdminSettings>) => void }) {
  const t = useTranslations('admin.settings')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [pending, setPending] = useState<{ key: FeatureKey; on: boolean; text: string } | null>(null)

  // What the server itself lacks for the feature to work, or null.
  const serverOff = (key: FeatureKey): string | null => {
    if (key === 'smsSignIn') return features.serverSms ? null : t('serverSmsOff')
    return key !== 'colorProfile' && !features.serverAi[key] ? t('serverAiOff') : null
  }

  const send = async (key: FeatureKey, on: boolean) => {
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      const body = { stylist: features.stylist, colorProfile: features.colorProfile, visionAi: features.visionAi, outfitAi: features.outfitAi, smsSignIn: features.smsSignIn, [key]: on }
      const answer = await adminSend<AdminSettings>('PUT', '/settings/features', body)
      onSaved({ features: answer.features, effective: answer.effective })
      setDone(true)
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
      setPending(null)
    }
  }
  const turn = (key: FeatureKey, on: boolean) => {
    const text = !on ? t(`featureOff.${key}`) : key === 'smsSignIn' ? t('featureOn.smsSignIn') : null
    if (text === null) void send(key, on)
    else setPending({ key, on, text })
  }

  if (!editable) {
    return (
      <dl className="flex flex-col">
        {FEATURES.map((k) => (
          <Row key={k} label={t(`feature.${k}`)}>
            {features[k] ? t('on') : t('off')}
            {serverOff(k) && <span className="block text-sm font-normal text-muted-foreground">{serverOff(k)}</span>}
          </Row>
        ))}
      </dl>
    )
  }
  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-col divide-y divide-border/70">
        {FEATURES.map((k) => (
          <div key={k} className="py-2 first:pt-0">
            <Switch
              label={t(`feature.${k}`)}
              hint={[t(`featureHint.${k}`), serverOff(k)].filter(Boolean).join(' ')}
              checked={features[k]}
              disabled={busy}
              onChange={(on) => turn(k, on)}
            />
          </div>
        ))}
      </div>
      <FormError message={error} />
      <FormDone message={done ? t('saved') : null} />
      <Dialog open={pending !== null} title={t('confirmTitle')} tone="danger" busy={busy} onClose={() => setPending(null)}>
        <p className="text-[15px]">{pending?.text}</p>
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={() => setPending(null)} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="button" variant="destructive" disabled={busy} onClick={() => pending && void send(pending.key, pending.on)}>
            {pending?.on ? t('confirmOn') : t('confirmOff')}
          </PrimaryButton>
        </div>
      </Dialog>
    </div>
  )
}
