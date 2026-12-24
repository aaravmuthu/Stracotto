<p align="center">
  <img src="Resources/icon-source-1024.png" width="148" alt="Stracotto">
</p>

<h1 align="center">Stracotto</h1>

<p align="center">
  <b>Low and slow battery care for your Mac.</b><br>
  A charge limit, live power flow and every number that matters, right in your menu bar.
</p>

<p align="center">
  <a href="https://github.com/aaravmuthu/Stracotto/releases/latest/download/Stracotto.dmg"><b>⬇&nbsp; Download for Mac</b></a>
  &nbsp;·&nbsp; macOS 27 &nbsp;·&nbsp; Apple silicon MacBooks &nbsp;·&nbsp; Free
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="Stracotto popover while charging and on battery" width="100%">
</p>

---

## See where every watt goes

<p align="center"><img src="docs/images/power-flow.png" alt="Power Flow" width="100%"></p>

**Power Flow** draws your Mac's power as it moves: from the charger or battery, into the Mac, and out to the CPU, GPU,
display and everything else. (The GPU and display branches are estimates: macOS only reports their power to root, so
Stracotto derives them from GPU load and your backlight level.) Each branch carries its live wattage and the colour flows the way the energy does:
aqua as it leaves the battery, blue through the Mac, lavender at the CPU, rose at the GPU, amber at the display, gold
into green while charging.
Tap any node for the detail behind it: the apps working your CPU, your display's brightness, the charger's negotiated
voltage, the battery's health.

## A proper home for it all

<p align="center"><img src="docs/images/window.png" alt="The Stracotto window" width="100%"></p>

Open the dashboard for the full picture: your battery drawn large, Power Flow, the last 24 hours and the battery's
condition on one page, with charge limits, schedules, alerts and appearance a click away.

## Keep your battery young

Lithium-ion cells age fastest when they sit full. Stracotto holds your Mac at **80, 85, 90 or 95 %** using macOS's own
charge limit, so it keeps working after you quit and stays in sync with System Settings. Drag the marker on the bar or
pick from the Limit chip; every step clicks into place with a haptic tick.

Need a full battery for the day? **Top Up** charges to 100 % once (green stripes roll through the bar while it does),
then goes back to your limit when you unplug. Tap it on battery and it waits for the next plug-in.

## Every state, at a glance

<p align="center"><img src="docs/images/states.png" alt="Typical load, charger plus battery, low battery" width="100%"></p>

The bar tells you what the battery is doing before you read a number: green while charging, blue while it rests at the
limit, silver on battery, orange when the charger can't keep up, and red when it's low. The charge and time left sit in
large type above it. Time remaining comes straight from the battery's gas gauge, and
while charging it counts down to *your limit*, not to 100 %, accounting for the slower top end of a charge.

## A battery icon that's alive

<p align="center"><img src="docs/images/menubar.png" alt="Menu bar battery" width="100%"></p>

Stracotto's menu bar battery takes the place of the system one. The percentage sits inside the cell, it flashes green
with a sweep of light the moment you plug in, turns red when you're low, and a flame appears when an app starts pulling
serious power. Add temperature, watts or time remaining beside it, or switch to a text-only style. The time readout carries its own
icon: a clock on battery, a softly glowing green bolt while charging, a yellow plug when you're plugged in but not
filling.

## A welcome worth opening

<p align="center"><img src="docs/images/welcome.png" alt="The first-launch welcome" width="100%"></p>

The first time you open Stracotto it walks you through the setup in five short pages: pick where charging stops
(drag the bar or tap a chip), see Power Flow, find Stracotto in the menu bar, and choose whether it opens at login.
Nothing changes until you tap. Replay it any time from Settings → General.

## Remembers how you use it

<p align="center"><img src="docs/images/history.png" alt="Battery history" width="100%"></p>

**History** keeps a reading a minute for 30 days: charge, power and temperature, coloured by whether you were plugged in,
with sleep shown as a gap. From that it works out how long a full charge really lasts you, how much you lose while
asleep, and how long the battery sits near full. Health and cycle count are noted once a day and kept for good, so you
can watch the battery age. It all stays on your Mac, and you can export it as CSV.

## Updates itself

Stracotto checks for a new version once a day and offers it in a standard update window; Settings → General has
**Check for Updates…** and a switch for the daily check. Every update is signed with a private key only the
maintainer holds, and the app refuses anything that doesn't verify, so a tampered download is never installed.

## Everything else

- **Apps Using Significant Energy:** per-app watts from the kernel's energy counters, with one-click Quit
- **Specifications:** maximum capacity (matching System Settings), cycles, temperature, current, voltage, power and
  system load
- **Schedule:** set limits or Top Up on a timetable, with templates, catch-up after sleep and history
- **Alerts:** optional notifications when charging reaches your limit, the battery is low or hot, or the charger can't
  keep up
- **Shortcuts and Siri:** Set Charge Limit, Top Up Battery and Get Battery Details, ready for your own automations
- **Make it yours:** System, Light or Dark; Liquid Glass (the default) or solid surfaces; choose which widgets the popover shows
- **Light on your Mac:** the popover's animations only run while it's open, and they run on Core Animation's
  compositor rather than in the app, so Stracotto sits at about 0 % CPU whether it's closed, open or showing the
  menu bar flame

## Install

1. [Download **Stracotto.dmg**](https://github.com/aaravmuthu/Stracotto/releases/latest/download/Stracotto.dmg), open it
   and drag Stracotto onto Applications.
2. Open it. The first launch may ask you to confirm: right-click → **Open**, or allow it in
   System Settings → Privacy & Security.
3. Follow the welcome. It also offers a shortcut to hide the system battery icon (System Settings → Control Center →
   Battery) so Stracotto's takes its place.

<details>
<summary><b>Build from source</b></summary>

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Stracotto.xcodeproj -scheme Stracotto -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Stracotto.app
```

Developer flags: `--dump` prints the live battery reading, `--snapshot <dir>` renders the popover in every state,
`--flow-frames <dir>` renders Power Flow over time, `--export-icon <file.png>` renders the app icon,
`--preview <state|flame>` opens the popover (or the menu bar flame) in a live window, and `--onboarding` replays the
welcome.

`tools/release.sh <version> <build>` bumps the version, builds, makes the DMG and signs the update feed, then prints
the `gh release create` command to publish it (it never publishes by itself).

`xcodebuild test -project Stracotto.xcodeproj -scheme Stracotto -derivedDataPath build` runs the logic tests; they never
launch the app or touch your charge limit.

`swift tools/readme-images.swift <snapshot dir> docs/images [history.png] [dashboard.png]` rebuilds this page's pictures from
`--snapshot` output.

`tools/make-dmg.sh` builds the drag-to-Applications disk image (`--notarized` drops the right-click hint from its
background).
</details>

<details>
<summary><b>How charge control works on macOS 27</b></summary>

macOS 27 removed the SMC keys older tools relied on (`CH0B`, `CH0C`, `CHTE`), and the new ones (`CHLS`, `CH0J`) and the
`IOPSLimitBatteryLevel` SPI reject even root. The Battery settings pane uses PowerUI's `PowerUISmartChargeClient`,
which accepts `getMCLLimit`, `setMCLLimit:` (80–100 in steps of 5) and `temporarilyOverrideMCLTargetSoC:` from a normal
app, with no helper or admin rights. See `App/MCLClient.swift`; the probes in `tools/` document how it was found.

Discharge, Heat Protection, Sailing Mode, Calibration, the MagSafe LED and limits below 80 % appear in Settings as
**Saved only**: macOS's limit can't enforce them, and they need a privileged helper that isn't written yet.
</details>

<p align="center"><sub>Made in Frisco, TX · Stracotto is an Italian braise, cooked low and slow for hours. Your battery deserves the same.</sub></p>
