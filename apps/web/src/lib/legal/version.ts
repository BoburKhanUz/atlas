/**
 * Version of the legal documents (privacy policy and terms of use) that a user
 * accepts when registering. Bump LEGAL_VERSION with every change to
 * documents.ts: each consent stores the version it accepted (LegalConsent).
 * Which accepted versions still count is the server's rule (apps/api/internal/legal,
 * whose test holds its version to this one).
 * Format `YYYY-MM-DD.N`, with `-draft` while counsel has not approved the texts.
 * Kept apart from the texts so client components can import it cheaply.
 */
export const LEGAL_VERSION = '2027-01-01.1'

/** Date the documents take effect (YYYY-MM-DD). */
export const LEGAL_EFFECTIVE_DATE = '2027-01-01'

/**
 * True until counsel approves the texts. Clients show a draft notice while it
 * is set, and the texts may still hold [bracketed] placeholders. A production
 * website and API refuse to start while it is set or a placeholder is left
 * (src/lib/legal/final.ts; docs/release/legal-update.md).
 */
export const LEGAL_DRAFT: boolean = false
