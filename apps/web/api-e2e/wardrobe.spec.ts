import { expect, test } from './fixtures'
import { analysed, garment, send, signUpMobile, storedFilesOf, upload } from './helpers'

/** The wardrobe: an upload accepted and analysed by the worker, the list, a correction, the pictures, removal. */
test.describe('wardrobe', () => {
  test('an upload is accepted, analysed, listed, corrected, shown and removed', async ({ api }) => {
    const s = await signUpMobile(api, 'wr')
    const accepted = await send(api, s, 'shirt', `api-e2e-${Date.now()}`)
    const upload = accepted.body.upload as { id: string; state: string; image: { url: string } }
    expect(upload.state).toBe('analysing')
    expect((await api.get(upload.image.url)).status).toBe(200)
    const item = await analysed(api, s, upload.id)
    expect(item.category).toBe('shirt')
    const uploads = await api.get('/api/v1/wardrobe/uploads', { bearer: s.accessToken })
    expect([uploads.status, uploads.body.uploads]).toEqual([200, []])

    const list = await api.get('/api/v1/wardrobe/items?category=shirt&limit=10', { bearer: s.accessToken })
    expect(list.status).toBe(200)
    expect((list.body.items as Array<{ id: string }>).map((i) => i.id)).toEqual([item.id])

    const corrected = await api.patch(`/api/v1/wardrobe/items/${item.id}`, { bearer: s.accessToken, data: { fit: 'slim' } })
    expect(corrected.status).toBe(200)
    expect(corrected.body.corrections).toHaveLength(1)

    // A signed link opens without a session; a changed signature does not.
    const image = await api.get(item.primaryImage.url)
    expect(image.status).toBe(200)
    expect(image.headers['content-type']).toBe('image/webp')
    expect(image.headers['x-content-type-options']).toBe('nosniff')
    expect((await api.get(item.primaryImage.url.replace(/sig=.{4}/, 'sig=AAAA'))).status).toBe(404)

    expect((await api.delete(`/api/v1/wardrobe/items/${item.id}`, { bearer: s.accessToken })).status).toBe(200)
    expect((await api.get(`/api/v1/wardrobe/items/${item.id}`, { bearer: s.accessToken })).status).toBe(404)
    expect((await api.get(item.primaryImage.url)).status).toBe(404)
    expect(storedFilesOf(s.userId)).toEqual([])
  })

  test('the same Idempotency-Key gives the first answer again; another body under it is refused', async ({ api }) => {
    const s = await signUpMobile(api, 'idem')
    const key = `api-e2e-idem-${Date.now()}`
    const first = await send(api, s, 'jeans', key)
    const replay = await send(api, s, 'jeans', key)
    expect(replay.headers['idempotent-replayed']).toBe('true')
    expect((replay.body.upload as { id: string }).id).toBe((first.body.upload as { id: string }).id)
    const other = await api.post('/api/v1/wardrobe/items', {
      bearer: s.accessToken, headers: { 'Idempotency-Key': key }, multipart: { file: await garment('black-coat.png', [20, 20, 20]) },
    })
    expect(other.status).toBe(409)
    expect(other.body.code).toBe('IDEMPOTENCY_KEY_MISMATCH')
  })

  test('another user’s item is not found, and a file that is no picture is refused', async ({ api }) => {
    const owner = await signUpMobile(api, 'own')
    const stranger = await signUpMobile(api, 'str')
    const item = await upload(api, owner, 'sneaker')
    for (const call of [
      api.get(`/api/v1/wardrobe/items/${item.id}`, { bearer: stranger.accessToken }),
      api.patch(`/api/v1/wardrobe/items/${item.id}`, { bearer: stranger.accessToken, data: { fit: 'slim' } }),
      api.delete(`/api/v1/wardrobe/items/${item.id}`, { bearer: stranger.accessToken }),
    ]) {
      const res = await call
      expect(res.status).toBe(404)
      expect(res.body.code).toBe('NOT_FOUND')
    }
    const notPicture = await api.post('/api/v1/wardrobe/items', {
      bearer: owner.accessToken, multipart: { file: { name: 'shirt.png', mimeType: 'image/png', buffer: Buffer.from('not a picture at all') } },
    })
    expect([notPicture.status, notPicture.body.code]).toEqual([422, 'INVALID_IMAGE'])
  })
})
