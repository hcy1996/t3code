# T3 Code (Personal) — project rules

This repo is a personal fork of `pingdotgg/t3code`, maintained on the `personal` branch.
`origin` is the personal fork; `upstream` is the official repo.

## Hard rule: no telemetry, no third-party reporting

Never send product analytics, usage events, relay traces, or any other telemetry to `t3.codes`,
Axiom, or any third party.

- When syncing official upstream code (rebase/merge, e.g. `./update-personal.sh`), **reject any
  upstream change that re-enables telemetry or reporting.** Resolve conflicts in favor of the
  disabled state.
- If upstream adds a new telemetry/reporting surface, disable it in the same pass, extend the
  guards in `update-personal.sh`, and update `docs/personal/personal-fork.md`.

Enforcement points (do not remove):

- `apps/server/src/telemetry/AnalyticsService.ts` — `enabledByDefault` / `enabledAtStartup`
  are forced to `false`.
- `apps/desktop/src/main.ts` — forces `DO_NOT_TRACK=1`, `T3CODE_TELEMETRY_ENABLED=false`,
  `T3CODE_OTEL_SDK_DISABLED=1`.
- `apps/desktop/src/backend/DesktopBackendConfiguration.ts` — passes the same overrides to the
  embedded server.
- `apps/server/src/telemetry/AnalyticsService.test.ts` — deleted on purpose; do not restore it
  from upstream. `update-personal.sh` fails if a rebase brings it back.

Full details: `docs/personal/personal-fork.md`.
