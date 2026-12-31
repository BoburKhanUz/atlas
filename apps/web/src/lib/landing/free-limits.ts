/**
 * What the landing page says is free each day: the server's own daily limits
 * (apps/api/internal/quota/quota.go), which hold while payments are off;
 * tests/unit/landing/free-limits.test.ts compares them. Before payments are
 * switched on with other free limits, this and the page's words change too.
 */
export const FREE_DAILY_LIMITS = { chat: 10, outfit: 10, photo: 30 } as const
