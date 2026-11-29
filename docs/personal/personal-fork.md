# Personal fork conventions

This is a personal fork of `pingdotgg/t3code`, maintained on the `personal` branch.

## Remotes

- `origin` — `https://github.com/hcy1996/t3code` (this fork)
- `upstream` — `https://github.com/pingdotgg/t3code` (official)

## Hard rule: no telemetry, no third-party reporting

This fork must never send product analytics, usage events, relay traces, or any other telemetry
to `t3.codes`, Axiom, or any other third party.

When syncing official upstream code (rebase/merge, e.g. `./update-personal.sh`), **reject any
upstream change that re-enables telemetry or reporting.** Keep the local kill-switches; resolve
conflicts in favor of the disabled state.

Enforcement points:

- `apps/server/src/telemetry/AnalyticsService.ts` — `enabledByDefault` and `enabledAtStartup`
  are forced to `false`, so product events can never be queued or flushed.
- `apps/desktop/src/main.ts` — forces `DO_NOT_TRACK=1`, `T3CODE_TELEMETRY_ENABLED=false`,
  `T3CODE_OTEL_SDK_DISABLED=1` for the Electron main process and everything it spawns.
- `apps/desktop/src/backend/DesktopBackendConfiguration.ts` — passes the same overrides to the
  embedded server child process.
- `apps/server/src/telemetry/AnalyticsService.test.ts` — intentionally deleted. Its tests assert
  upstream opt-in telemetry, which this fork removed. `update-personal.sh` fails if a rebase
  brings the file back.

Context:

- Relay tracing only exports when the build bakes `VITE_RELAY_OTLP_*` values; this fork's build
  does not set them.
- Agent feedback is off by default and requires an explicit approval card.
- Desktop auto-update normally polls a GitHub release feed; this fork's local build does not
  configure one — updates are handled by `update-personal.sh`.

If upstream adds a new telemetry/reporting surface, disable it in the same pass, extend the
guards in `update-personal.sh`, and update this document.
