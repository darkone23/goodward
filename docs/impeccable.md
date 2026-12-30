# Impeccable design tooling

Impeccable (<https://impeccable.style>) is installed for this repository as
an OpenCode project skill and command under `.opencode/`.

## What was installed

- `.opencode/skills/impeccable/` — the skill, references and bundled
  detector/launcher scripts.
- `.opencode/commands/impeccable.md` — the `/impeccable` command entry.
- `.impeccable/config.json` — shared project configuration (design hook
  enabled, finding limits).
- `.impeccable/config.local.json` — local hook consent, deliberately
  gitignored.

Installed with:

```bash
npx impeccable install --providers=opencode --scope=project --yes
npx impeccable hooks on
```

Setup/check commands:

```bash
npx impeccable doctor --json
.opencode/skills/impeccable/scripts/impeccable context
.opencode/skills/impeccable/scripts/impeccable hooks status
```

## Current setup notes

- **OpenCode hooks are manual.** Impeccable currently wires automatic
  per-edit hooks for Claude Code, Codex, Grok, Copilot, Hermes, Pi,
  DeepSeek and Gemini; OpenCode has the skill and command but no automatic
  manifest. `impeccable context` therefore reports
  `MANUAL_DETECTOR_REQUIRED`: after web UI changes, run
  `.opencode/skills/impeccable/scripts/impeccable detect --json --changed`
  (or pass the changed files when git is unavailable).
- **Product context.** `PRODUCT.md` records the interview answers: the
  primary user is a learner exploring locally, positioning is a learnable
  programming microworld, and design work must keep checked values, no
  build step/offline assets, accessible gentle defaults and honest
  computation.
- **`docs/design.md` is a language/product design document, not a visual
  `DESIGN.md`.** Before `PRODUCT.md` existed, the scanner briefly treated
  the filename as the visual system and reported a stale `ref/a.c` mention
  and missing visual tokens; after `PRODUCT.md` the doctor is clean and
  `designPath` is `null`. Add a root `DESIGN.md` only when the visual
  system is deliberately recorded (via `/impeccable document`), so this
  document is not mistaken for it.
- **Detector status:** `impeccable detect --json assets/app.css
  assets/theme.css assets/app.js` returned `[]` after the motion/control
  pass; `impeccable doctor --json` returned no findings.

## Chrome and screenshots

`devenv.nix` exports `IMPECCABLE_BROWSER`, `CHROME_PATH` and
`PUPPETEER_EXECUTABLE_PATH` pointing at the Nix-built Chromium from
`playwright-driver.browsers-chromium` (resolved through its `passthru.entries`
so nixpkgs updates keep the path right). `impeccable shot <page>` therefore
works inside the dev shell with no extra `PUPPETEER_EXECUTABLE_PATH`, CDN
download or system browser; outside `devenv shell`, the fallback in
`~/.cache/ms-playwright` may be an unpatched download lacking NixOS
libraries. `just browser-test` keeps using the same Chromium through
`PLAYWRIGHT_BROWSERS_PATH`.

## How to use it

- `/impeccable init` records product context in `PRODUCT.md`.
- `/impeccable critique <surface>` or `/impeccable audit <surface>` reviews
  a page; `animate`, `polish`, `adapt` and `clarify` cover focused passes.
- The skill's reference files live under `.opencode/skills/impeccable/reference/`.
- Files intended for the repository: `.opencode/`, `.impeccable/config.json`,
  `PRODUCT.md`, an eventual root `DESIGN.md` and `.impeccable/surfaces/`.
  Keep `.impeccable/config.local.json` local.
