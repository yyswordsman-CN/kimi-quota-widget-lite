# How it works

## Data flow

1. The menu-bar app (`KimiQuotaLite`) refreshes every 5 minutes or on demand.
2. Each refresh first resolves credentials: the API key in the macOS Keychain wins; otherwise it looks for `~/.kimi-code/credentials/kimi-code.json` (written by the current Kimi Code CLI) and the legacy `~/.kimi/credentials/kimi-code.json`, picking the one with the newest modification time.
3. It calls `GET https://api.kimi.com/coding/v1/usages` with `Authorization: Bearer <token>`, `User-Agent: KimiCLI/1.6`, and `Accept: application/json`.
4. The response is mapped onto the same data model as the Codex edition, written to a snapshot file, and rendered by the menu bar and the widget.

## Endpoint and field mapping

`GET /coding/v1/usages` is the endpoint the Kimi CLI's own `/usage` command calls (undocumented). The relevant part of a real response:

```json
{
  "user": { "membership": { "level": "LEVEL_ADVANCED" } },
  "usage":   { "limit": "100", "used": "3",  "remaining": "97", "resetTime": "2026-07-26T00:48:10.191705Z" },
  "limits": [
    { "window": { "duration": 300, "timeUnit": "TIME_UNIT_MINUTE" },
      "detail": { "limit": "100", "used": "13", "remaining": "87", "resetTime": "2026-07-19T05:48:10.191705Z" } }
  ]
}
```

Mapping rules:

- The `limits[]` element with `window.duration == 300` and `timeUnit == "TIME_UNIT_MINUTE"` → the **5-hour window** (menu-bar headline, widget ring).
- Top-level `usage` → the **weekly quota** (secondary window, shown as 10080 minutes).
- `remaining / limit × 100` = remaining percentage. `limit`/`remaining` arrive as **strings**; parsing also tolerates numbers because the upstream field types have drifted before.
- `resetTime` is ISO-8601 (with fractional seconds); parsing tolerates the no-fraction form too.
- `user.membership.level` → plan label (`LEVEL_ADVANCED` → `Advanced`; unknown `LEVEL_X_Y` values fall back to title-cased words).
- `totalQuota` is always 99 (a known upstream bug) and `parallel` is unrelated to quota — both ignored.

## User-Agent gating

The endpoint requires a `KimiCLI/x.y` User-Agent and returns 403 otherwise. The app pins `KimiCLI/1.6`; if Moonshot tightens this check, the string needs a bump.

## Token refresh

- Access tokens live ~900 seconds. Before each fetch, if `expires_at` is under 300 seconds away, the token is refreshed first:
  `POST https://auth.kimi.com/api/oauth/token` (`application/x-www-form-urlencoded` with `client_id`, `grant_type=refresh_token`, `refresh_token`; the client_id is Kimi Code's official public value `17e5f671-d194-4dfb-9706-5516cb48c098`).
- Refresh tokens **rotate**: the new `refresh_token` from the response is written back to the credential file together with the new `access_token` and `expires_at` (now + `expires_in`), **atomically** (temp file + `replaceItemAt`, mode 0600, parent directory 0700). The file is re-read first so fields written concurrently by the CLI are not lost.
- If a usages request returns 401 while CLI credentials are in use, the token is force-refreshed once and retried once; persistent failure enters the "not logged in" state.
- API keys (`sk-kimi-`) are never refreshed; 401/403 goes straight to "not logged in".

## Signed-out behavior and auto-recovery

With no credential file and no API key, the menu shows "Not logged in · how to sign in", which explains `~/.kimi-code/bin/kimi login`. Every refresh re-probes for the credential file, so after you sign in the next refresh recovers automatically — no app restart needed.

## Widget data sharing

The snapshot format matches the Codex edition: `WidgetQuotaSnapshot { windows: [WidgetQuotaWindow], fetchedAt }`, read/written through three candidate paths (the App Group container, `~/Library/Application Support/KimiQuotaLite/`, and the explicit Group Containers path) so both properly-signed and ad-hoc builds work. The widget extension never touches the network — it only reads the snapshot; the main app calls `WidgetCenter.reloadTimelines` after saving.

## Differences from the Codex edition

| Aspect | Codex edition | Kimi edition |
|---|---|---|
| Data source | local `codex app-server --stdio` (JSON-RPC) | HTTPS `api.kimi.com` (REST) |
| Auth | piggybacks on the Codex desktop login, never touches tokens | reads the CLI credential file / a Keychain API key, refreshes tokens itself |
| Outbound requests | none | `auth.kimi.com` and `api.kimi.com` only |
| Sandbox | main app unsandboxed | main app unsandboxed (required to read the credential file) |

## Known limitations

- The endpoint is undocumented; fields or UA gating may change. Parsing is tolerant (string/number coercion, dual ISO formats, unknown-level fallback), but upstream changes may still require an update.
- With rotating refresh tokens, if the Kimi CLI refreshes at the same moment as the app, the CLI may ask you to `kimi login` again (low probability, no data loss).
