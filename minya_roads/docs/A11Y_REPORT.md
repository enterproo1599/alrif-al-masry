# Accessibility Audit — مدقات غرب غرب المنيا

**Date:** 2026-12-03 · **Target:** Android WebView, Samsung SM-T505N (1200×2000, 240 dpi), Android 12 / API 31
**Standard:** WCAG 2.2 AA, plus Android/Material 48 dp touch guidance
**Scope:** `app/assets/index.html`, `app/assets/css/app.css`, rendered markup in `app/assets/js/app.js`, `PROJECT.md`
**Method:** source audit + exact WCAG relative-luminance calculations (Python). Badge/hover backgrounds are alpha-composited before measuring. No TalkBack/device run was performed; findings are static-analysis results.

## Verdict summary

| Category | Result | Main reason |
|---|---|---|
| Text contrast (requested pairs) | **PASS** | Body 17.99:1, muted 6.67:1, gold 9.73:1, teal 9.83:1, badges 8.3–10.3:1 |
| Secondary text / focus contrast | **FAIL** | `--muted2` 4.19:1 at 9.5–11 px; focus border 2.71:1, halo 1.15:1 |
| Touch targets | **FAIL** | 28–42 px controls vs 44/48 dp minimum |
| Visible focus | **FAIL** | `outline:none` with a near-invisible replacement; no `:focus-visible` for buttons |
| Keyboard navigation | **FAIL** | No modal/sheet focus trap, no Escape, no focus restore |
| ARIA names/roles | **FAIL** | Icon-only buttons named by glyphs; dialog unlabelled; switch exposes no state |
| Headings/landmarks | **PASS (minor)** | `header/main/nav` and h1→h4 present; some h2→h4 level skips |
| Form labels | **FAIL** | `<label>` not associated with any input (`for`/`id` absent) |
| Error announcements | **FAIL** | Login error, toasts, and validation are silent to screen readers |
| RTL | **PASS** | `lang="ar" dir="rtl"`, numeric fields correctly `dir="ltr"` |
| Reduced motion | **PASS** | `prefers-reduced-motion` block covers animations/transitions |
| Font size / zoom | **FAIL** | Pinch zoom disabled; 9.5–11 px labels throughout |
| Color-only status | **FAIL** | Active tab and map canvas states rely on color alone |

## 1. Computed contrast ratios

Formula: `(L1 + 0.05) / (L2 + 0.05)`, WCAG 2.x relative luminance. AA needs 4.5:1 normal text, 3:1 large text (≥18.66 px bold / 24 px), 3:1 for non-text UI.

| Pair (foreground on background) | FG | BG | Ratio | AA normal | Result |
|---|---|---|---:|---|---|
| Body text on page | `#f2f6ff` | `#060d18` | **17.99:1** | 4.5 | PASS |
| Muted text on card | `#8fa3c4` | `#0f1c31` | **6.67:1** | 4.5 | PASS |
| Gold on page | `#e5ae4f` | `#060d18` | **9.73:1** | 4.5 | PASS |
| Teal on `--bg2` | `#2dd4bf` | `#0a1526` | **9.83:1** | 4.5 | PASS |
| Pass badge text | `#86efac` | `#112d36`* | **10.30:1** | 4.5 | PASS |
| Fail badge text | `#fca5a5` | `#252033`* | **8.30:1** | 4.5 | PASS |
| Pending badge text | `#fcd34d` | `#222930`* | **10.20:1** | 4.5 | PASS |
| Secondary text `--muted2` on card | `#6b7f9e` | `#0f1c31` | **4.19:1** | 4.5 | **FAIL** |
| Input focus border | `#705f40`* | `#101e33`* | **2.71:1** | 3.0 (UI) | **FAIL** |
| Input focus halo (8% gold) | `#212a35`* | `#101e33`* | **1.15:1** | 3.0 (UI) | **FAIL** |

\* Badge tint (10% green/red, 8% amber) and translucent card/input values composited over `#0f1c31` / `#060d18`.
The primary red `#ef4444` is 4.53:1 on card and green `#22c55e` is 7.49:1, but they are used for dots/bars, not body text. Gold-on-card is 8.53:1 and teal-on-page is 10.46:1.
**Note:** `--muted2` is used for hints, nav labels, dates and captions at 9.5–11 px, so the large-text 3:1 exemption does not apply.

## 2. Touch targets (44 px WCAG 2.5.5 / 48 dp Android)

Measured CSS px (1 CSS px = 1 dp in WebView). WCAG 2.2 AA `2.5.8` only requires 24×24, which most controls pass, but the project target is 44/48 dp.

- **PASS:** bottom-nav buttons ≈66×134 px; keypad 54 px (48 px at ≤860 px); `.btn` ≈44 px; `.quick` ≈82 px; `.feed-item` ≈52 px; road/company/project cards.
- **FAIL:** `.avatar` 38×38; `.btn-icon` / `.road-detail-head .back` 38×38; `.map-tools button` 42×42; `.sheet .close-x` 32×32; `.modal .m-close` 34×34; `.recent-item .del` 28×28; `.switch` 46×26; `.chip` ≈37 px high; `.btn-sm` ≈33 px; `.sync-chip` ≈32 px; `.section-title .link` ≈29 px; `.seg button` ≈33 px; `.nav-item` ≈43 px; `.accordion > button` ≈43 px.
- Spacing is mostly ≥8 px, but small icon buttons still fail individually.

## 3. Focus and keyboard

- CSS removes the native indicator on all text fields: `.input/.select/textarea{outline:none}`. The replacement is a 45%-alpha gold border plus an 8%-alpha halo (2.71:1 / 1.15:1), below the 3:1 non-text minimum. Button/link/chip focus relies on the WebView default; there is no deliberate `:focus-visible` styling.
- `openModal()` (`app.js:88`) sets `role="dialog"` but no `aria-modal`, no `aria-labelledby`, no focus move, no focus trap, and no focus restore. Tab reaches background controls while the modal is open.
- `openSheet()` (`app.js:111`) has no dialog role or keyboard dismissal at all. Escape closes neither modal nor sheet; only login handles Enter/Backspace.
- Tab changes call `render()`, replace `#view.innerHTML`, and reset `scrollTop`, but do not move focus or announce the new screen. `aria-live="polite"` on the whole `<main>` (index.html:98) causes the entire screen to be re-read on every render — noisy rather than useful.
- Native `<button>` elements are used for most cards/chips, so basic Tab/Enter order works. The fixed bottom nav is after `<main>` in DOM order, which is acceptable, though there is no skip link.

## 4. ARIA, semantics, forms, errors

- **Labels:** generated forms use `<label>الشركة</label><select …>` with no `id`/`for`, no wrapping, and no `aria-label` (`app.js:1163–1172`, `1336`, `1353–1368`). Screen readers announce "combo box" without the field name. Required/invalid state and `aria-describedby` are absent.
- **Icon-only names:** map tools expose glyphs (`＋`, `－`, `⤢`, `𝟎`, `◎`) with `title` only (`app.js:807–808`); avatar is named "ع" (`index.html:94`); modal close is "✕"; keypad biometric/delete are "◉/⌫" with `title`. `title` is not a reliable touch label.
- **Switch:** `aria-label="المزامنة التلقائية"` exists, but the element is a plain `<button>` with no `role="switch"` or `aria-checked`, so on/off is not exposed (`app.js:1456`).
- **Dialog:** heading `<h3>` is not referenced; no `aria-modal="true"`; background is not `inert`.
- **Canvas:** map and both charts have no `role="img"`, `aria-label`, or text alternative. Map layers/companies are distinguishable only by color.
- **Tables:** `<th>` lacks `scope="col"`; `.table-wrap` is not keyboard-focusable, so horizontal overflow cannot be scrolled without touch.
- **Errors:** `#loginError` is a plain `<p>` (`index.html:73`) written via `textContent` (`app.js:487–489`); toasts (`app.js:34–42`) and `.validation` (`app.js:1122–1124`) have no `role="alert"`/`aria-live`. A failed save is announced only visually.
- **Headings:** login h1→h2 and app h1→h2→h3 are sound. Home/test/road views jump h2→h4 for cards (`.company-card h4`, `.road-card h4`, `.test-card h4`); fix levels for cleaner navigation.
- **PIN entry:** four `<i>` dots have no accessible value/state; the keypad works by click but there is no "4 of 4 digits entered" announcement.

## 5. RTL, motion, zoom, color-only

- **RTL PASS:** document is `lang="ar" dir="rtl"`; keypad/pin dots/station inputs are `direction:ltr` so numbers read correctly; Arabic punctuation and arrows are coherent. Physical `left/right` CSS is acceptable for an RTL-only app but would need logical properties if LTR is ever added.
- **Reduced motion PASS:** `@media (prefers-reduced-motion:reduce)` collapses animation/transition durations. JS confetti still spawns nodes, but they become effectively invisible; optionally skip confetti/`scrollIntoView({behavior:'smooth'})` under the same media query.
- **Zoom FAIL:** viewport is `maximum-scale=1,user-scalable=no` (`index.html:5`), blocking pinch zoom and failing WCAG 1.4.4. Font sizes are also very small: 9.5 px labels, 10–11 px captions, 11.5–13 px body controls.
- **Color-only FAIL:** the active bottom-nav tab differs only by gold color/2 px bar; add `aria-current="page"` and a non-color cue (weight/underline). Map paths encode layer/company/status by color only; the legend has text, but the canvas itself has no patterns or labels.
- Toast/logout messages disappear after 2.8 s with no pause control (WCAG 2.2.1); acceptable only if duplicated in persistent UI.

## 6. Prioritized fixes (not applied)

**P0 — blocking**
```html
<!-- index.html: allow zoom -->
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<!-- index.html: stop full-screen live announcements -->
<main id="view" class="view"></main>
<div id="srStatus" class="sr-only" role="status" aria-live="polite" aria-atomic="true"></div>
<!-- index.html: announce login errors -->
<p class="login-error" id="loginError" role="alert" aria-live="assertive"></p>
```
```html
<!-- app.js forms: associate every label and expose validation -->
<label for="exec-from">من استيشن</label>
<input id="exec-from" class="input" inputmode="numeric" dir="ltr"
       data-f="exec.from" aria-required="true" aria-describedby="exec-validation">
<div class="validation" id="exec-validation" role="status" aria-live="polite"></div>
```
```css
/* visible, high-contrast focus for every interactive element */
:where(button,a,input,select,textarea,[tabindex]):focus-visible{
  outline:3px solid #f7d79a; outline-offset:2px; border-radius:8px;
}
.input:focus,.select:focus,textarea.input:focus,.searchbar input:focus{
  outline:none; border-color:#f7d79a; box-shadow:0 0 0 3px rgba(247,215,154,.35);
}
```

**P1 — major**
```js
// modal: name it, trap focus, close on Escape, restore trigger
root.innerHTML = '<div class="modal-backdrop"><div class="modal" role="dialog" aria-modal="true" aria-labelledby="modalTitle">' + '<h3 id="modalTitle">…</h3>';
// after render: closeBtn.focus(); on close: trigger.focus();
// toast live region
$('#toastRoot').setAttribute('role','status'); $('#toastRoot').setAttribute('aria-live','polite');
```
```html
<!-- names and states -->
<button id="avatarBtn" aria-label="الإعدادات">ع</button>
<button data-act="mapZoomIn" aria-label="تكبير الخريطة">＋</button>
<button class="switch" role="switch" aria-checked="false" aria-label="المزامنة التلقائية"></button>
<button data-tab="home" aria-current="page">…</button>
```
```css
/* 44/48 dp targets */
.avatar,.btn-icon,.road-detail-head .back,.map-tools button{width:48px;height:48px}
.m-close,.sheet .close-x{width:48px;height:48px}
.recent-item .del{width:44px;height:44px}
.chip,.btn-sm{min-height:44px}
.setting-row{min-height:48px}
.switch{width:52px;height:32px}
```

**P2 — polish**
```css
:root{ --muted2:#7d92b3; } /* 5.39:1 on card, 6.15:1 on page */
.bottomnav button b,.field label,.tiny,.hint{font-size:12px} /* was 9.5–11px */
```
```js
// canvas alternative + non-color encoding
cv.setAttribute('role','img');
cv.setAttribute('aria-label','خريطة الطرق — الوضع: ' + modeName + '، ' + roadCount + ' طريق');
ctx.setLineDash(mode === 'g1' ? [8,4] : mode === 'g2' ? [2,4] : []);
```
Add `<th scope="col">`, `tabindex="0"` + `role="region"`/`aria-label` to `.table-wrap`, and a caption/fallback sentence beside each canvas chart. Gate confetti and smooth scrolling behind `matchMedia('(prefers-reduced-motion: reduce)')`.

## 7. Pass/fail by category

- **Contrast (requested five pairs + badges): PASS.** Exact AA ratios are 17.99, 6.67, 9.73, 9.83, 10.30/8.30/10.20.
- **Secondary/focus contrast: FAIL.** 4.19:1 text and 2.71:1/1.15:1 focus indicators.
- **Touch targets: FAIL.** Many 28–42 px controls against the 44/48 dp goal.
- **Focus visibility: FAIL.** Input outline removed; no complete `:focus-visible` system.
- **Keyboard navigation: FAIL.** No dialog focus trap, Escape, or focus restoration.
- **ARIA/semantics: FAIL.** Unlabelled dialogs, glyph-named icon buttons, state-less switch, inaccessible canvases.
- **Form labels: FAIL.** No programmatic label association or described-by errors.
- **Error announcements: FAIL.** Login error, toasts, and validation are visual only.
- **Headings/landmarks: PASS (minor).** Landmarks and heading order exist; fix h2→h4 skips.
- **RTL: PASS.**
- **Reduced motion: PASS.**
- **Font size/zoom: FAIL.** Pinch zoom disabled; 9.5–11 px text.
- **Color-only status: FAIL.** Active tab and map encoding.
