# OpenTodo runbook

Deployment and recovery of OpenTodo on `oci-melb-1`, and removal of the tududi instance it
replaces. What it is and how it is wired: `docs/opentodo.md`.

## 1. Preflight

- `policy/web-services.nix` declares the `opentodo` route (`todo` subdomain, `direct`, port 3002)
  and `policy/identity.nix` declares the `opentodo` client with callback
  `/api/v1/auth/oidc/callback`.
- The package must build for `aarch64-linux` before it deploys: its web build fails unless it
  reproduces the release's signed files byte for byte. Build it first:

  ```sh
  nix build .#packages.aarch64-linux.opentodo .#checks.aarch64-linux.opentodo-signed
  ```

  A failure naming `differs from the files the v<version> release signs` stops the rollout; it
  is the condition D-139 sets for moving to the official image.
- Without `secrets/services/opentodo.yaml` the host does not evaluate: the failure names that
  path. Create it in the next step.

## 2. Create the secrets

Export the relay password (the Resend API key Vaultwarden and Latitude also send with), then
bootstrap the service file:

```sh
export BOOTSTRAP_SMTP_PASSWORD=<Resend API key>
just secrets bootstrap secrets/services/opentodo.yaml
just secrets updatekeys secrets/services/opentodo.yaml
```

The template generates `opentodo/setup_token`. Read it once for the owner sign-up in step 4:

```sh
sops decrypt --extract '["opentodo"]["setup_token"]' secrets/services/opentodo.yaml
```

The OIDC client secret belongs with the host's other client secrets in
`secrets/hosts/oci-melb-1/oidc.yaml`, which the identity provider also reads. That file exists,
so edit it rather than re-bootstrapping it: a re-bootstrap rotates every client secret on the
host. Add the `opentodo` block and delete the `tududi` block in the same edit:

```sh
sops edit secrets/hosts/oci-melb-1/oidc.yaml
# opentodo:\n#   client_secret: <48 hex characters>
```

## 3. Deploy

```sh
git add -A                    # `.#` reads the Git index
just deploy oci-melb-1
```

The same deploy provisions the Authentik client and stops tududi. Then publish DNS, which creates
`todo.shrublab.xyz` and removes `tududi.shrublab.xyz`; review the plan before applying:

```sh
just tofu sync oci-melb-1
just tofu apply
```

## 4. Acceptance

Create the owner first, before anyone else can reach the sign-up form.

| Check | Command or action | Pass |
| --- | --- | --- |
| Unit | `ssh oci-melb-1 'systemctl status opentodo --no-pager; curl -s http://127.0.0.1:3002/healthz'` | active; `ok` |
| Owner | open `https://todo.shrublab.xyz/?owner=1`, sign up with the setup token | owner account created |
| Owner link | Settings → Account → Security → Linked accounts → connect Authentik | Authentik listed |
| Member sign-in | sign in through Authentik as a `Capture` member with a confirmed email | member account created, password form absent |
| Signature | `nix run .#opentodo.websign -- verify -require-signed https://todo.shrublab.xyz/` | `signed by OpenTodo`, every file matches |
| Mail | Settings → Server → Outgoing email → Send test email | received from `todo@shrublab.xyz` |
| Push | allow notifications in the browser, set a reminder a minute ahead | notification arrives |
| CalDAV | create an app password, add the account in DAVx⁵ or Thunderbird | lists appear and sync both ways |
| MCP | create a read token, call the MCP endpoint from a client | tools listed |
| Backup | `just backups run oci-melb-1` then `just backups status oci-melb-1` | snapshot includes the exported `opentodo.db` |

If the signature check fails while the local build passed its own check, something between the
origin and the browser rewrote the app; look at the Cloudflare zone's content optimisations
rather than weakening the check.

Record the acceptance result on the change, not in this file.

## 5. Break-glass

When Authentik is unavailable, the owner signs in with the password at
`https://todo.shrublab.xyz/?owner=1`. If SSO-only mode itself must go, set
`services.opentodo.settings.OPENTODO_OIDC_SSO_ONLY = "false";` and
`services.opentodo.settings.OPENTODO_ALLOW_SIGNUP = "false";` together in
`modules/hosts/oci-melb-1/_nixos.nix`, deploy, and remove both once the provider is back. Without
the second line, anyone could register a password account.

## 6. Restore

Restores follow `docs/runbooks/state-restore.md`, with `opentodo.service` as the writer to stop.
Stage both parts from the same snapshot:

1. The exported database, `srv/data/state-backups/opentodo/opentodo.db`: copy it to
   `/srv/data/opentodo/opentodo.db`, owned `opentodo:opentodo`, mode `0600`, after removing any
   `opentodo.db-wal` and `opentodo.db-shm` beside it.
2. The rest of `srv/data/opentodo`: restore it over the data directory.

Start `opentodo.service` and sign in. The SSO account setting and linked identities return with
the database. Do not use `opentodo restore`: the capture is not its archive format.

## 7. Rollback and tududi removal

`just deploy` rolls back a failed activation automatically. Reverting the change and deploying
restores tududi from its untouched state directory until that directory is deleted.

Once OpenTodo has passed acceptance, remove what tududi left behind:

```sh
ssh oci-melb-1 'sudo rm -rf /srv/data/tududi'
rm secrets/services/tududi.yaml   # in the repository; jj records the deletion
```
