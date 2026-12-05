# Design references (web)

Mockups the owner brought or approved, kept as the reference a stage builds to. A
mockup is a picture, not a specification: the site is built with the app's design
tokens (`apps/mobile/lib/core/design/tokens.dart`, copied into the web palette by
`bun run brand:write`), font (Manrope) and brand mark, so colours, type and spacing
follow the app where the picture differs. The pages' text is written in code, never
taken from a picture.

| File | Stage | Status | Notes |
|---|---|---|---|
| `landing-desktop.png` | W0 | brought by the owner 2026-11-28 (made with ChatGPT); direction accepted | The landing page at lookly.uz, desktop (864×1821: a reference, not an asset). Owner decisions, 2026-11-28: there is no web version of the app, so the "Brauzerda ochish" link is left out; the store links are set from the admin panel (until then the badges say "Tez kunda"). The illustrations (the hero phone, the three steps, the shield, the banner's phone) are needed separately, without text, at full resolution. |
| `landing-illustrations` (not kept here) | W0 | brought by the owner 2026-11-28 (made with ChatGPT; the second of eight sheets) | Six pictures on one 1536×1024 sheet whose "transparent" background is a drawn checkerboard. They were cut out with a colour key (light neutral pixels joined to each cell's edge; for the banner's phone also the light circle and its halo; small slivers of the next cell dropped) into `public/landing/*.webp`, about 450 px each: enough for the steps, soft for the hero on large screens. |
| `landing-mobile.png` | W0 | brought by the owner 2026-11-28 (made with ChatGPT); direction accepted | The same page at phone width (724×2172). Same notes. |
| `admin-dashboard.png` | W2 | brought by the owner 2026-11-28 (made with ChatGPT); a direction | The admin panel's home page as a control centre. Its numbers, names and photos are invented. Owner decision, 2026-11-28: users' clothing pictures are never shown to an admin (the "popular outfits" photos become aggregate figures); app downloads come from the stores' consoles, not from our data; API keys and prompts are not edited in the panel (owner rules 5 and 6). The full UX map comes before W2 (docs/plan/README.md, B8). |
| `admin-dashboard-approved.webp` | W2 | approved by the owner 2026-12-04 | The dashboard and the panel's frame the W2 pages are built to (the menu card with the mark and the "Admin" tag, the avatar with "2FA yoqilgan", the title with the day under it, the round period switch, white cards with an icon before the title, the area and stacked-bar charts, pills for states and shares). Its figures and names are invented. Kept from the spec where the picture differs: five KPIs (Jami, Yangi, Faol foydalanuvchilar, AI so‘rovlari, AI xarajati), "Parolni o‘zgartirish" in the menu, Rang tahlili as a fourth part of the AI chart. The "Holat namunasi" strip shows the budget card's 70% and 90% states, which the card itself takes on; the top bar's e-mail search comes with the users page (W2.2) and "Hammasini ko‘rish" with the audit page (W2.3). |
