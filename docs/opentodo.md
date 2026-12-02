# OpenTodo

OpenTodo is the fleet's task manager, published at `https://todo.shrublab.xyz` from
`oci-melb-1`. It replaced tududi (D-139). The operator steps are in
[the runbook](runbooks/opentodo.md).

## Package

`pkgs/opentodo` builds the server from the pinned release source, with the web app built by
`buildNpmPackage` and embedded at build time. The release publishes
`opentodo-web-manifest-v<version>.json`, the web app's file list signed by upstream's release
key. The web build compares that manifest's payload with the one it generated and installs the
release's copy only when the two are identical; otherwise the build fails. The deployed server
therefore serves files this repository built, under upstream's signature, and installed apps
see an officially signed app.

`passthru.tests.signed` (the flake check `opentodo-signed`) starts the built server and runs
upstream's `websign verify -require-signed` against it. Updates arrive through the package
batch (`ci.updates.packages.opentodo`); a release whose web build is not byte-identical fails
there and leaves the running pin in place.

## Service

The `opentodo` aspect runs the package as the static `opentodo` account, listening on
`127.0.0.1:3002`, with its state in `/srv/data/opentodo`. `services.opentodo.settings` is the
server's `OPENTODO_*` environment; every value the aspect sets is a default a host can override.
The secrets reach the unit only through the sops-rendered environment file.

| Feature | Setting | Note |
| --- | --- | --- |
| Single sign-on | `OIDC_*`, `OIDC_SSO_ONLY=true` | members sign in through Authentik; the owner keeps a password |
| Sign-up through the provider | `ALLOW_SIGNUP=true` | SSO-only refuses password registration, so only a provider identity creates an account |
| Web push | `PUSH=on` | push services see only encrypted ids |
| Maps and place search | `MAPS=on` | the server proxies OpenFreeMap tiles and Photon search; browsers never contact them |
| Automations | `AUTOMATIONS=on` | |
| CalDAV and its push | `CALDAV`, `CALDAV_PUSH` | push tells the client's push service when a list changes, never what |
| Calendar feeds | `CALENDAR_FEEDS` | |
| MCP and assistant changes | `MCP`, `MCP_WRITES` | changes still need a per-account opt-in and an `agent`-scoped token |
| Mail | `SMTP_*` | through the fleet relay as `todo@shrublab.xyz` |

`CALDAV`, `CALDAV_PUSH`, `CALENDAR_FEEDS`, `MCP` and `MCP_WRITES` are presets: they set the owner's
switch on the first start only, and the Settings panel decides afterwards. The others lock
their setting.

Not configured:

| Feature | Reason |
| --- | --- |
| Email to task | needs a dedicated IMAP mailbox |
| Speech to text | needs a separate transcription service |
| Google and Microsoft calendar sync | needs third-party OAuth clients |
| Webhooks to private addresses | would let a webhook reach the tailnet |
| Scheduled backups | state-backups owns recovery |

## Accounts

The first visitor who presents the setup token becomes the owner. The token is
`opentodo/setup_token` in `secrets/services/opentodo.yaml`. Under SSO-only, the owner signs in
with a password at `/?owner=1`; that account is the break-glass path when Authentik is
unavailable.

OpenTodo links an Authentik identity by issuer and subject. A new identity with a verified
email creates a member account, because sign-up is open; SSO-only is what keeps that sign-up
from accepting passwords, so turning SSO-only off also opens password registration. The owner's
linked identity lives in OpenTodo's database: it is set once during acceptance and comes back
with a database restore.

## State

`/srv/data/opentodo` holds `opentodo.db` (SQLite in WAL mode), `attachments/`,
`push_vapid.pem` (the push key pair, which existing push subscriptions are bound to) and, when
the owner enters credentials in Settings rather than the environment, `secrets/`. The server
also keeps `tmp/`, `cache/` (map tiles), two lock files and `backups/` (its own copy before a
schema migration).

State-backups exports the database with `sqlite3 -readonly .backup` before the capture, so a
missing database fails the capture instead of being created empty. It copies the rest of the
directory raw, without the live database files and without what the server recreates or what
duplicates the export.
