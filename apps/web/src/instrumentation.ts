/**
 * Next.js runs register() once when the server starts (`node server.js` in the
 * image, `next start`, `next dev`), before it answers a request; `next build`
 * does not run it, so one image serves staging and production. A production
 * website stops here while the legal texts are drafts (D7).
 */
export async function register(): Promise<void> {
  if (process.env.NEXT_RUNTIME === 'nodejs') {
    const { refuseDraftLegalTextsInProduction } = await import('./lib/legal/start-guard')
    refuseDraftLegalTextsInProduction()
  }
}
