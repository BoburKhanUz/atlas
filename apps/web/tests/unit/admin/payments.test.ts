import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { formatSom, limitOf, limitsDraft, limitsRequest, MAX_PRICE_SOM, MIN_PRICE_SOM, somToTiyin, tiyinToSomText, wholeNumber } from '@/lib/admin/payments'

const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))
const schemas = contract.components.schemas

describe('Obuna va to‘lovlar: money and limits', () => {
  it('prices are whole so‘m in the API’s range, sent as tiyin', () => {
    const price = schemas.AdminPaymentsPricesRequest.properties.monthlyTiyin
    expect(MIN_PRICE_SOM * 100).toBe(price.minimum)
    expect(MAX_PRICE_SOM * 100).toBe(price.maximum)
    expect(somToTiyin('49000')).toBe(4_900_000)
    expect(somToTiyin('49 000')).toBe(4_900_000)
    expect(somToTiyin('1000')).toBe(100_000)
    expect(somToTiyin('10000000')).toBe(1_000_000_000)
    for (const bad of ['', '999', '10000001', '49000.50', '49,000', '-5000', 'abc', '1e5']) expect(somToTiyin(bad)).toBeNull()
  })
  it('tiyin back to so‘m', () => {
    expect(tiyinToSomText(4_900_000)).toBe('49000')
    expect(tiyinToSomText(null)).toBe('')
    expect(formatSom(49_000_000)).toBe('490\u00a0000 so‘m')
    expect(formatSom(100_000)).toBe('1\u00a0000 so‘m')
  })
  it('whole numbers only', () => {
    expect(wholeNumber('12')).toBe(12)
    expect(wholeNumber(' 1 000 ')).toBe(1000)
    expect(wholeNumber('1.5')).toBeNull()
    expect(limitOf('0', 1, 1000)).toBeNull()
    expect(limitOf('1001', 1, 1000)).toBeNull()
    expect(limitOf('50', 1, 1000)).toBe(50)
  })
  it('the limits’ request, or the boxes that are wrong', () => {
    const limits = { stylistChat: 10, outfitExplanation: 10, clothingAnalysis: 30, colorAnalysis: 10 }
    const draft = limitsDraft({ free: limits, premium: { ...limits, stylistChat: 50 } }, 100)
    expect(limitsRequest(draft)).toEqual({ body: { free: limits, premium: { ...limits, stylistChat: 50 }, freeWardrobeItems: 100 } })
    expect(limitsRequest({ ...draft, free: { ...draft.free, colorAnalysis: '0' }, freeWardrobeItems: '5' })).toEqual({ wrong: ['free.colorAnalysis', 'freeWardrobeItems'] })
    const req = schemas.AdminPaymentsLimitsRequest
    expect(req.properties.freeWardrobeItems.minimum).toBe(10)
    expect(Object.keys(schemas.AdminTierLimits.properties).sort()).toEqual(Object.keys(limits).sort())
  })
})
