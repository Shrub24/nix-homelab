# Tasks

Implementation follows `design.md` PKG-1–3, SVC-1, AUTH-1, FEAT-1, SEC-1, DATA-1, RM-1 and VER-1. The parent session owns the integration gates (`just checks all`, `nix flake check`, the scaffold contract) and the operator handoff. Run `git add -A` after editing tracked files before anything that resolves `.#`.

## 1. Package

- [x] 1.1 Add `pkgs/opentodo/default.nix` per PKG-1. It must have no repository imports: `fetchFromGitHub` at `v1.13.3`, a `buildNpmPackage` web derivation exposed as `passthru.web`, a `buildGoModule` server (`CGO_ENABLED=0`, `subPackages = [ "cmd/opentodo" ]`, version ldflag, `overrideModAttrs` clearing the web copy) and `meta` (AGPL-3.0-only, `mainProgram`, linux). Take the source, npm and vendor hashes from the build rather than the prototype. Verify with `nix build .#opentodo` and `result/bin/opentodo --help` (or a `/healthz` probe on a scratch data dir).
- [x] 1.2 Add the byte-equality gate per PKG-2: `fetchurl` of `opentodo-web-manifest-v${version}.json`, a `jq -e` comparison of `format` and `payload` with the generated `app-manifest.json`, then install the release manifest. Verify it is not vacuous: building with a deliberately different manifest (for example the `v1.11.0` one) fails with the mismatch message, and the real build succeeds.
- [x] 1.3 Decide `doCheck`: run upstream's Go tests in the sandbox with `internal/web/dist` populated. Keep checks on, and add a named `checkFlags` skip only for a test that needs the network. Verify the build passes with the chosen setting and record any skip's reason in a one-line comment.
- [x] 1.4 Add `passthru.tests.signed`: build `cmd/websign` from the same source, start the server on a scratch data directory on loopback, and run `websign verify -require-signed`. Expose it as a flake check. Verify it passes, and that it fails against the server built without the release manifest (the prototype's `self-built` result).
- [x] 1.5 Add `passthru.updateScript` per PKG-3 (nix-update with `--subpackage web`, then refresh the manifest hash for the new tag). Publish the package from `modules/flake/packages.nix` and `modules/flake/fleet-packages.nix` (`repo.packages.opentodo`), and register `ci.updates.packages.opentodo = { }` in the owning module. Verify `nix eval .#packages.x86_64-linux.opentodo.version` and that a dry run of the update script against the current tag leaves the expression unchanged.
- [ ] 1.6 Build `.#packages.aarch64-linux.opentodo` on an aarch64 builder (a CI build of the package or of `host-oci-melb-1`). Verify the PKG-2 gate passes on aarch64. If it fails, stop and report RISK-1 before continuing.

## 2. Policy, identity and secrets

- [x] 2.1 Replace the `tududi` route in `policy/web-services.nix` with `opentodo`: subdomain `todo`, provider `oci-melb-1`, port 3002, `direct`, `category = "app"`, `access.oidc.enabled = true`, `access.requireCloudflareAccess = false`. Regenerate `generated/policy/web-services.json` with `scripts/export-web-services-policy.sh`. Verify `tests/check-web-services-policy.sh` and `tests/check-web-service-catalog.sh` pass, and that the export has `todo` and no `tududi`.
- [x] 2.2 Replace the `tududi` client in `policy/identity.nix` with `opentodo` (display name `OpenTodo`, group `Capture`, route `opentodo`, `callbackPath = "/api/v1/auth/oidc/callback"`, `openid profile email` for both access groups). Point `modules/identity/_secret-sources.nix` at `secrets/hosts/oci-melb-1/oidc.yaml` for `opentodo`. Drop `tududi` from the client-id-in-callback set in `tests/check-authentik-document.sh`. Verify that test passes and that the generated blueprint registers `https://todo.shrublab.xyz/api/v1/auth/oidc/callback`.
- [x] 2.3 Replace the tududi icon in `policy/assets.nix` with a path OpenTodo itself serves (check `favicon.svg` in the built web app). Verify the assets check passes.
- [x] 2.4 Add `secrets/.templates/services/opentodo.yaml.j2` (generated `setup_token`; `smtp_username` and `smtp_password` from operator environment variables, documented in its header) and a `.sops.yaml` rule for `secrets/services/opentodo.yaml` granting the owner and `oci-melb-1` only. Remove the tududi template and rule. Verify `check-secret-scope` passes and no other host gains readership.

## 3. Aspect

- [x] 3.1 Add `modules/apps/opentodo.nix` per SVC-1, AUTH-1, FEAT-1 and SEC-1:
  - the static account, tmpfiles, hardened unit, `services.opentodo.settings` with `mkDefault` fleet defaults, and `secretFiles.{host,oidc}`
  - the rendered environment file with its restart trigger
  - the named route and client assertions
  - the failure registration

  Verify `nix eval .#nixosConfigurations.oci-melb-1.config.systemd.services.opentodo` shows the expected `Environment`, `EnvironmentFile`, `RequiresMountsFor` and `Restart`. Verify `systemd-analyze security` on the built unit reports no regression against Memos' unit.
- [x] 3.2 Resolve the CalDAV push question (`docs/caldav.md#push-to-calendar-apps`) and set `OPENTODO_CALDAV_PUSH` only if it needs no external service. Verify the decision is written in `docs/opentodo.md`.
- [x] 3.3 Start the built server on a scratch data directory with push, SMTP (a dummy relay) and OIDC settings, and list the files it creates. Then add the DATA-1 state-backup registration with exactly those paths and exclusions. Verify the evaluated registration renders, and that the export command fails against a missing database rather than creating it.
- [x] 3.4 Select `aspects.opentodo` in `modules/hosts/oci-melb-1/default.nix` and bind `opentodo.secretFiles.oidc` in `_nixos.nix`, replacing tududi's selection and binding. Verify `nix build .#host-oci-melb-1 --dry-run` evaluates once the operator's encrypted files exist. Until then, verify evaluation reaches only the named missing-secret error.

## 4. Remove tududi

- [x] 4.1 Delete `modules/apps/tududi.nix`, the `tududi` entry in `policy/oci-images.nix`, and every remaining reference outside historical records (`rg -i tududi` minus `docs/research/`, `docs/decisions.md` history and archived changes). Verify the search returns only those records.
- [x] 4.2 Remove `specs/tududi-service` and tududi's proposal and task entries from `openspec/changes/add-actual-memos-tududi`, and rename its runbook to cover Actual and Memos only. Verify `openspec validate add-actual-memos-tududi --strict` passes.

## 5. Contracts and documentation

- [x] 5.1 Rewrite tududi's coverage in `tests/check-user-app-placements.sh` for OpenTodo per VER-1. Verify it passes. Then verify it fails for each of: a non-loopback listener, a mismatched route port, a secret in `Environment`, a missing mount requirement, a non-export backup registration, and a reintroduced tududi route. Revert each mutation afterwards.
- [x] 5.2 Write `docs/opentodo.md` (packaging and signature gate, enabled and disabled features with reasons, database-owned settings, data layout) and `docs/runbooks/opentodo.md` (secret preparation, deploy, the DNS step, acceptance from the design's migration plan, restore, tududi cleanup commands). Add the `todo@` sender to `docs/mail.md`. Verify every command in the runbook names a real path or unit from the evaluated configuration.
- [x] 5.3 Record the decision in `docs/decisions.md` (next free D-number, after D-138): OpenTodo replaces tududi; it is built from source with the release signature gated on byte-equality; the fallback and its trigger; it supersedes D-091 for tududi only. Update `ARCHITECTURE.md`, `STRUCTURE.md`, `docs/architecture.md`, `docs/identity.md`, `docs/assets.md` and `docs/runbooks/identity-migration.md`. Verify `rg -i tududi` in those files returns nothing outside the decision history.

## 6. Integration

- [ ] 6.1 Run `treefmt --fail-on-change`, `just checks all`, `nix flake check` and `openspec validate replace-tududi-with-opentodo --strict`. Confirm `la-admin-1` and `home-forge` evaluate unchanged apart from the policy export. Report the operator handoff: the two secret edits, the aarch64 build gate, the deploy, the DNS apply and the runbook acceptance.
- [x] 6.2 Once the owner's provider identity is linked, restore SSO-only and admit new members through the provider: `OPENTODO_OIDC_SSO_ONLY = "true"` with `OPENTODO_ALLOW_SIGNUP = "true"`.

## Workflow follow-up

- Archive `add-actual-memos-tududi` and this change after live acceptance.
- Propose the package to nixpkgs once upstream's release cadence settles (`pkgs/opentodo/default.nix` → `pkgs/by-name/op/opentodo/package.nix`).
