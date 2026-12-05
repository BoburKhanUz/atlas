// Run inside the website's container (CI's docker job): the landing page reads the
// store links from the API at LOOKLY_API_INTERNAL_URL (docker-compose.yml), and a
// wrong address would only leave the badges on "Tez kunda". Exits 1 unless the API
// answers GET /api/v1/app/landing with both links (each a link or null).
const base = process.env.LOOKLY_API_INTERNAL_URL
if (!base) {
  console.error('FAIL LOOKLY_API_INTERNAL_URL is not set in the website container')
  process.exit(1)
}
fetch(`${base.replace(/\/+$/, '')}/api/v1/app/landing`, { redirect: 'error', signal: AbortSignal.timeout(10_000) })
  .then(async (answer) => {
    const body = await answer.json()
    const linkOrNull = (v) => v === null || typeof v === 'string'
    if (answer.status !== 200 || !('googlePlay' in body) || !('appStore' in body) || !linkOrNull(body.googlePlay) || !linkOrNull(body.appStore)) {
      throw new Error(`answered ${answer.status} ${JSON.stringify(body).slice(0, 200)}`)
    }
    console.log('ok  the website reaches the API: GET /api/v1/app/landing 200 from', base)
  })
  .catch((err) => {
    console.error('FAIL the website does not reach the API:', err.message)
    process.exit(1)
  })
