# Spec Delta

## Purpose

Define the repository contract for OpenTodo: a source-built package that serves the officially signed web app, a native service on `oci-melb-1` reached through the edge, Authentik sign-in, and state recoverable from the fleet's backups. Related: `state-backups`, `policy-service-catalog`, `provider-owned-oidc-uris`, `secrets-management`, `edge-proxy-ingress`, `dependency-source-management`.

## ADDED Requirements

### Requirement: The OpenTodo package SHALL serve the official signed web app

The package SHALL build the server and its embedded web app from the pinned upstream release source, and SHALL embed the release's signed web manifest only when the locally built web app is byte-identical to the release it signs. The package SHALL never produce a server that serves a self-built or locally signed web app, and byte-equality SHALL hold on every architecture that places the aspect.

#### Scenario: The local web build matches the release

- **WHEN** the package is built for a release whose web manifest payload equals the locally generated payload byte for byte
- **THEN** the server embeds the release's signed manifest in place of the local one
- **AND** upstream's verifier, run against the started server with an official signature required, reports the release signature and every file matching

#### Scenario: The local web build diverges from the release

- **WHEN** a toolchain, platform or source change makes the locally generated manifest payload differ from the release's
- **THEN** the package build fails with an error naming the mismatch
- **AND** no server derivation that serves the divergent web app is produced

#### Scenario: A release is refreshed

- **WHEN** the package-update batch moves the package to a newer release
- **THEN** the source, dependency hashes and the signed manifest reference move together in one change
- **AND** the refreshed package is accepted only after it builds and the repository checks pass

### Requirement: OpenTodo SHALL run as a native service on oci-melb-1

Selecting the `opentodo` aspect SHALL run the packaged server as a hardened systemd service on the selecting host, listening only on loopback, with all persistent state under `/srv/data/opentodo`.

#### Scenario: The host selects the aspect

- **WHEN** `opentodo` is selected in `oci-melb-1`'s host record
- **THEN** the service runs the repository's `opentodo` package as a dedicated unprivileged account with write access only to its data directory
- **AND** it listens on loopback at the port the canonical route declares
- **AND** it does not start until `/srv/data` is mounted
- **AND** an exit that requests a restart (including the one a web restore uses) is restarted by systemd

#### Scenario: The unit fails permanently

- **WHEN** the service exhausts its automatic restarts
- **THEN** the fleet notification contract reports the failure once

### Requirement: OpenTodo SHALL be published at todo.shrublab.xyz without an Access gate

The route SHALL be public, SHALL not require a Cloudflare Access session, and the application's public base URL SHALL be the route's public URL.

#### Scenario: The route is evaluated

- **WHEN** the `opentodo` route is resolved
- **THEN** it is published at `todo.shrublab.xyz` with `requireCloudflareAccess = false` and application OIDC enabled
- **AND** its provider is `oci-melb-1` with `direct` exposure, and its port equals the service's listener
- **AND** the service's base URL is the route's public URL

#### Scenario: tududi is gone

- **WHEN** any host's configuration or the exported web policy is evaluated
- **THEN** no tududi aspect, container, route, OIDC client, image pin or secret binding exists

### Requirement: OpenTodo SHALL sign people in through the canonical Authentik client

OpenTodo SHALL take its issuer, client id and display name from the identity contract and its client secret from sops. Members SHALL sign in only through single sign-on, while the upstream owner account keeps its own password as the break-glass path. Settings upstream accepts only in its own panel (new accounts via SSO, the owner's linked identity) are database state restored with the database, not module configuration.

#### Scenario: OIDC is configured from the contract

- **WHEN** the `opentodo` OIDC client and route are declared
- **THEN** the service environment carries the issuer and client id derived from the contract, and the registered callback is the route's public URL plus upstream's fixed callback path
- **AND** the client secret reaches the service only through the sops-rendered environment file
- **AND** the identity token carries a verified email claim for people whose address Authentik has confirmed

#### Scenario: Single sign-on is required for members

- **WHEN** the service is evaluated
- **THEN** single sign-on is required for every account except the owner, through an ordinary setting a host can override
- **AND** the first owner account can only be created with a setup token held in sops

#### Scenario: The OIDC client is missing

- **WHEN** the canonical `opentodo` client or route is absent from the evaluated contracts
- **THEN** evaluation fails with a named error rather than rendering an unauthenticated deployment

### Requirement: OpenTodo SHALL enable its connected features and mail

The service SHALL turn on push, maps, automations, CalDAV, calendar feeds and the MCP endpoint with assistant changes, and SHALL send mail through the fleet relay from its own address. Features needing infrastructure the fleet does not run SHALL stay off.

#### Scenario: Feature settings are evaluated

- **WHEN** the service environment is evaluated
- **THEN** push, maps, automations, CalDAV, calendar feeds, MCP and MCP writes are enabled
- **AND** email-to-task, speech-to-text, third-party calendar sync clients, private-network webhook targets and upstream's scheduled backups are not configured

#### Scenario: Outgoing mail is configured

- **WHEN** the service environment is evaluated
- **THEN** mail uses the fleet relay with STARTTLS and the sender `todo@` the fleet's domain
- **AND** the relay credentials come only from sops

### Requirement: OpenTodo state SHALL be covered by the state-backup contract

The service's database, attachments and application secrets SHALL be part of the host's state capture, with the database captured coherently and regenerable data left out.

#### Scenario: The capture job is rendered

- **WHEN** the host's state-backup job is evaluated
- **THEN** the SQLite database is exported read-only through SQLite's backup API before capture, and a missing database fails the capture rather than creating an empty one
- **AND** attachments and the application's secrets directory are captured
- **AND** the live database files, the map tile cache, temporary files, lock files and upstream's own backup directory are not captured
