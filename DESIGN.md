# DESIGN.md — KWh Gas Companion (iOS)

How the app looks and why, written for people and for coding agents that edit its UI. It describes
what the code does today; where this file and the code disagree, the code wins, so fix this file.
Values were read from `BrandThemeEngine.swift`, `SystemTheme.swift`, `TeslaAppStyle.swift` and
`DashboardView.swift`. It is an original description of this app's system, not a copy of any brand's.

## 1. Visual theme and atmosphere

A quiet, near-black instrument panel for an EV owner's money and charging data. The default theme
(`ThemeStyle.appDefault` = `.tesla`) is flat black with slightly lighter cards, grey secondary text,
and one saturated accent used sparingly. The only decoration is a faint red "floor light" under the
car on the dashboard hero. Numbers are the content: big, tabular, calm. Nothing bounces, glows
everywhere, or competes with the figures. Landscapes drawn in code head four places: the dashboard,
Costs, Service and the yearly recap. Everything under them stays flat and quiet.

Eight themes exist, picked in Settings → Theme: Default (`classic`), Tesla, Rivian, Tessie, Modern,
Orange, Sprout and Roadster. Tesla has had a full design pass (hero, rows, iPad layout). Roadster
changes colors, corners and spacing only, so screens with hard-coded colors can look off under it. The
rest are palette swaps on the same layout.

## 2. Color palette and roles

Use semantic roles, never raw hex in views. Roles come from `BrandTokens` (`accent`, `screenBG`,
`cardBG`, `cardBGElevated`, `textPrimary/Secondary/Tertiary`, `border`, `divider`, `success`,
`warning`, `danger`) and from `AppThemeSpec` (`accent`, `cardBackground`, `separator`, `pillTint`,
`screenBackground`).

| Role | Tesla dark | Tesla light | Roadster (always dark) |
| --- | --- | --- | --- |
| Screen | `#000000` | `#F4F4F4` | `#050000` |
| Card | `#171717` (tokens) / ~`#1C1C1E` (spec) | `#FFFFFF` | `#120202` |
| Card, raised | `#202020` | `#ECECEC` | `#1C0404` |
| Text | `#F6F6F6` | `#171A20` | `#FF3B30` |
| Text, secondary | `#A2A3A5` | `#5C5E62` | `#C4302A` |
| Text, tertiary | `#6B6D70` | `#8E9095` | `#7A1D1A` |
| Accent | `#3E6AE1` | `#3E6AE1` | `#FF1A1A` |
| Border / divider | white 6% / `#2A2A2A` | black 6% / `#DDDFE4` | accent 38% / 22% |
| Success / warning / danger | `#30D158` / `#FFD60A` / `#FF453A` | same | `#FF6B5E` / `#FFB020` / `#FF1A1A` |

Other accents: Default `#FF4D5A`, Rivian `#F5B400`, Tessie `#62B9FF`, Modern `#C9A84F`,
Orange `#F07A45`, Sprout `#D9774B`, neutral (non-Tesla makes) `#0A84FF`.

- **Two token layers.** `BrandTokens` (via `BrandThemeManager`) and the `AppThemeSpec` themes
  (`TeslaTheme`, `RoadsterTheme`, …) carry slightly different Tesla values (card `#171717` vs ~`#1C1C1E`).
  New work should read from the active `AppThemeSpec` (`themeBox`) as the dashboard does; do not mix
  the two in one view.
- **Floor glow.** The Tesla look keeps Tesla red `#E31937` for the hero light (20% at the top of the
  screen, 42-45% under the car) and for a battery at or below 20%, even though the interactive accent
  is blue. It is dark-mode only; in light mode it renders as a hard pink band, so it is omitted.
- **Status colors** always carry a second cue (icon or text), never color alone.

## 3. Typography

System font (SF Pro) only; no custom typefaces. Use Dynamic Type text styles so text scales.

| Use | Style |
| --- | --- |
| Vehicle name (hero) | `.title2` semibold; 34 pt semibold in the iPad split header |
| Row title | `.body` semibold |
| Row / status subtitle | `.subheadline`, secondary color |
| Section label | `.caption` semibold, uppercase, tracking 1.2 |
| Quick-action label | `.caption` medium (bare) / `.footnote` medium (outlined) |
| Big figures (hero range) | 40 pt semibold, `.monospacedDigit()`, scaled with `@ScaledMetric(relativeTo: .largeTitle)` and capped by `minimumScaleFactor(0.5)` |
| Footnotes and sources | `.footnote`, secondary |

All money, kWh and percentage figures use `.monospacedDigit()` so columns do not jitter.

## 4. Components

- **Road hero (`RoadDashboardHero`).** The default hero in every theme. A `RoadScenery` landscape that
  follows the time of day, the car on the road, and a line through the last 12 charges: mi/kWh when three
  or more have odometer readings, else price per kWh, else kWh. Drag sideways to move the car; VoiceOver
  adjusts it. White type over a dark wash, one lime accent `#B8F04A`, and these colors do not follow the
  theme. Costs and Service use the same scenery at the top, then ordinary themed cards.
- **Studio hero, when the road is switched off (`TeslaHeroStage`, `vehicleHeroCard`).** Vehicle name, battery pill, one status line, then the
  car image over the floor glow. In dark mode the car sits directly on the canvas with no card; in light
  mode it sits on a flat white card with a hairline border and a soft shadow.
- **Battery pill (`TeslaBatteryPill`).** 30×14 outlined cell with a 4 pt corner and a nub, fill white
  (dark) or `#171A20` (light), red at 20% or less, then the percentage.
- **List row (`TeslaListRow`).** No icon chip. A 20 pt regular-weight SF Symbol in secondary color, a
  semibold title, a grey subtitle, a footnote-weight chevron in tertiary color. Wrapped by
  `teslaRowLink` in a card with `theme.corner + 4` radius and 16/8 padding. One row per screen:
  Charging Hub, Charge Planner, Forecast, Import, Garage.
- **Bare action (`TeslaBareActionLabel`).** A 24 pt light-weight symbol over a caption, no circle or
  outline (Charge, Live, Locate, Garage, Import under the car).
- **Quick action, outlined (`TeslaQuickActionLabel`).** 76 pt minimum height, 1.2 pt border.
- **Stat tile.** Label (caption), value (title3 semibold, monospaced digits), sub-line, optional trend
  line with an icon; card surface with a 0.5 pt, low-opacity separator border.
- **Section label (`TeslaSectionLabel`).** Small, uppercase, widely tracked, secondary color.
- **Ads.** One native card on the dashboard, with an "Ad" badge, which shows nothing until loaded.
  Banners at the fixed 320×50 size, centered. A header row above the Home ad holds the
  "SPONSORED" label and a "Remove Ads" button; when no ad loads, the dock shrinks to that row. Never show
  ad unit IDs in the UI.

- **Yearly recap (`YearRecapStoryView`).** The one place with full-bleed pictures: a landscape drawn in
  code (`RoadScenery`), the car on the road, wide heavy figures (`Font.roadFigure`) in white and one lime
  accent `#B8F04A`. Cards move on by themselves only with motion set to Full, Reduce Motion off and
  VoiceOver off. The look does not follow the app theme, so shared pictures always match.

## 5. Layout

- Page padding 16 pt (iPhone) / 24 pt (iPad); vertical gap between dashboard blocks 10 pt.
- Theme spacing unit: Tesla 13-14, Roadster 12, Default 14-16 (spec vs tokens).
- Card grid: flexible columns with a 280 pt minimum (300 at accessibility text sizes); one column on
  iPhone, up to three on regular width, max content width 1100 when multi-column.
- iPad landscape (Tesla theme, width ≥ 900 pt): two panes with a 24 pt gutter. Left pane is
  `min(420, max(320, 34% of width))` with the name, battery, status and the five rows. Right pane has the
  car, the action bar, then the month tiles, alerts and cards.
- Order on iPhone: hero, alert banner (only if actionable), "This month" tiles, ordered card grid,
  native ad, quick-action rows. The banner ad is the bottom overlay from `MainTabView`; the inline
  banner cards are switched off app-wide (`adsInlineEnabled` is false).

## 6. Depth and elevation

Depth comes from surface contrast, not shadows. Tesla dark: black screen, slightly lighter cards,
hairline borders (white 6-7%). Token shadows are small (radius 8, y 3 dark; 6 and 2 light). Roadster has
no shadow offset; its edge is a 38%-red hairline plus a soft red glow (radius 10).

## 7. Do and don't

- Do read colors, corners and spacing from the active theme; do add a Roadster and Tesla check when
  adding a view.
- Do keep one accent per screen. Do use SF Symbols at light or regular weight.
- Don't hard-code hex, point sizes or corner radii in views; screens that do look wrong under Roadster.
- Don't use colored icon chips in the Tesla look (they belong to the Default theme).
- Don't add gradients, glassy blurs or new shadows to cards (`RoadScenery` heroes are the exception); don't animate numbers or add looping motion.
- Don't show internal IDs, ad unit IDs or debug readouts to end users.

## 8. Responsive behavior and accessibility

- `horizontalSizeClass == .regular` switches padding, column count and the split layout; test iPhone,
  iPad portrait and iPad landscape.
- Honor `AppUISettings.motion` (`full`, `reduced`, `none`): the card scroll effect (opacity 0.72,
  scale 0.985) runs in `full` only; `reduced` fades; `none` is static. Honor `haptics`.
- Controls have accessibility labels and hints ("Opens Garage"); decorative glyphs are hidden from
  VoiceOver; rows combine their children into one element.
- Roadster forces Dark appearance when selected; keep contrast of its red-on-black text in mind
  (secondary and tertiary reds are intentionally dim; do not use tertiary for anything essential).

## 9. Prompt guide for agents

When asked to change or add UI in this app:

1. Find the active theme plumbing first: `themeBox` (`AppThemeSpec`) and `brandTheme` in the
   environment. Use its roles. Do not invent colors.
2. Reuse the building blocks in `TeslaAppStyle.swift` before making new ones.
3. Put new settings or debug info behind Debug builds or Settings, never on user-facing screens.
4. Check the result in Tesla dark, Tesla light, and Roadster, at default and accessibility text sizes,
   on iPhone and iPad.
5. This repo's CI builds only non-draft PRs, so mark a PR ready for review to get a build. A green build
   does not show how a screen looks; say what you did not verify visually.

Starting prompt: "Add a <screen> using the Tesla look: black canvas, `TeslaListRow` rows in cards,
monospaced figures, one accent, no icon chips, no new shadows. Read colors from the active theme."
