'use client'

import { useState } from 'react'
import { useTranslations } from 'next-intl'
import { adminSend, errorText } from '@/lib/admin/api'
import { confirmMessage, FEATURES, featuresRequest, serverLack, switchLocked, type FeatureKey } from '@/lib/admin/features'
import type { AdminFeatureSettings, AdminSettings } from '@/lib/admin/types'
import { Dialog } from './dialog'
import { Row, Switch } from './settings-fields'
import { FormDone, FormError, PrimaryButton } from './ui'

/**
 * Funksiyalar (P1.4, docs/plan/P1-admin-insights.md; SMS sign-in, docs/plan/B9.md; the e-mail code at registration,
 * docs/plan/B9-email.md; the buying advisor, docs/plan/BA2.md; applied at once since W3;
 * the store reviewers' sign-in, docs/plan/RV-store-reviewers.md): eight switches, the same for
 * every platform. A switch is saved as soon as it is turned (PUT /settings/features with all eight). Turning one off
 * asks first, naming what users lose; turning SMS sign-in on asks too, since every code is a paid SMS, so does turning
 * the e-mail code on, since older apps cannot register with it, and so does the buying advisor, every check being a
 * paid AI analysis, and the store reviewers' sign-in, which is for the time of a review only. The server's own AI switch, whether the server has an SMS provider, and whether it can
 * send mail, is shown beside its switch: the feature works only when both are on. The e-mail code cannot be turned on
 * while the server cannot send mail. An Admin sees the values only. `only`: the switches drawn, when not all
 * (the SMS tab draws SMS sign-in's own).
 */

export function FeatureSwitches({ features, editable, onSaved, only = FEATURES }: { features: AdminFeatureSettings; editable: boolean; onSaved: (parts: Partial<AdminSettings>) => void; only?: readonly FeatureKey[] }) {
  const t = useTranslations('admin.settings')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [pending, setPending] = useState<{ key: FeatureKey; on: boolean; text: string } | null>(null)

  // What the server itself lacks for the feature to work, or null.
  const serverOff = (key: FeatureKey): string | null => {
    const lack = serverLack(features, key)
    return lack === null ? null : t(lack)
  }

  const send = async (key: FeatureKey, on: boolean) => {
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      const answer = await adminSend<AdminSettings>('PUT', '/settings/features', featuresRequest(features, key, on))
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
    const message = confirmMessage(key, on)
    if (message === null) void send(key, on)
    else setPending({ key, on, text: t(message) })
  }

  if (!editable) {
    return (
      <dl className="flex flex-col">
        {only.map((k) => (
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
        {only.map((k) => (
          <div key={k} className="py-2 first:pt-0">
            <Switch
              label={t(`feature.${k}`)}
              hint={[t(`featureHint.${k}`), serverOff(k)].filter(Boolean).join(' ')}
              checked={features[k]}
              disabled={busy || switchLocked(features, k)}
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
