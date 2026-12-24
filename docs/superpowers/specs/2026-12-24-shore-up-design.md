# Shore up: warnings, Tailscale, tailnet-readiness, robustness — design

Date: 2026-12-24. Status: approved in conversation; foundation before the
handoff's perf/d2l work, which stays out as its own future projects.

## Intent and why

The tree is green (`just verify`, per the 23 December handoff) but three
compiler warnings have accumulated because only the test build fails on
warnings. The console binds loopback only, so it cannot be reached over
Tailscale, which is how the owner develops across machines. Once other
machines can reach it, the web surface needs shoring up: an optional
access token, a request-body cap, and containment for unexpected
exceptions.

## Goals

- `cabal build` emits no warnings, and fails on any future warning.
- `just serve-ts` (and `HOST=… just run`) serves the console on the
  tailnet, reachable as `http://<ts-ip>:8080` and as the machine's
  `.ts.net` name. Default (no `HOST`) stays loopback, unchanged.
- Optional `GOODWARD_TOKEN`: unset behaves exactly as today; set, every
  request must carry it — cookie, `?token=` (sets the cookie, redirects),
  or `Authorization: Bearer` for curl.
- Requests declaring `Content-Length` over 1 MiB are refused (413).
- The repl survives any statement's unexpected exception: the statement
  ends, the session stays. `PORT=abc` prints a friendly error, not
  `Prelude.read: no parse`.
- Full `just verify` green; every new behaviour pinned in WebSpec.

## Non-goals and anti-goals

- No multi-session console, no HTTPS of our own (Tailscale encrypts
  transport; `tailscale serve` in front gives TLS if wanted — and works
  after this change, since its Host header is a `.ts.net` name).
- The `HX-Request` rule on POSTs is untouched — it stays the CSRF line.
- The handoff perf list (group-aggregate pushdown, text-read micro-opts)
  and wider d2l chapters are separate projects.
- Token comparison is not constant-time; stated in the README as a limit,
  fine for a personal tailnet, never hidden.

## Approaches

- **Binding.** (a) a `HOST` env var beside `PORT`, default loopback —
  picked; (b) always bind `0.0.0.0` — exposes the LAN too, against the
  point of tailnet-only access; (c) `tailscale serve` only — still needs
  the guard change plus a manual proxy step.
- **`HOST=ts`.** The value `ts` resolves the machine's Tailscale address
  by enumerating interfaces for one in `100.64.0.0/10` (the `network`
  package, already in the build's closure through warp) — so the just
  recipe needs no `tailscale` CLI inside the devenv shell. If none is
  found: a clear error, and the server does not start.
- **Host guard.** Extend the allow-list to IPs in `100.64.0.0/10`, the
  IPv6 ULA prefix `fd7a:115c:a1e0::/48`, and names ending `.ts.net` —
  those can only mean your tailnet, so the DNS-rebinding property holds.
  Bare MagicDNS short names stay refused (use the full name); a missing
  Host header stays allowed (non-browser clients).
- **Token.** (a) cookie + `?token=` + Bearer — picked, rides htmx
  automatically; (b) HTTP Basic — browser prompt is ugly, logout awkward;
  (c) no token — wrong once the tailnet is shared.
- **Body cap.** Check `Content-Length` in a tiny middleware; no new
  dependency.

## Decided

- `serve` (app/Main.hs) reads `HOST`; the startup line prints the bound
  address; `PORT` that does not parse gets a friendly error.
- Middleware order: `securityHeaders . tokenAuth . bodyCap . ownPageOnly`
  around servant. `tokenAuth` and `bodyCap` live in `Web.Server`,
  exported, so WebSpec tests them directly; `Main` stays thin.
- Cookie: `HttpOnly`, `SameSite=Strict`, no `Secure` flag (the transport
  is WireGuard-encrypted and the console is plain http) — noted in the
  README.
- Warnings: rename the local `build` in `reshapeValue` (Array/Prim.hs)
  and the local `step` in `applyOps` (Array/Eval.hs), drop the unused
  `foldl'` import; add `-Werror` to the shared `ghc-options` in
  goodward.cabal (devenv pins GHC 9.12.4, so new-GHC warnings cannot
  ambush the build).
- Robustness: the statement runner catches non-`SqlError` exceptions on
  the repl and web paths and renders them as language errors — rethrowing
  async exceptions (Ctrl-C, warp's thread management) untouched. Probes
  come first: confirm the repl dies on runaway recursion before fixing.
- A new just recipe `serve-ts` runs `HOST=ts cabal run goodward -- serve`.
- README: the loopback sentence, a Tailscale section, the token and its
  limits, the body cap; the "Known limits" line about 127.0.0.1 updated.
- Tests: WebSpec for the new Host rules, token on/off (cookie, query,
  Bearer, 401), body cap, and the exception-containment path.

## Left to the builder

- The exact repl probe (a runaway-recursive definition) and anything else
  the sweep turns up: fix it or list it honestly.
- The token middleware's exact shapes (401 page wording, redirect target
  after `?token=`).
- README/justfile wording, in the project's voice.
