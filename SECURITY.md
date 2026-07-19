# Security and privacy

Kimi Quota Widget Lite is intentionally limited to read-only quota display.

## It does not

- request macOS Accessibility or Screen Recording permission;
- read conversations, Kimi Code session files, prompt history, or project files;
- send your token or API key anywhere other than Kimi's own servers;
- include telemetry, analytics, update downloads, or third-party requests;
- modify, delete, or write any Kimi data — it only reads quota.

## It does

- read the OAuth credential written by your own `kimi login` at `~/.kimi-code/credentials/kimi-code.json` (falling back to the legacy `~/.kimi/credentials/kimi-code.json`), or a `sk-kimi-` API key you paste yourself, which is stored only in the macOS Keychain (service `com.makerjackie.kimi-quota-lite`);
- refresh the access token over HTTPS against `https://auth.kimi.com/api/oauth/token` before it expires (access tokens live ~15 minutes), and atomically write the rotated credential back to the same file with mode 0600;
- call the read-only endpoint `https://api.kimi.com/coding/v1/usages` every five minutes and on manual refresh;
- persist a minimal local widget snapshot in the App Group container.

No other hosts are contacted. The only outbound requests are the two endpoints above.

## Stored fields

- window name and identifier;
- plan label;
- remaining percentage;
- quota-window duration;
- reset timestamp;
- snapshot timestamp.

Tokens are never copied into the snapshot, logs, or any other file.

## Ad-hoc local builds

Ad-hoc local builds mirror the same minimal snapshot to `~/Library/Application Support/KimiQuotaLite/`. The main app runs unsandboxed (`ENABLE_APP_SANDBOX: NO`) — this is what lets it read the CLI credential file without any extra permission prompt; the widget extension stays sandboxed and only reads the snapshot file.

## Credential safety notes

- Refresh tokens rotate: every refresh returns a new `refresh_token`, which the app writes back immediately. If you run the Kimi CLI at the same moment, the CLI may refresh independently; the worst case is the CLI asks you to `kimi login` again — no data is lost.
- If you ever believe a token was exposed, revoke it by running `kimi login` again (rotates the credential) and remove any API key from the Kimi Code console, then use "Clear API Key" in the app menu.

Report security issues privately to the maintainer of your fork. This derivative does not inherit the original project's automatic-update trust path.
