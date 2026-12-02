# Proposal

## Why

Replace tududi with OpenTodo as the fleet's task manager. tududi was deployed but used once, so it holds no data worth migrating. OpenTodo adds offline-first PWA and native mobile clients, CalDAV, calendar feeds, an MCP endpoint and a single static Go binary with one SQLite database.

**Core Value:** OpenTodo runs on `oci-melb-1` as an ordinary fleet application: built from source in Nix while still serving the officially signed web app, signed in through Authentik, and recoverable from the state backup.

## What Changes

- **BREAKING:** Remove tududi entirely: its aspect, image pin, route, OIDC client, secret files and rule, host selection, contract coverage and documentation. Its data on `oci-melb-1` is not migrated. The operator removes `/srv/data/tududi` and its secrets after cutover.
- Add a local `opentodo` package: the web app built with `buildNpmPackage` and embedded in a `buildGoModule` server. The official release's signed web manifest replaces the locally generated one only after the build proves the two payloads are byte-identical; otherwise the build fails. The package is written to be upstreamable to nixpkgs and registered with the fleet's package-update batch.
- Add a host-selected `opentodo` aspect on `oci-melb-1`: a native hardened systemd service, state under `/srv/data/opentodo`, configuration through upstream's `OPENTODO_*` environment, and secrets through a sops-rendered environment file.
- Publish `todo.shrublab.xyz` as a loopback `direct` route with Cloudflare Access off and application OIDC on. Register a canonical `opentodo` Authentik client. Require single sign-on for members, and keep the upstream owner account as the local break-glass path.
- Turn on push, maps, automations, CalDAV, calendar feeds, the MCP endpoint (including assistant changes, which upstream still gates per account and per token) and outgoing mail through the fleet relay as `todo@shrublab.xyz`.
- Register the database, attachments and application secrets with state-backups, with the database exported coherently, and register the unit's failure with the notification contract.

### Key constraints

- `oci-melb-1` is `aarch64-linux`. The web build's byte-equality with the release must hold there too, so the first aarch64 build is an acceptance gate. If aarch64 or a later toolchain bump breaks equality, the fallback is the digest-pinned official image, not a self-built app.
- Devices that installed a signed app never accept a self-built one once upstream enables refusal. A self-built web app is therefore never shipped, and no local signing key is introduced.
- Aspect selection is enablement. No lifecycle switches. Settings that upstream only accepts in its own Settings panel (new accounts via SSO) are operator acceptance steps, not module options.
- Service-scoped secrets default in the owning module. Their rule grants only the owner and `oci-melb-1`. The operator creates and edits the encrypted files.
- Off unless needed: email-to-task (needs a dedicated IMAP mailbox), speech-to-text (needs a separate service), Google/Microsoft calendar sync (needs third-party OAuth clients), private-network webhooks (a server-side request forgery surface), and upstream's own scheduled backups (state-backups owns recovery).

## Capabilities

### New Capabilities

- `opentodo-service`: OpenTodo's packaging contract, placement, exposure, sign-in, enabled features, persistence and recovery on the fleet.

### Modified Capabilities

None. tududi's requirements live only in the unarchived `add-actual-memos-tududi` change (`specs/tududi-service`), never in `openspec/specs/`. This change removes that delta from the earlier change so archiving it can never land tududi.

## Impact

- Add `pkgs/opentodo/`, publish it from `modules/flake/packages.nix` and `modules/flake/fleet-packages.nix`, and register it under `ci.updates.packages`.
- Replace `modules/apps/tududi.nix` with `modules/apps/opentodo.nix`, and update the selection and secret binding in `modules/hosts/oci-melb-1/{default,_nixos}.nix`.
- Update `policy/{oci-images,web-services,identity,assets}.nix`, `modules/identity/_secret-sources.nix`, `.sops.yaml`, `secrets/.templates/services/`, and the generated `generated/policy/web-services.json`.
- Update `tests/check-user-app-placements.sh` and `tests/check-authentik-document.sh`.
- Docs: add `docs/opentodo.md` and `docs/runbooks/opentodo.md`; narrow the Actual/Memos/tududi runbook to Actual and Memos; record the packaging decision in `docs/decisions.md`; update `ARCHITECTURE.md`, `STRUCTURE.md`, `docs/{architecture,identity,assets,mail}.md` and `docs/runbooks/identity-migration.md`.
- DNS: OpenTofu creates `todo` and removes `tududi`. Applying it is an operator step after approval.
- Related specs: `openspec/specs/state-backups`, `policy-service-catalog`, `provider-owned-oidc-uris`, `secrets-management`, `edge-proxy-ingress`, `dependency-source-management`.
