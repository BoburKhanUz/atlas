import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { expect, it } from 'vitest'
import { FREE_DAILY_LIMITS } from '@/lib/landing/free-limits'

/** The limits the landing page names are the ones the Go server keeps. */
it('the free daily limits on the page are the server’s', () => {
  const quota = readFileSync(join(process.cwd(), '../api/internal/quota/quota.go'), 'utf8')
  const limit = (feature: string) => Number(quota.match(new RegExp(`ai\\.${feature}:\\s+(\\d+),`))?.[1])
  expect(FREE_DAILY_LIMITS).toEqual({ chat: limit('StylistChat'), outfit: limit('OutfitExplanation'), photo: limit('ClothingAnalysis') })
})
