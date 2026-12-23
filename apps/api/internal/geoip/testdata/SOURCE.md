# Test data

Two of MaxMind's public test databases, copied unchanged from
<https://github.com/maxmind/MaxMind-DB> (`test-data/`, branch `main` at commit
`139cf97d91ce0580741f7466a7eb34acc83ae940`, fetched 2026-12-23):

| File | SHA-256 | Used for |
|---|---|---|
| `GeoIP2-Country-Test.mmdb` | `fc12d6470b35b70bd3e4534dd433d3e262a6c73f7682f85c344e832d4190f02b` | the country look-ups |
| `MaxMind-DB-test-ipv4-24.mmdb` | `9fd826f23a4a3f94c1fe0f6b7b926b4f42a04ef0213db08ae3d32d3d27d9bfd2` | a database of another type, refused; an IPv6 look-up in an IPv4-only database, whose error must not name the address |

Their records are made up for tests (the source of the first is
`source-data/GeoIP2-Country-Test.json` in that repository); they hold no real location
data.

Copyright (c) 2013 - 2026 by MaxMind, Inc. Free software, licensed under the Apache
License, Version 2.0 (`LICENSE-APACHE`) or the MIT License (`LICENSE-MIT`), at your
option. Both licence texts are copied beside them.

The addresses the tests use, and what `GeoIP2-Country-Test.mmdb` says of them:

| Address | `country.iso_code` | `registered_country.iso_code` |
|---|---|---|
| `81.2.69.142` | GB | US |
| `2.125.160.216` | GB | FR |
| `2a02:d0c0::1` | RU | RU |
| `2a02:d240::1` | BY | BY |
| `2a02:d500::1` | (none: the continent only) | (none) |
| `5.83.124.1` | (none) | RO |
| `1.1.1.1` | (not in the database) | |
