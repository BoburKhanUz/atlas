# 0017. The caller's country from a GeoIP database file on the server

- Status: accepted
- Date: 2026-12-23
- Decided by: the engineer (within the owner-approved B10 brief: a GeoIP database file,
  no outside service, the caller's address never stored or logged)

## Context

B10 (`docs/plan/B10.md`) lets the app suggest a language on its first screen, before the
user has chosen one: Uzbek in Uzbekistan, Russian in Russia, Kazakhstan, Kyrgyzstan,
Tajikistan and Belarus, English elsewhere. The suggestion needs the country of the
request's address. Asking an outside service (an IP geolocation API) would send every
new user's address to a third party, add a network call and a failure mode to the first
screen, and need a contract and a privacy-policy entry. The country is a coarse fact a
database file answers in microseconds.

The usual files are in MaxMind's MMDB format (MaxMind GeoLite2 and GeoIP2, DB-IP's
"IP to Country Lite"). Go's standard library cannot read it.

## Decision

- The server reads the file named by `LOOKLY_GEOIP_DB` (an absolute path) with
  `github.com/oschwald/maxminddb-golang/v2` (v2.10.1, ISC licence; it brings
  `golang.org/x/sys` for the memory-mapped read, and its `go.mod` requires
  `golang.org/x/tools` v0.54.0 for its code generator, which raised the module's
  `x/tools` 0.52 → 0.54, `x/mod` 0.42 → 0.44 and `x/net` 0.62 → 0.65 by version
  resolution; `oapi-codegen` uses those). The package `internal/geoip` opens
  it once at start and looks addresses up with it (`country.iso_code`, where the
  address is used, not `registered_country`).
- Unset: the server has no database and `GET /api/v1/app/language` answers
  `{"country": null, "language": null}`. Set but not readable, or not a country or city
  database: the server does not start (a setting to fix, not a silent fallback). The
  file must hold IPv6 as well as IPv4 networks (GeoLite2 and DB-IP Country files do):
  an IPv4-only file answers IPv6 callers with an error.
- Only a public address is looked up: a private, loopback, link-local, multicast or
  unspecified one gives null without a look-up. The address is the one `ClientAddr`
  trusts (the reverse proxy's, with `TRUST_PROXY=1`); without a trusted proxy there is
  none, and both values are null.
- The address is never stored, logged or answered back. A reader error that could name
  it (an IPv6 address asked of an IPv4-only file) is logged with the address cut out.
- Tests use MaxMind's public test database, committed with its licence under
  `apps/api/internal/geoip/testdata` (`SOURCE.md` names the commit and checksums). It
  has no Uzbek network, so the Uzbek mapping is tested on the pure function
  (`geoip.Language`).
- The file in production is the owner's choice and is not in the repository or the
  image: it is mounted into the container and replaced by hand or by a scheduled job
  (`docs/deploy/staging.md`). Candidates, whose current terms are to be checked by the
  owner before use: MaxMind GeoLite2 Country (free account and licence key, MaxMind's
  EULA, attribution, keep it updated) and DB-IP IP to Country Lite (CC BY 4.0,
  attribution). Either needs a line in the privacy policy and an attribution where its
  licence asks for one.

## Consequences

- One more Go dependency to keep current (`govulncheck` and Dependabot cover it).
- Behind the reverse proxy the answer is only as good as the proxy's forwarding header;
  without `TRUST_PROXY=1` the suggestion is always null, and the app falls back to its
  own choice (the device language, then Uzbek).
- A stale file gives a wrong country for re-assigned networks. The answer is only a
  suggestion the user can change on the same screen, so this is accepted.
- The deployment has to provide the file and set the variable before the suggestion
  works; until then the endpoint answers null, which the app handles.

## Alternatives considered

- **An outside geolocation API**: sends every new user's address to a third party, adds
  latency and an outage path to the first screen. Rejected by the B10 brief.
- **Reading the country from a CDN header** (such as Cloudflare's `CF-IPCountry`): the
  server is not behind a CDN that sets one (the domain's DNS record is "DNS only",
  `docs/deploy/staging.md`), and a header the
  client can set is not trustworthy without one.
- **Our own MMDB reader**: the format is small, but a reader of a binary format is
  security-sensitive code to own; the chosen library is small, widely used, fuzzed and
  has no dependency outside `golang.org/x`.
- **The device language only, on the phone**: the app does this anyway as the fallback;
  the server's answer adds the case of a phone set to English in Uzbekistan, the common
  case the owner asked for.
