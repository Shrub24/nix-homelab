# Design

## Context

See `proposal.md` for scope and the operator's choices (tududi removed without migration, route `todo`, connected features on unless there is a reason).

Research inspected OpenTodo `v1.13.3` (2026-12-02, AGPL-3.0): its self-hosting handbook, configuration reference, SSO, backups, maps, MCP, CalDAV, push and outgoing-email documentation, `go.mod`, `web/package.json`, the Makefile and the release assets. The release publishes static `opentodo-linux-{amd64,arm64}` binaries, the distroless image `ghcr.io/opentodoapp/opentodo`, and `opentodo-web-manifest-v<version>.json`, the web app's file list signed by the upstream release key (fingerprint `d463e1ee…e043`). OpenTodo is not in nixpkgs.

A throwaway prototype (`/tmp/opentodo-proto/default.nix`, against this repository's pinned nixpkgs) established these facts on x86_64:

- The web app builds with `buildNpmPackage` (npm root `web`, upstream's own `npm run build`) under nixpkgs' Node 24.22.3. Upstream builds its image with Node 26.
- The server builds with `buildGoModule` (`CGO_ENABLED=0`, `subPackages = [ "cmd/opentodo" ]`, `-X main.version=v<version>`) under nixpkgs' Go 1.27.4. go.mod declares `go 1.26.0`, and SQLite is the pure-Go `modernc.org/sqlite`.
- All 555 files of the built web app match the signed release list by SHA-256 and size. The generated manifest's `format` and `payload` fields equal the release's byte for byte, so the release's signature envelope applies to the local build unchanged.
- Upstream's `websign verify` reports the unmodified local build as `self-built, not signed, every file matches`. With the release's manifest embedded and `-require-signed`, it reports `signed by OpenTodo (D463 E1EE 47F9 F29B), every file matches`. `/healthz` answers `ok`, version `v1.13.3`.
- Cold build on home-forge: about 8.5 minutes for the web app (including the npm dependency fetch) and about 2.5 minutes for the server. The 52.9 MB binary is the same size as the release binary.
- A fresh data directory holds `opentodo.db`, `attachments/`, `tmp/`, `opentodo.lock` and `opentodo-jobs.lock`.

Not established: aarch64 byte-equality (no aarch64 builder was reachable), whether the Go test suite runs in the sandbox, and which files enabling push or SMTP adds to the data directory.

Precedents: tududi (`modules/apps/tududi.nix`) is the shape being replaced. Memos and Actual are native aspects on the same host. `pkgs/degoog` and `pkgs/windows-dj-setup` show local packages with `passthru.updateScript` and a `ci.updates.packages` registration. The GeoPulse source build (Maven and npm fixed-output fetches) was retired for the official images in `szzynwqvtnzs`, because every bump regenerated platform-specific hashes by hand.

## Goals / Non-Goals

**Goals:** own the build without giving up the release signature; keep the package idiomatic enough to propose to nixpkgs unchanged; keep the aspect the same shape as the other native apps on `oci-melb-1`.

**Non-Goals:**
- the `ot` CLI, browser extension and mobile builds
- an upstreamed NixOS module
- a local web-signing key
- Photon or tile self-hosting, an STT service, an IMAP mailbox for email-to-task
- Google/Microsoft calendar sync, provider sign-out, the Apple push relay
- migrating tududi data
- deploying during implementation

## Decisions

### PKG-1 — An idiomatic source package

`pkgs/opentodo/default.nix` is a plain `callPackage` derivation with no repository imports, so it moves to `pkgs/by-name/op/opentodo/package.nix` unchanged:

- `src` is `fetchFromGitHub` at tag `v${version}`.
- `web` is a `buildNpmPackage` (`npmRoot = "web"`, `npmDepsHash`), exposed as `passthru.web`.
- The server is a `buildGoModule` with `vendorHash`. It copies `web`'s output into `internal/web/dist` in `preBuild`, and its `overrideModAttrs` clears that step so the module fetch does not depend on the web build.
- `meta` declares `license = lib.licenses.agpl3Only`, `mainProgram = "opentodo"` and `platforms = lib.platforms.linux`.

Keep `doCheck` on if upstream's Go tests pass in the sandbox once `internal/web/dist` is populated. Skip individual tests through `checkFlags` only when they need the network, and name each skip.

The package lives in this repository rather than as a flake input because nothing upstream publishes a Nix expression, and `pkgs/` is the established home for locally owned packages.

**Alternatives:**
- The official image keeps the signature for free but leaves the build unowned and adds podman to the unit.
- The release binary has the same signature and ownership trade-off as the image, plus a hash per architecture.
- Both stay available as the fallback in RISK-1.

### PKG-2 — The release signature, gated by byte-equality

The web derivation fetches `opentodo-web-manifest-v${version}.json` from the release with `fetchurl`. After `npm run build` it compares the `format` and `payload` fields of the generated `internal/web/dist/app-manifest.json` with the release's using `jq -e`:

- **Equal:** install the release's manifest in its place. The envelope then carries upstream's signature over bytes this build produced.
- **Unequal:** fail with a message naming the mismatch.

No other file is replaced, so the served code is always this build's own.

This is the only way to stay on the signed path without trusting upstream's binary:

- A self-built app would put new devices in `self-built` mode.
- After an earlier signed install it would be rejected once upstream turns on refusal: signed mode never moves back (upstream's signed-app documentation).
- A local key would need its own rotation and custody.

The gate turns any reproducibility regression into a build failure rather than a silent mode change.

### PKG-3 — Updates through the package batch

Register `ci.updates.packages.opentodo = { }` in the owning module. The package's `passthru.updateScript` does two things:
1. Runs `nix-update` with `--subpackage web`, which moves the version, the source hash, `npmDepsHash` and `vendorHash`.
2. Refreshes the manifest `fetchurl` hash for the new tag.

The batch accepts a refreshed candidate only once the checks pass (D-138), so a release that breaks byte-equality stays a failed candidate and the running pin is unchanged.

### SVC-1 — A native hardened unit in the aspect

`modules/apps/opentodo.nix` publishes `flake.modules.nixos.opentodo`; selection deploys it. The package comes from `config.repo.packages.opentodo`, published through `modules/flake/fleet-packages.nix` and `modules/flake/packages.nix`.

The unit has the following shape:

- **Account and data:**
  - A static `opentodo` user and group.
  - `/srv/data/opentodo` created `0700` by tmpfiles.
  - `RequiresMountsFor` on the data path.
- **Hardening:**
  - `ProtectSystem=strict` with `ReadWritePaths` on the data directory.
  - `NoNewPrivileges` and `PrivateTmp`.
  - Upstream's systemd recipe extended by the usual `Protect*` and `RestrictAddressFamilies` set, verified with `systemd-analyze security` on the evaluated unit.
- **Restart:** `Restart=on-failure`. A web restore exits with status 75 and is completed by the next start.
- **Failure notification:** `services.notify.events.opentodo.failure` registered. The notify aspect applies `RestartMode=direct` and the finite start limit (D-131).

Configuration is `services.opentodo.settings`, an attribute set of `OPENTODO_*` strings rendered as `Environment=`, with fleet defaults set through `mkDefault` so a host can override any of them:

- `ADDR`: `127.0.0.1:<route port>`
- `DATA_DIR`: `/srv/data/opentodo`
- `BASE_URL`: the route's `publicUrl`

The upstream default for trusted proxies (loopback and private networks) already covers the edge on the same host.

Port: reuse 3002, which tududi frees on `oci-melb-1`, rather than allocating another.

**Alternative:** the podman shape of the tududi module. Rejected: once the build is owned, the container only adds a runtime layer and a second uid model.

### AUTH-1 — Canonical Authentik client and SSO-only members

`policy/identity.nix` replaces `tududi` with `opentodo`:
- display name `OpenTodo`, group `Capture`, route `opentodo`
- `callbackPath = "/api/v1/auth/oidc/callback"`
- scopes `openid profile email` for both access groups

The client secret source in `modules/identity/_secret-sources.nix` is `secrets/hosts/oci-melb-1/oidc.yaml`, as tududi's was, so Authentik and the application read the same key.

`tests/check-authentik-document.sh` drops `tududi` from its client-id-in-callback set: OpenTodo's callback path is fixed by upstream and carries no slug.

The aspect sets:
- `OIDC_ISSUER` and `OIDC_CLIENT_ID` from `services.identity.oidc.clients.opentodo`
- `OIDC_DISPLAY_NAME` from the provider name
- `OIDC_SSO_ONLY = "true"` as an ordinary setting
- `ALLOW_SIGNUP = "true"`, which under SSO-only lets a provider identity create a member account and nothing else: the register endpoint and invitation links refuse new password accounts while SSO-only holds

The client secret is rendered only into the environment file. Named assertions fail evaluation when the client or the route is missing.

Upstream links identities by issuer and subject. It creates accounts only for verified emails, and Authentik's email claim already emits `email_verified` for confirmed addresses (`modules/identity/authentik/_blueprint/fragments/email-claim.yaml`).

The owner account always keeps its password. It is the break-glass path, reached through `?owner=1` under SSO-only. It is created at first visit with the sops-held `OPENTODO_SETUP_TOKEN`, so an unauthenticated visitor cannot claim the server.

Open sign-up depends on SSO-only: turning SSO-only off also opens password registration, so the break-glass override is temporary. Linking the owner's provider identity is a runbook acceptance step stored in the database.

### FEAT-1 — Connected features on, infrastructure-bound features off

These settings are on:
- **Push and maps:** `OPENTODO_PUSH=on` and `OPENTODO_MAPS=on` lock the setting.
  - The server proxies tiles from OpenFreeMap and search from Photon. Browsers never contact them, and the tile cache is bounded at 200 MB under `cache/maps`.
  - Push sends only encrypted ids through the browsers' push services.
- **Automations:** `OPENTODO_AUTOMATIONS=on` is set explicitly.
- **Presets:** `OPENTODO_CALDAV`, `OPENTODO_CALENDAR_FEEDS`, `OPENTODO_MCP` and `OPENTODO_MCP_WRITES` are `true`.
  - These seed the setting on the first start only; after that the owner's Settings panel decides, and the database keeps the choice.
  - MCP writes stay gated upstream by a per-account opt-in and an `agent`-scoped token.
- **CalDAV push:** `OPENTODO_CALDAV_PUSH` is enabled only if its documentation shows it needs no external service.
- **Outgoing mail:** `OPENTODO_SMTP_HOST=smtp.resend.com:587`, `OPENTODO_SMTP_SECURITY=starttls`, `OPENTODO_SMTP_FROM="OpenTodo <todo@${domain}>"`, with the credentials from sops. This follows `docs/mail.md`: a service sends through the fleet relay from its own local part.

These stay unset, with the reason recorded in `docs/opentodo.md`:
- email-to-task: needs a dedicated mailbox
- speech-to-text: needs a service
- Google/Microsoft calendar sync: needs third-party OAuth clients
- `WEBHOOKS_ALLOW_PRIVATE`: server-side request forgery into the tailnet
- `BACKUP_*`: DATA-1 owns recovery

### SEC-1 — Two secret sources, one rendered environment

| Source | Keys |
| --- | --- |
| `secrets/services/opentodo.yaml` (default of `secretFiles.host`; `.sops.yaml` rule: owner and `oci-melb-1`) | `opentodo/setup_token` (generated by the template), `opentodo/smtp_username`, `opentodo/smtp_password` (operator-supplied relay credentials) |
| `secrets/hosts/oci-melb-1/oidc.yaml` (bound by the host as `secretFiles.oidc`) | `opentodo/client_secret` |

`sops.templates."opentodo.environment"` (root-owned, `0400`) renders:
- `OPENTODO_SETUP_TOKEN`
- `OPENTODO_OIDC_CLIENT_SECRET`
- `OPENTODO_SMTP_USER`
- `OPENTODO_SMTP_PASSWORD`

The unit reads it through `EnvironmentFile`, and the template restarts the unit when it changes.

Upstream offers `_FILE` variants only for the SMTP password, so one environment file keeps a single delivery path. Nothing reads a secret file for feature detection.

The tududi template, rule, service file and `tududi/client_secret` key retire with the tududi aspect. Removing the encrypted values is an operator step.

### DATA-1 — Export the database, capture the rest raw

`services.state-backups.services.opentodo` uses `mode = "export"`:
- `prepareCommands` runs `sqlite3 -readonly /srv/data/opentodo/opentodo.db ".backup <staging>/opentodo.db"`. This is the tududi pattern; the read-only flag stops a missing database from being created empty.
- `paths` captures `attachments/` and, when upstream creates it, `secrets/`. That directory is where upstream keeps panel-entered credentials and, if it stores them there, its push keys.
- `exclude` drops the live `opentodo.db*`, `tmp/`, `cache/`, `backups/` and the lock files.

The paths are fixed after a first start with push and SMTP enabled shows what the data directory actually holds, so neither a path nor an exclusion names something that never appears.

Upstream's scheduled backups stay off. Its migration-time pre-upgrade copy lands in `backups/` and is excluded as regenerable.

Restore follows the state-restore runbook: stop the unit, restore the exported database to `opentodo.db` and the raw paths beside it, then start. Upstream's `opentodo restore` is not used, because the capture is not its archive format.

### RM-1 — Remove tududi in the same change

Delete:
- `modules/apps/tududi.nix` and its host selection and binding
- its image pin, route, identity client, asset entry and secret source
- its template, `.sops.yaml` rule and service secret file reference
- its contract assertions in `tests/check-user-app-placements.sh`

Regenerate `generated/policy/web-services.json` through `scripts/export-web-services-policy.sh`.

In `openspec/changes/add-actual-memos-tududi`, remove `specs/tududi-service` and tududi's tasks and proposal entries, so the unarchived change describes only Actual and Memos. Its historical research brief stays as a dated record.

D-091 is not rewritten. A new decision entry records this replacement and the packaging choice, and states that it supersedes D-091 for tududi only.

### VER-1 — Behavioural coverage

`tests/check-user-app-placements.sh` covers OpenTodo in place of tududi, checking things this repository owns:
- the selected host runs the `opentodo` unit with the repository package
- the listener equals the route port and is loopback-only
- `BASE_URL` equals the route's public URL
- no secret value appears in the unit environment, and the environment file is bound
- the unit requires the `/srv/data` mount
- the backup registration exports the database read-only
- no host or exported policy carries a tududi route, client, image or aspect

The test must fail when any of these is broken. It must not assert option literals, feature flag strings or upstream defaults.

The package carries its own gate (PKG-2). A package check builds the server, starts it on a scratch data directory and runs `websign verify -require-signed` against it, with `websign` built from the same source. This is what proves the shipped artifact is officially signed.

## Risks / Trade-offs

- **RISK-1 [aarch64 or a toolchain bump breaks byte-equality]**
  - **Mitigation:** the build fails rather than shipping. The first aarch64 build of `host-oci-melb-1` is an acceptance gate before any deploy.
  - **If equality fails on aarch64, or fails on two consecutive bumps:** switch the aspect to the digest-pinned official image (the GeoPulse precedent) and record it.
- **RISK-2 [release cadence]:** 40 releases between 2026-10-18 and 2026-12-02.
  - **Mitigation:** the batch proposes bumps, and none is required. Stability across 1.x is upstream policy, and migrations run forward-only with a pre-migration backup.
- **RISK-3 [rebuild cost]:** about 10–15 minutes of aarch64 CI per OpenTodo or Node/Go-moving nixpkgs bump.
  - **Mitigation:** built once by CI and served from niks3; hosts never build it.
- **RISK-4 [Go minimum ahead of nixpkgs]:** upstream raising go.mod's `go` line past nixpkgs' Go blocks a bump.
  - **Mitigation:** the candidate fails and the running pin stays.
- **RISK-5 [settings preset only on first start]:** CalDAV, feeds and MCP presets do not reassert after the owner changes them, so the declared configuration is not authoritative for them.
  - **Mitigation:** documented in `docs/opentodo.md` as database-owned after first start; the runbook acceptance checks their state.
- **RISK-6 [edge rewriting HTML or JS]:** Caddy does not rewrite. Cloudflare's Rocket Loader, Auto Minify and email obfuscation are not managed in `opentofu/`.
  - **Mitigation:** acceptance runs `websign verify -require-signed https://todo.shrublab.xyz/`. A failure is fixed in the Cloudflare zone, not by weakening the check.
- **RISK-7 [public owner claim]:** without the setup token, the first visitor becomes owner.
  - **Mitigation:** the token is in the rendered environment before the first start, and the operator creates the owner before enabling SSO account creation.

## Migration Plan

1. The operator prepares secrets:
   - bootstrap `secrets/services/opentodo.yaml`, then add the relay credentials
   - add `opentodo/client_secret` to `secrets/hosts/oci-melb-1/oidc.yaml`
2. Build `host-oci-melb-1` on aarch64 (gate RISK-1), then deploy `oci-melb-1`. Authentik provisions the client from the same deploy.
3. The operator applies the OpenTofu DNS change (`todo` created, `tududi` removed) after approval.
4. Acceptance (runbook):
   - create the owner with the setup token
   - link the owner's Authentik identity
   - enable new accounts via SSO
   - check a member SSO sign-in, a CalDAV app password, push, mail, MCP with a read token, and `websign verify -require-signed` on the public URL
   - run a backup capture and inspect it
5. The operator removes `/srv/data/tududi`, the tududi secret keys and the retired service secret file.

**Rollback:** revert the change and redeploy. tududi's state directory is still present until step 5.

## Resolved Questions

- `doCheck` stays on. `buildGoModule` runs the tests of the built subpackage (`cmd/opentodo`), which pass in the sandbox; no test is skipped.
- `OPENTODO_CALDAV_PUSH` needs no service of ours: the calendar app chooses the push service, and the server signs with the web-push key it already holds. It is enabled.
- The first start with every feature on creates `opentodo.db` with its WAL files, `attachments/`, `tmp/` and the two lock files; the push key pair `push_vapid.pem` appears on first use, beside the database rather than under `secrets/`. DATA-1's exclusions name exactly the recreated paths and upstream's own `backups/` and `cache/`.
