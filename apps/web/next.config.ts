import type { NextConfig } from "next";
import createNextIntlPlugin from "next-intl/plugin";
import pkg from "./package.json";

const withNextIntl = createNextIntlPlugin("./src/i18n/request.ts");

// Sent with every page. The API is the Go server's (Caddy is to send /api/*
// there, B7.7); HSTS is added by Caddy, where HTTPS ends: local http
// development must not get it.
const securityHeaders = [
  { key: "X-Content-Type-Options", value: "nosniff" },
  { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
  { key: "X-Frame-Options", value: "DENY" },
];

const nextConfig: NextConfig = {
  output: "standalone",
  /* config options here */
  reactStrictMode: false,
  poweredByHeader: false,
  // How long a page fetched ahead opens without the server (seconds). The admin panel fetches its menu's pages ahead
  // (src/components/admin/shell.tsx); they hold no data, and after 30 idle minutes the admin's session has ended.
  experimental: { staleTimes: { static: 30 * 60 } },
  // The version in browser error reports (src/lib/client-errors.ts).
  env: { NEXT_PUBLIC_APP_VERSION: process.env.APP_VERSION || pkg.version },
  async headers() {
    return [
      { source: "/(.*)", headers: securityHeaders },
      // The pages' Content-Security-Policy (no framing, nonce-bound scripts)
      // is set per request in src/proxy.ts.
      // The reset link carries a one-time token: never send it on as a referrer.
      { source: "/reset-password", headers: [{ key: "Referrer-Policy", value: "no-referrer" }] },
      // The admin panel (docs/plan/B8.md) stays out of search engines.
      { source: "/admin", headers: [{ key: "X-Robots-Tag", value: "noindex, nofollow" }] },
      { source: "/admin/:path*", headers: [{ key: "X-Robots-Tag", value: "noindex, nofollow" }] },
    ];
  },
};

export default withNextIntl(nextConfig);
