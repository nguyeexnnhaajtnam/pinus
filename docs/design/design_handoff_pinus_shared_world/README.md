# Handoff: Pinus — Shared World (Map / Timeline / Calendar)

## Overview
Pinus is a two-person "shared world" app: a couple pins memories (Ký ức), plans (Dự định),
secrets (Điều bí mật) and time capsules (Hộp thời gian) onto a shared night-mode map, then
browses them as a swipeable card deck or a month calendar. This bundle covers the mobile
screen: header, Map view with bottom sheet, Timeline view (card deck + calendar), the
speed-dial create flow, pin detail and settings sheets.

## About the design files
The files here are **design references authored in HTML** — a working prototype of the
intended look and behaviour, not production code to lift. The job is to **recreate them in
the target codebase** (React Native / SwiftUI / React web — whatever the app already uses)
with that codebase's own components, navigation and state layer. If no environment exists
yet, pick the framework that fits the product and implement there.

`Pinus Shared World.reference.html` is a **single self-contained file** — open it in a
browser and it runs with no server. Treat it as the ground truth: when this README and the
running prototype disagree, the prototype wins. Measure from it (DevTools) rather than
guessing.

## Fidelity
**High-fidelity.** Colors, type, spacing, radii, shadows, motion timings and all copy are
final. Recreate pixel-for-pixel. Every value below is copied verbatim from the source.

---

## Frame

- Design canvas: **400 × 868 px** phone viewport (the prototype renders inside a device
  frame; the app screen itself is the 400px-wide column).
- Screen background: `#0F0B09`; app shell / page ground: `#0C0908`.
- Base text: `#F2E7D8`. Everything is flush-left. No text is centered except icon buttons'
  glyphs.
- Safe-area top padding on screens: `52px` (status bar sits above at 9:41).
- Horizontal screen padding: `20px`. Card/sheet inner padding: `18–26px`.
- Global: text selection disabled, no double-tap zoom, no blue tap highlight
  (`-webkit-tap-highlight-color: transparent`).

## Design tokens

### Color
| Token | Hex | Use |
| --- | --- | --- |
| ground-0 | `#0C0908` | outermost page ground |
| ground-1 | `#0F0B09` | screen background |
| ground-2 | `#14100E` | sheets, nav bars |
| surface-1 | `#1A1411` | cards (deck top card, end card) |
| surface-2 | `#1B1512` | text-on-accent color, dark chips |
| surface-3 | `#221A16` | card stack shadow plate |
| ink-100 | `#F2E7D8` | primary text |
| ink-200 | `#DFCFBA` | secondary text, handwriting note |
| ink-300 | `#C9B9A6` / `#C2664F`* | tertiary text |
| ink-400 | `#B7A695` | inactive tab label |
| ink-500 | `#8A7A6B` | meta / captions |
| ink-600 | `#7E7064` | hints (swipe hint) |
| ink-700 | `#6E6055` | disabled |
| accent | `#E6B455` | primary action, today marker, TIẾP badge |
| accent-hover | `#F2CE86` | primary hover/press |

*`#C2664F` is a pin-type color, not a neutral — see below.

Pin type colors (Ký ức đỏ / Dự định xanh / Điều bí mật tím / Hộp thời gian hổ phách):
| Type | Dot + label | Tint variant |
| --- | --- | --- |
| Ký ức | `#D9695A` | `#E0715C` |
| Dự định | `#8FA98A` | `#6E93C8` |
| Điều bí mật | `#9B7EC8` | `#B79BE0`, light `#DCC9F5` |
| Hộp thời gian | `#E6B455` | — |

Overlay/hairline alphas used throughout (copy exactly):
`rgba(242,231,216,.06 / .07 / .08 / .09 / .1 / .12 / .13 / .14 / .16 / .18 / .3)` for inset
1px rings and tinted fills; `rgba(16,12,10,.6 / .72 / .9 / .97)` for scrims and gradient
stops; `rgba(230,180,85,.4 / .8)` for accent rings.

### Typography
- Family: **Archivo** (400/500/600/700) — `font-family: Archivo, system-ui, sans-serif`.
- Display: **Bricolage Grotesque** 500 for card and sheet titles.
- Handwriting: **Caveat** for pin notes (`font-family: Caveat, cursive`, 19px/1.3).
  ⚠️ The prototype's Google Fonts link loads Archivo + Bricolage Grotesque only — Caveat
  falls back to the system cursive. Load Caveat properly in the real app.
- Scale actually used (weight size/line-height):
  - Screen title 600 19px/1
  - Card title (Bricolage) 500 22px/1.25
  - Sheet title 600 17px/1.25 · 600 15px/1.3
  - Body 500 12.5px/1.45 · 500 12px/1.45 · 500 12.5px/1.5
  - Label / meta 500 11.5px/1 · 500 11px/1 · 600 12px/1
  - Overline (uppercase, `letter-spacing:.11em–.12em`) 600 9.5px/1
  - Numerals in avatars 700 10px/1
- Letter-spacing: `-.02em` on the 19px title; `.1em–.12em` on overlines.
- `text-wrap: pretty` on every multi-line text block.

### Radii
`999px` (pills, avatars, chips) · `50%` (dots) · `22px` (deck cards) · `20px` /
`18px` / `16px` / `14px` / `12px` / `9px` (nested blocks) · `28px 28px 0 0` and
`24px 24px 0 0` (bottom sheets) · `56px` / `50px` (device frame) · `2px` (map ticks).

### Elevation
- Deck top card: `inset 0 0 0 1px rgba(242,231,216,.18), 0 18px 40px rgba(0,0,0,.55)`
- Deck next card: `inset 0 0 0 1px rgba(242,231,216,.12), 0 10px 26px rgba(0,0,0,.45)`
- Bottom sheet: `inset 0 1px 0 rgba(242,231,216,.16), 0 -12px 30px rgba(0,0,0,.4)`
- Selected map pin: `inset 0 0 0 1px rgba(230,180,85,.4), 0 18px 40px rgba(0,0,0,.5)`
- FAB: `0 10px 26px rgba(0,0,0,.45), inset 0 1px 0 rgba(255,255,255,.34)`
- Flat blocks: `inset 0 0 0 1px rgba(242,231,216,.09–.16)` (a ring, not a shadow)

### Spacing
4 / 5 / 6 / 7 / 8 / 9 / 10 / 12 / 14 / 16 / 18 / 20 / 26 px. Sibling groups are laid out with
flex/grid + `gap`, never margins.

### Touch targets
**Every** interactive element is at least **40 × 40 px** (icon buttons are exactly
`width:40px; height:40px`). Keep this in the port — it is a deliberate, app-wide rule.

---

## Screens

### 1. Header (both views)
Row at `52px 20px 12px`: paired avatars (overlapping circles, initials M / N, 
`box-shadow: 0 0 0 2px rgba(20,16,14,.9)` separating them), title "Mai & Nam" 600 15px,
subtitle "World Style · Path" 500 11.5px `#8A7A6B`, and a 40px circular profile icon button
on the right (inset 1px ring).

Below it, a segmented pill (`padding:4px`, `background: rgba(242,231,216,.06)`,
`inset 0 0 0 1px rgba(242,231,216,.12)`) with **Bản đồ** / **Dòng thời gian**. Active
segment: `#F2E7D8` fill, `#1B1512` label. Inactive: transparent, `#B7A695`, press
`transform: scale(.96)`.

### 2. Map view
- Leaflet map (`leaflet@1.9.4`), night-styled by `pinus-map-night.js` — a hand-drawn dark
  raster style, ground `#14100E`-family. Pins are circular avatar markers with the pinning
  person's initial; the selected pin expands into a mini card (title 600 12.5px/1.2, date
  meta with a type dot).
- A **bottom sheet** (`border-radius: 28px 28px 0 0`, `background:#14100E`) holds the
  selected pin's detail. It has a drag handle (38 × 4px, `rgba(242,231,216,.3)`, `99px`)
  that is a 40px-tall press target with `cursor: grab`; open/close is currently driven by
  the handle button (pointer-drag-to-open is a known open item — implement drag in the port).
- Floating **speed dial** bottom-right: 56px accent `#E6B455` circle, `+` glyph
  `#1B1512`. Tapping rotates the icon 45° and springs out three labelled options — Ký ức,
  Dự định, Điều bí mật — staggered ~40ms apart with
  `cubic-bezier(.2,.85,.24,1)`, over a scrim.

### 3. Timeline view
Screen title "Dòng thời gian" + count line "N điều trong thế giới chung" (500 11.5px
`#8A7A6B`).

Sub-tabs: two **40 × 40 icon buttons** in a 6px-gap row (no text labels) —
1. deck icon (two stacked rounded rects) → card view
2. calendar icon (rect + top ticks + two dots) → calendar view

Active: `background: rgba(242,231,216,.14)`, icon `#F2E7D8`. Inactive: transparent, icon
`#8A7A6B`. Press: `transform: scale(.92)`. Icons are 17px, stroke 1.7, round caps/joins.
Each carries `aria-label` / `title` ("Thẻ", "Lịch").

#### 3a. Card deck (Thẻ)
Three stacked layers inside a `position:relative` flex-1 box:
- **Plate**: inset 14px/16px/14px, `#221A16`, radius 22, 1px ring `.09`.
- **Next card**: `scale(0.94 → 1.0)` and `opacity(0.5 → 1)` interpolated on drag progress.
- **Top card**: radius 22, `#1A1411`, full-bleed image slot, a "N ghim" author chip
  top-right (blurred `rgba(16,12,10,.72)` pill, 20px initial avatar), and a bottom gradient
  `linear-gradient(180deg, rgba(16,12,10,0), rgba(16,12,10,.9) 50%, rgba(16,12,10,.97))`
  over: type overline (dot + "KÝ ỨC · 12 Th9 2026"), title (Bricolage 500 22px/1.25), note
  (Caveat 19px/1.3 `#DFCFBA`).

**Swipe** (this is the critical interaction — port it exactly):
- Pointer events on the top card, `touch-action: pan-y`.
- On down: record `clientX`, set a **synchronous** drag flag, then `setPointerCapture`
  **inside try/catch** (it throws `NotFoundError` in some environments; if the flag is set
  after the call the whole gesture dies — that was a real bug here).
- On move: `dx = clientX - startX`; card gets `translateX(dx) rotate(dx * 0.035deg)`,
  transition `none` while dragging.
- A "TIẾP" badge fades in on whichever side is being pulled:
  `opacity = min(|dx| / 90, 1)` past a 12px deadzone, accent ring
  `inset 0 0 0 1.5px rgba(230,180,85,.8)`.
- On up: `|dx| >= 92` advances to the next card (**either direction advances** — by design),
  otherwise the card springs back. Release transition:
  `transform .34s cubic-bezier(.2,.85,.24,1), opacity .34s ease`.
- Below the first card only: hint row "Quẹt sang hai bên để xem tiếp" with a
  double-chevron glyph, 500 11px `#7E7064`, height 28px → collapses to 0 with
  `opacity .4s ease, height .4s ease` once the user reaches card 2.
- Deck position indicator "n/total" and a progress value are shown; at the end the deck is
  replaced by an **end card**: overline "HẾT THẺ", headline "Hai người đã xem hết những điều
  đã ghim.", body "Ghim thêm một điều để chồng thẻ dài ra, hoặc xem lại từ đầu.", then an
  accent "Ghim điều mới" button and a ghost "Xem lại từ đầu" button.

#### 3b. Calendar (Lịch)
Scrolling month list. Each month: 7-column grid with weekday headers T2 T3 T4 T5 T6 T7 CN
(weekend headers tinted `rgba(230,180,85,.6)`, weekdays `rgba(138,122,107,.9)`), then 46
day cells. Days with pins show a thumbnail/type tint and type-color dots and are tappable
(40px target) → opens that pin. Today carries the amber `#E6B455` indicator.

## Interactions & motion
| What | Value |
| --- | --- |
| Card release / spring | `.34s cubic-bezier(.2,.85,.24,1)` |
| Speed-dial options | staggered ~40ms, same easing, scale + translateY |
| Tab / color changes | `.2s ease` |
| Press feedback | `transform: scale(.92–.97)`, `.18s ease` |
| Hint collapse | `opacity .4s ease, height .4s ease` |
| Sheet open/close | translateY + opacity, `.34s` same easing |

There are **no hover-only affordances** — every state has a touch equivalent (press-down
scale + background highlight). Preserve that; do not reintroduce hover-dependent UI.

## State
- `view`: `'map' | 'timeline'`
- `tlView`: `'deck' | 'list'` (list = calendar)
- `deckIdx`: number, clamped ≥ 0; `deckIdx === length` renders the end card
- `dx`, `dragging`: transient swipe state (plus a non-reactive drag flag, see above)
- `selectedPinId`: drives the map sheet
- `sheetOpen`, `createOpen`, `createType`: sheet/speed-dial visibility
- Pin model: `{ id, by, type, title, note, when, lat, lng, image }`; `by` keys into a
  two-person `PEOPLE` map (`{ name, color }`).
- Data is local mock data in the prototype. No network calls — wire to the real store.

## Assets
- Fonts: Google Fonts — Archivo, Bricolage Grotesque (Caveat still needs adding).
- Map: Leaflet 1.9.4 + `pinus-map-night.js` (custom night style, in this bundle).
- Photos: `image-slot.js` renders **drop-in placeholders**, not real images. Every card /
  calendar thumbnail is a placeholder the user fills. Supply real photography in the app.
- Icons: inline SVG, 17px, stroke 1.7, round caps — Lucide-equivalent shapes.

## Files in this bundle
| File | What it is |
| --- | --- |
| `Pinus Shared World.reference.html` | **self-contained runnable prototype — the ground truth** |
| `Pinus Shared World.dc.html` | authored source (markup + logic) |
| `pinus-map-night.js` | Leaflet night map style |
| `image-slot.js` | image placeholder component |
| `support.js` | prototype runtime (not part of the design) |

## How to give this to Codex
1. Unzip this folder into the repo (or attach it to the session).
2. Point Codex at `README.md` first, then `Pinus Shared World.reference.html`.
3. Tell it: *recreate the UI in <framework> to match the reference HTML exactly — same
   colors, type, spacing, radii, motion timings and copy; open the reference in a browser and
   measure rather than approximate; do not redesign or "improve" anything.*
4. Ask it to list any value it could not determine instead of inventing one.
