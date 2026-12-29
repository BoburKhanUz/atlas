import { expect, test } from './fixtures'
import { signUpMobile } from './helpers'

/** The colour profile is off on every server until its flag and the admin panel's switch are both on (owner decision of 2026-12-28). */
test.describe('colour profile', () => {
  test('off: the app is told so, nothing is analysed or read, and deleting still works', async ({ api }) => {
    const s = await signUpMobile(api, 'color')
    const version = (await api.get('/api/v1/app/version')).body as { features: { colorProfile: boolean } }
    expect(version.features.colorProfile).toBe(false)

    const analysed = await api.post('/api/v1/color-profile/analyze', { bearer: s.accessToken, multipart: { file: { name: 'selfie.jpg', mimeType: 'image/jpeg', buffer: Buffer.from('never read') } } })
    expect([analysed.status, analysed.body.code]).toEqual([503, 'FEATURE_DISABLED'])
    const read = await api.get('/api/v1/color-profile', { bearer: s.accessToken })
    expect([read.status, read.body.code]).toEqual([503, 'FEATURE_DISABLED'])

    expect((await api.delete('/api/v1/color-profile', { bearer: s.accessToken })).status).toBe(200)
  })
})
