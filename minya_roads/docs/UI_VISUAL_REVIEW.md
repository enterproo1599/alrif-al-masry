# UI Visual Review — Minya Roads

**Target:** Samsung SM-T505N, 1200×2000 physical, 240 dpi, portrait, RTL Arabic, dark-only.
**Scope:** `app/assets/index.html`, `app/assets/css/app.css` (486 lines), `PROJECT.md`. `app.js` was only skimmed for rendered classes; no screenshot/device pass.
**Method:** static audit against the real WebView viewport.

## Critical viewport finding

At 240 dpi the WebView maps 1200×2000 px to **800×1333 CSS px** (dpr 1.5). This means:

- `@media (max-width:860px)` **applies** → the tablet gets the phone layout.
- `@media (min-width:900px)` **can never apply in portrait** → the "desktop/tablet" block (lines 475–483) is dead on the target device.

Every "tablet" decision in `app.css` (2-column login, centered modal, centered sheet, 3-column grids, visible KMZ text) is on the wrong side of the breakpoint. **This is the root cause of most issues below.**

---

## 1. [P0] Tablet is classified as a phone at 800 CSS px
**Location:** `app.css:436` (`max-width:860`), `app.css:475` (`min-width:900`); `437,440,452–462`.
**Problem:** Login becomes a 460px single column, top title drops to 14px, KMZ status text is hidden (`.sync-chip span:last-child{display:none}`), forms go 1-column, project/stat grids drop to 2 columns, catalog to 1, and the modal stays a bottom sheet.
**Fix:** retier the breakpoints in `app.css`: change `860` → `600` and `900` → `720`. Additive equivalent for a patch file:
```css
@media (min-width:720px) and (max-width:899px){
  .login-inner{grid-template-columns:1fr 1fr;max-width:720px;gap:28px}
  .sync-chip span:last-child{display:inline}
  .sync-chip{padding:9px 12px;border-radius:999px}
  .form-grid{grid-template-columns:1fr 1fr}.field.wide{grid-column:1/-1}
  .project-grid{grid-template-columns:repeat(3,1fr)}
  .stat-strip{grid-template-columns:repeat(4,1fr)}
  .catalog-grid{grid-template-columns:1fr 1fr}
  .brand-txt h1{font-size:17px;max-width:44vw}
}
```

## 2. [P0] Login composition is a narrow phone strip on a 2000px-tall screen
**Location:** `app.css:53–91`, `436–445`, `64`, `84`.
**Problem:** At 800px wide the `max-width:460px` single column leaves ~170px dead space per side; logo 160px, keypad keys are 135×48 (wide, flat), and the centered flex + `overflow:auto` clips the top when content exceeds the viewport (landscape/font scaling).
**Fix:** keep two columns on the tablet and guard vertical centering:
```css
.login-screen{justify-content:flex-start}
.login-inner{margin-block:auto}
@media (min-width:720px){
  .login-inner{grid-template-columns:1.02fr .98fr;gap:32px;max-width:720px}
  .login-brand{text-align:right;padding:8px 4px}
  .logo-hero{width:220px;margin-inline:auto}
  .keypad button{height:56px;font-size:23px}
  .login-card{padding:26px}
}
```
`margin-block:auto` centers when there is room but never cuts the logo off.

## 3. [P0] Modal on tablet is an oversized full-height bottom sheet
**Location:** `app.css:391–393`, `475–479`.
**Problem:** On the target, `align-items:flex-end` + `max-height:90vh` (≈1200px) + top-only radius. A dialog that should be ~600px becomes a wall of sheet; `.m-body` is 12px and `.m-close` is 34px.
**Fix:** at `min-width:720px` make it a centered dialog:
```css
.modal-backdrop{align-items:center;padding:24px}
.modal{width:min(680px,100%);max-height:82vh;border-radius:22px;padding:20px 24px 22px}
.modal.wide{max-width:820px}
.modal .m-body{font-size:13.5px;line-height:1.7}
```

## 4. [P1] Many touch targets are below 44–48 CSS px
**Location:** `.sync-chip` (105), `.avatar` 38 (111), `.map-tools button` 42 (239), `.sheet .close-x` 32 (254), `.road-detail-head .back` 38 (277), `.recent-item .del` 28 (320), `.switch` 46×26 (380), `.modal .m-close` 34 (398), `.btn-sm` (143), `.chip` (154), `.section-title .link` (135), `.seg button` (310), `.select/.input` (266).
**Problem:** Most primary controls are 27–42px tall. At dpr 1.5 that is 40–63 physical px; Android's 48dp guidance is missed and controls feel fiddly on a 10" tablet.
**Fix:**
```css
@media (pointer:coarse){
  .avatar,.map-tools button,.sheet .close-x,.modal .m-close,
  .road-detail-head .back,.btn-icon{min-width:48px;min-height:48px}
  .sync-chip{min-height:44px}
  .btn-sm,.chip,.seg button,.section-title .link{min-height:44px}
  .select,.input,.searchbar input{min-height:48px}
  .recent-item .del{width:40px;height:40px}
  .switch{width:52px;height:32px}.switch::after{width:26px;height:26px}
  .switch.on::after{right:24px}
}
```

## 5. [P1] Typography scale is too small and unsystematic
**Location:** `body` 14px (27); 20+ sizes from 9px (`.project-card small` 228, `.section-row .date` 298, `.test-card .foot .date` 340, `.map-scale` 245) to 44px (`.signature` 71).
**Problem:** 9–11px Arabic (Cairo) is illegible at tablet distance and fails large-text rules. Body 14px is phone-sized; line-height 1.55 is tight for Arabic ascenders/descenders.
**Fix:** define a 7-step scale and raise the floor to 12px:
```css
:root{--fs-xs:12px;--fs-sm:13px;--fs-md:15px;--fs-lg:17px;--fs-xl:21px;--fs-2xl:27px;--fs-3xl:35px}
body{font-size:var(--fs-md);line-height:1.7}
.tiny,.project-card small,.nav-item small,.source-item small,.section-row .date,
.test-card .foot .date,.field .hintline,.bottomnav button b{font-size:var(--fs-xs)}
.card h3,.section-title h2{line-height:1.35}
```

## 6. [P1] Letter-spacing is applied to Arabic, breaking letter joining
**Location:** `.kicker` `letter-spacing:.5px` (68), `.signature` `1px` (71), `.bottomnav button b` `.1px` (118), `.ring-box .ring-txt span` `.5px` (195).
**Problem:** Arabic is cursive; tracking inserts visual gaps inside connected words and damages the Aref Ruqaa signature. Tracking is only valid for Latin/numerals.
**Fix:** reset it on every Arabic selector; keep it only on `.ver` if desired:
```css
.kicker,.signature,.ring-box .ring-txt span,
.bottomnav button b,.login-brand h1,.brand-txt h1,.hero h2{letter-spacing:normal}
```

## 7. [P1] Muted text/placeholder contrast is insufficient at small sizes
**Location:** `--muted2:#6b7f9e` (13) used by `.ver` (77), `.hint` (88), `.login-foot` (91), `.map-scale` (245), `.section-row .date` (298); inputs have no `::placeholder` rule (262–267).
**Problem:** `--muted2` is ≈4.7:1 on the page background but only ≈3.8:1 on `--card2`, and it is used at 9–11px, so it fails regardless. Native placeholder gray (≈3.5:1) is unreadable on dark inputs.
**Fix:**
```css
:root{--muted2:#93a6c4}
::placeholder{color:#8fa3c4;opacity:.85}
.map-scale,.login-foot,.hint{font-size:12px;color:var(--muted)}
.field .hintline,.section-row .date,.test-card .foot .date{font-size:11px}
```

## 8. [P1] Bottom navigation is undersized and misaligned vs content
**Location:** `116–124`; `--nav-h:74px` (18); desktop nav `max-width:820px` vs `.view` 1180 (477).
**Problem:** 24px icons + 9.5px labels in a 74px bar; the active indicator is a 24px stub. In landscape the nav is 820px wide while content is 1180px, so the bar looks detached.
**Fix:**
```css
:root{--nav-h:86px}
.bottomnav{padding:6px 8px calc(6px + var(--safe-b))}
.bottomnav .ni,.bottomnav .ni svg{width:27px;height:27px}
.bottomnav button b{font-size:12px}
.bottomnav button.active::before{width:30px}
@media (min-width:900px){.bottomnav{max-width:1180px}}
```

## 9. [P2] Icon system is inconsistent (SVG vs glyphs, 7 box sizes)
**Location:** nav SVG 24 (119), `.btn-icon svg` 18 (146), `.sync-ic` 13 (106), keypad `◉ ⌫` (66–68), map glyphs `＋ － ⤢ 𝟎 ◎` (807), `.fi`/`.ni` 34 (215,358), `.ti` 36 (335), `.sic` 38 (363), `.map-tools` 42 (239), donut 104 (350).
**Problem:** Mixed stroke SVG and text glyphs render differently per device; `𝟎` is a mathematical bold zero with its own metrics; stroke widths alternate 1.7/1.8. Sizes jump 13→104 with no rhythm.
**Fix:** use three sizes only and render icons as SVG (replace glyphs in markup/app.js; CSS side):
```css
.btn-icon svg{width:20px;height:20px;stroke-width:1.8}
.feed-item .fi,.nav-item .ni{width:40px;height:40px;border-radius:12px;font-size:17px}
.quick .qi,.test-card .ti{width:40px;height:40px;border-radius:12px;font-size:18px}
.source-item .sic{width:42px;height:42px;border-radius:12px}
```

## 10. [P2] Card surfaces and radii are chaotic
**Location:** `--radius:20px` (18) is used only by `.card` (127); 13 radii: 8 (`.iv` 256), 9 (`.seg button` 310), 10 (`.avatar-dot` 161), 11 (`.btn-sm` 143), 12 (`.stat-strip .s` 281), 13 (`.feed-item` 213), 14 (`.kpi` 169), 15 (`.test-card` 332), 16 (`.road-card` 270), 20 (`.card` 127), 24 (`.sheet` 248), 26 (`.login-card` 73), 30 (`.sync-chip` 105).
**Problem:** Adjacent cards sit at 13/14/15/16px radius with three different surface gradients; the eye reads it as misalignment. `.card` padding also varies 9/11/12/13/16 with no tier.
**Fix:** five radius tokens + one surface:
```css
:root{--r-xs:10px;--r-sm:12px;--r-md:16px;--r-lg:20px;--r-xl:24px;--r-pill:999px;
      --surface-1:linear-gradient(180deg,rgba(22,38,64,.82),rgba(13,26,46,.84))}
.road-card,.company-card,.test-card,.project-card,.kpi{border-radius:var(--r-md);background:var(--surface-1)}
.feed-item,.nav-item,.source-item,.recent-item{border-radius:var(--r-sm)}
.pill,.chip,.badge-count,.ver{border-radius:var(--r-pill)}
```

## 11. [P2] Shadows are inconsistent and nearly invisible on dark
**Location:** 9 shadow recipes: `--shadow` (17, **never used**), keypad `0 2px 0` (85), avatar/map tools `0 6px 18px` (111/239), card `0 10px 28px` (127), toast `0 16px 44px` (402), sheet/modal `0 -20px 60px` (248/393), login `0 30px 80px` (73), logo drop-shadow 38 (66).
**Problem:** Black-on-near-black gives almost no elevation; at the same time every card carries a large shadow, so depth is flattened and the login card looks heavy.
**Fix:** three tokens, low-alpha, with an inner top highlight:
```css
:root{--e1:0 1px 2px rgba(0,0,0,.35),inset 0 1px 0 rgba(255,255,255,.04);
      --e2:0 8px 24px rgba(0,0,0,.32),inset 0 1px 0 rgba(255,255,255,.05);
      --e3:0 24px 64px rgba(0,0,0,.5)}
.card,.road-card,.company-card,.test-card,.kpi{box-shadow:var(--e1)}
.map-tools button,.avatar{box-shadow:var(--e2)}
.login-card,.sheet,.modal{box-shadow:var(--e3)}
```

## 12. [P2] Border/line tokens are bypassed with ~15 hard-coded alphas
**Location:** `--line`/`--line2` (12) vs hard-coded `rgba(120,150,200,.06/.08/.10/.12/.14/.18/.22)` in `.feed-item` (213), `.nav-item` (356), `.section-row` (295), `.recent-item` (319), `.kv` (384), `table.data td` (287); gold borders from `.14` to `.55` (130,201,241,248,393).
**Problem:** Row separators at `.06–.10` are effectively invisible, while inputs/cards at `.16–.28` are visible; the same "quiet border" has four different strengths.
**Fix:** four tokens and apply by role:
```css
:root{--line-soft:rgba(120,150,200,.10);--line:rgba(120,150,200,.16);
      --line-strong:rgba(120,150,200,.28);--gold-line:rgba(229,174,79,.30)}
.feed-item,.nav-item,.source-item,.section-row,.recent-item,.kv{border-color:var(--line-soft)}
.login-card,.card.gold,.modal,.sheet{border-color:var(--gold-line)}
```

## 13. [P1] Map legend and scale are hidden behind the bottom nav; tools collide with chips
**Location:** `.legend{bottom:18px}` (242), `.map-scale{bottom:4px}` (245), `.map-tools{top:118px}` (238), 6 buttons (807), `.map-top` (235), nav height 74/z-30 (116).
**Problem:** The fixed nav is 74px tall at `z-index:30`; legend (`z:5`, bottom 18) and scale (bottom 4) render **underneath it** and are never readable. `.map-tools` starts at 118px while `.map-top` is ~124px tall (two chip rows), so the tool stack overlaps the company chip row; six 42px buttons run 287px down the map at the text-start edge.
**Fix:** lift overlays above the nav and turn tools into a 2×3 grid:
```css
.legend{left:12px;bottom:calc(var(--nav-h) + var(--safe-b) + 16px);max-width:210px;font-size:11px;padding:10px 12px}
.map-scale{left:12px;bottom:calc(var(--nav-h) + var(--safe-b) + 2px);font-size:11px;color:var(--muted)}
.map-tools{display:grid;grid-template-columns:repeat(2,48px);gap:8px;top:136px;right:12px}
.map-tools button{width:48px;height:48px;border-radius:14px;font-size:19px}
```

## 14. [P2] Tables are cramped, double-scroll, and selects lost their affordance
**Location:** `.table-wrap` `max-height:420px` + `overflow-y:auto` (284), `table.data` 11.5px/7px (285–287), `.select{appearance:none}` with no arrow (266).
**Problem:** On a 1333px-tall screen a 420px nested scroller traps the page scroll; 11.5px cells with 7px padding are hard to scan, and RTL numeric columns mix right/center. `appearance:none` removes the native chevron, so a select looks like a text input.
**Fix:**
```css
.table-wrap{max-height:min(64vh,560px);border-radius:14px;overscroll-behavior:contain}
table.data{font-size:13px} table.data th{padding:11px 10px;font-size:12.5px} table.data td{padding:10px}
.select{appearance:none;padding-left:36px;background-repeat:no-repeat;background-position:left 12px center;
  background-image:url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='14' height='14' viewBox='0 0 24 24' fill='none' stroke='%238fa3c4' stroke-width='2'><path d='M6 9l6 6 6-6'/></svg>")}
```

## 15. [P2] Forms: cramped inputs, faint focus, no placeholder/textarea sizing
**Location:** `.form-grid` (304), `.select/.input` padding 10/12.5px (266), focus ring `rgba(229,174,79,.08)` (263/267), `.field label` 11 / `.hintline` 9.5 (306–307), `.seg button` (310), `.form-actions` (316).
**Problem:** Inputs are ~40px tall (below 48), labels/hints are 9.5–11px, the focus ring is almost invisible, textareas have no minimum height, and at 800px the whole form collapses to one column, making a very tall scroll before the action buttons.
**Fix:**
```css
.select,.input,textarea.input{min-height:48px;font-size:13.5px;padding:11px 13px;border-radius:14px}
.searchbar input{min-height:48px;font-size:14px}
.field{gap:7px}.field label{font-size:12px}.field .hintline{font-size:11px}
textarea.input{min-height:104px;resize:vertical}
.select:focus,.input:focus,textarea.input:focus{box-shadow:0 0 0 3px rgba(229,174,79,.28)}
.form-actions .btn{min-height:48px}
@media (min-width:720px){.form-grid{grid-template-columns:1fr 1fr}.field.wide{grid-column:1/-1}}
```

---

## Consistency checklist

| Property | Current | Target |
|---|---|---|
| Radii | 13 distinct, 8–30px + `--radius` used once | 5 tokens (`10/12/16/20/24`) + pill |
| Shadows | 9 recipes, `--shadow` unused | 3 elevation tokens, border carries depth |
| Borders | ~15 hard-coded alphas | 4 tokens (soft/line/strong/gold) |
| Type sizes | 20+ values, 9–44px | 7-step scale, 12px floor, 15px body |
| Line-height | 1.1/1.25/1.3/1.4/1.55/1.7 | 1.35 headings, 1.7 body |
| Icon boxes | 24/30/32/34/36/38/42/104 | 20 inline / 27 nav / 40 tile |
| Touch targets | 13 controls < 44px | all ≥ 44–48px |
| Gaps | 3/4/5/6/7/8/9/10/12/14/16/18/24 | 4/8/12/16/24 |
| Cards | 3 gradients, 5 paddings | 1 surface, 2 paddings (16 / 12) |

**Keep intact:** `direction:ltr` on `.keypad`/`.pin-dots`; `margin-right:auto` used as *end*-alignment in RTL; `--safe-t/--safe-b`; existing class names; `prefers-reduced-motion` block.

**Avoid:** more `backdrop-filter` layers (WebView cost), hover-only states, and removing `white-space:nowrap` from `table.data` without a responsive fallback.

**Optional additive patch:** `docs/ui_patch.css` contains the overrides above (not applied, no app file touched).
