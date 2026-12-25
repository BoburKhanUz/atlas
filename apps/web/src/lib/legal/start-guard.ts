/**
 * The website's start-up guard (Node.js only: it ends the process). Called by
 * src/instrumentation.ts before the server answers anything.
 */
import { legalBundle } from './documents'
import { legalStartRefusal, type LegalTexts } from './final'

/** Stops the process, with one message, where legalStartRefusal refuses. */
export function refuseDraftLegalTextsInProduction(
  environment: string | undefined = process.env.LOOKLY_ENV,
  texts: LegalTexts = legalBundle(),
): void {
  const refusal = legalStartRefusal(environment, texts)
  if (refusal !== null) {
    console.error(refusal)
    process.exit(1)
  }
}
