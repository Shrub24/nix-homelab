#!/usr/bin/env bash
set -euo pipefail

# Bifrost gateway contract (openspec change voyage-embedding-compatibility,
# tasks 2.2/3.3; design VE-1..VE-4).
#
# The gateway runs natively from nix-fleet's dynamically linked build, because
# request filters load as native Go plugins and Go's plugin loader needs the
# binary's package hashes to match the plugin's — the upstream image is static
# and no published variant is dynamic (maximhq/bifrost#2586). NixOS owns the
# native service; Homelab binds its existing state, account and gateway policy.
#
# This check is evaluation-only on purpose: it pins the interface this
# repository owns (which binary the unit runs, what the rendered configuration
# contains, what recreates the process, and how it is reached) plus the fleet
# assumptions we now depend on. The artifact itself is proven where it is built,
# on the architecture that runs it.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fail() {
  echo "check-bifrost-gateway-contract: $*" >&2
  exit 1
}

HOST="${1:-oci-melb-1}"

json="$(
  nix eval --json --no-write-lock-file --apply 'c: let
  in {
    settings = c.services.bifrost.settings;
    stateDir = toString c.services.bifrost.stateDir;
    backupPaths = c.services.state-backups.services.bifrost.paths;
    unitState = let u = c.systemd.services.bifrost; in {
      inherit (u.serviceConfig) User DynamicUser BindPaths;
      inherit (u.unitConfig) RequiresMountsFor;
    };
    runtimePackage = toString c.services.bifrost.package;
    execStart = c.systemd.services.bifrost.serviceConfig.ExecStart;
    restartTriggers = c.systemd.services.bifrost.restartTriggers or [ ];
    secretsFile = toString c.services.bifrost.secretFiles.host;
    pluginPackage = c.repo.packages.bifrost-voyage-plugin;
    containerAbsent = !(c.virtualisation.oci-containers.containers ? bifrost);
    containerBaseUrl = c.services.bifrost.endpoint.containerBaseUrl;
    gatewayPort = c.services.bifrost.port;
    localEndpoint = c.services.bifrost.localEndpoint;
    # The co-located AI consumers, read as they are wired: Latitude renders its
    # gateway dial into its environment file, Hindsight passes the value in the
    # container environment itself.
    latitudeEnv = c.sops.templates."latitude.environment".content or "";
    hindsightLlmBaseUrl = ((c.virtualisation.oci-containers.containers or { }).hindsight or { }).environment.HINDSIGHT_API_LLM_BASE_URL or "";
    docsMcpOpenAiBase = ((c.virtualisation.oci-containers.containers or { }).docs-mcp or { }).environment.OPENAI_API_BASE or "";
    firewallExtra = c.networking.firewall.extraCommands;
    notifyRegistered = (c.services.notify.events.bifrost.failure or null) != null;
  }' "path:.#nixosConfigurations.${HOST}.config"
)" || fail "${HOST}: bifrost probe does not evaluate"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
printf '%s' "$json" >"$tmp"

python3 - "$HOST" "$tmp" <<'PYEOF' || fail "${HOST}: observable gateway contract violated"
import json, os, re, sys

host, path = sys.argv[1], sys.argv[2]
got = json.load(open(path))
errs = []

rendered = got["settings"]
# Governance routing and dashboard authentication require a persistent store;
# config.json remains the startup authority even when that store is enabled.
store = rendered.get("config_store", {})
if store.get("enabled") is not True:
    errs.append("config_store must be enabled for governance and dashboard authentication")
if store.get("type") != "sqlite" or store.get("config", {}).get("path") != f"{got['stateDir']}/config.db":
    errs.append(f"config_store must use the application directory's SQLite database: {store!r}")
if rendered.get("source_of_truth") != "config.json":
    errs.append("source_of_truth must remain config.json")

# VE-1: the normalizer is registered exactly once, as a native plugin.
plugins = [p for p in rendered.get("plugins", []) if p.get("name") == "voyage-normalizer"]
if len(plugins) != 1:
    errs.append(f"voyage-normalizer must appear exactly once in the rendered config, found {len(plugins)}")
else:
    entry = plugins[0]
    want_suffix = got["pluginPackage"].rstrip("/") + "/lib/bifrost/voyage.so"
    if entry.get("path") != want_suffix:
        errs.append(f"plugin path {entry.get('path')!r}, want {want_suffix!r}")
    if entry.get("placement") != "post_builtin":
        errs.append(f"plugin placement {entry.get('placement')!r}, want 'post_builtin'")
    if entry.get("enabled") is not True:
        errs.append(f"plugin entry must be enabled, got {entry.get('enabled')!r}")

# The plugins member has exactly one owner, and the rendered list is what the
# runtime loads in order: the built-in exporter first, then the normalizer.
plugin_names = [p.get("name") for p in rendered.get("plugins", [])]
if plugin_names != ["otel", "voyage-normalizer"]:
    errs.append(f"registered plugins are {plugin_names!r}, want ['otel', 'voyage-normalizer']")

otel = [p for p in rendered.get("plugins", []) if p.get("name") == "otel"]
if not otel:
    errs.append("the otel plugin registration must survive the composition")
elif not otel[0].get("config", {}).get("disable_content_logging"):
    errs.append("the otel plugin must keep content logging disabled")

rules = {r.get("id"): r for r in rendered.get("governance", {}).get("routing_rules", [])}

# VE-4: a same-provider fallback cannot survive an account-level failure. The
# gateway hands every error class to the chain — including opencode's quota
# refusal, which arrives as a 400 rather than a 429 — so a chain that never
# leaves the provider that failed just re-fails and surfaces the error. The
# embedding rule is exempt: only Voyage serves it, and a different embedding
# provider would silently change the vector space of an existing index. A route
# with no fallback deliberately fails closed (for example, to retain a provider
# privacy boundary); check diversity only when a fallback chain is configured.
for rid, rule in rules.items():
    if rid == "embedding" or not rule.get("fallbacks"):
        continue
    target_providers = {t.get("provider") for t in rule.get("targets", [])}
    fallback_providers = set()
    for fallback in rule.get("fallbacks") or []:
        if isinstance(fallback, str):
            fallback_providers.add(fallback.split("/", 1)[0])
        elif isinstance(fallback, dict):
            fallback_providers.add(fallback.get("provider"))
    if not fallback_providers - target_providers:
        errs.append(
            f"rule {rid!r} falls back only within {sorted(target_providers)} "
            f"(chain {sorted(fallback_providers)}): a provider-wide failure would not be recovered"
        )

exec_start = got["execStart"]
if not exec_start.startswith(got["runtimePackage"] + "/bin/bifrost-http ") or not got["containerAbsent"]:
    errs.append("the native unit must be the only gateway and run the selected package")

# Keep the existing state, backup source and filesystem identity across migration.
app_dir = "/srv/data/bifrost/app"
unit = got["unitState"]
if unit["DynamicUser"] or unit["User"] != "bifrost":
    errs.append(f"state must stay owned by the fixed bifrost account: {unit!r}")
if (
    f"{app_dir}:{got['stateDir']}" not in unit["BindPaths"]
    or app_dir not in unit["RequiresMountsFor"]
    or got["backupPaths"] != [app_dir]
):
    errs.append("Bifrost and its backup must use the same existing state directory")

# The rendered credential file keeps the same runtime path on rotation.
if got["secretsFile"] not in got["restartTriggers"]:
    errs.append(
        f"the secret file {got['secretsFile']!r} is not a restart trigger, so a credential "
        f"rotation would not reach the process: {got['restartTriggers']!r}"
    )

# The gateway is a native service, so a container reaches it through the host's
# service address — `host.containers.internal` names a bridge gateway the
# container may not share, and traffic on that path arrives on the host input
# chain where nothing admits it. The service address has to be admitted by the
# service itself, for podman's bridge supernet only.
gateway_port = re.search(r"-port (\d+)", exec_start).group(1)
container_url = got["containerBaseUrl"]
match = re.match(r"http://([^:/]+):(\d+)/v1$", container_url)
if "host.containers.internal" in container_url:
    errs.append(f"containerBaseUrl {container_url!r} uses a bridge gateway instead of the service address")
if not match:
    errs.append(f"containerBaseUrl {container_url!r} is not a service-address URL")
elif match.group(2) != gateway_port:
    errs.append(f"containerBaseUrl port {match.group(2)!r} is not the gateway port {gateway_port}")
firewall = got["firewallExtra"]
port_pattern = re.compile(r"--dports\s+(?:\d+,)*" + gateway_port + r"(?:,|\s|$)")
rule_line = next((l for l in firewall.splitlines() if port_pattern.search(l)), None)
if rule_line is None:
    errs.append(f"nothing admits a container to the gateway port {gateway_port}")
elif "-s " not in rule_line or "-d " not in rule_line:
    errs.append(f"the gateway ingress rule is not source- and destination-scoped: {rule_line!r}")

# Host-local consumption (nix-fleet's `localEndpoint` contract): the aspect
# publishes the listener as a loopback endpoint, and a consumer running on the
# same host must dial that rather than the canonical cross-fleet route, which
# names the provider host — the catalog alone would send a co-located consumer
# across the tailnet for a socket on this machine. Latitude's containers share
# the host network namespace and Hindsight's container is host-networked, so
# loopback is reachable from both. The port is the canonical one the listener
# binds, so a placement change cannot silently move one side only.
local = got["localEndpoint"]
want_local = f"http://127.0.0.1:{gateway_port}"
if local.get("host") != "127.0.0.1" or str(local.get("port")) != gateway_port or local.get("url") != want_local:
    errs.append(
        f"localEndpoint {local!r} must be this host's loopback listener on the canonical port {gateway_port}"
    )
want_local_v1 = f"{want_local}/v1"
latitude_env = got["latitudeEnv"]
if latitude_env and f"LAT_CUSTOM_AI_BASE_URL={want_local_v1}" not in latitude_env:
    errs.append(
        f"Latitude does not dial the co-located gateway: its environment file has no "
        f"LAT_CUSTOM_AI_BASE_URL={want_local_v1}"
    )
hindsight_url = got["hindsightLlmBaseUrl"]
if hindsight_url and hindsight_url != want_local_v1:
    errs.append(
        f"Hindsight LLM base URL {hindsight_url!r} is not the co-located gateway {want_local_v1!r}"
    )
docs_mcp_base = got["docsMcpOpenAiBase"]
if docs_mcp_base and docs_mcp_base != want_local_v1:
    errs.append(
        f"the docs-mcp embeddings endpoint {docs_mcp_base!r} is not the co-located gateway {want_local_v1!r}"
    )

if not got["notifyRegistered"]:
    errs.append("the gateway must register a failure notification")

if errs:
    print("\n".join(f"  {e}" for e in errs), file=sys.stderr)
    sys.exit(1)
PYEOF

echo "check-bifrost-gateway-contract: PASS (${HOST})"
