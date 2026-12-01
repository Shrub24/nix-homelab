# Bifrost: the fleet's OpenAI-compatible gateway. Selection is deployment (no
# enable flag); nix-fleet provides the mechanism, this file the repository policy.
{
  config,
  inputs,
  ...
}:
let
  # The listen port and AI-lane collector are canonical records: a move is an
  # upstream edit plus a relock, not a local change.
  canonicalPort =
    (inputs.nix-fleet.lib.serviceEndpoints.resolveEndpoint config.fleet {
      service = "bifrost";
      endpoint = "embeddings";
      via = "tailnet";
    }).port;

  otlpGateway =
    (inputs.nix-fleet.lib.serviceEndpoints.resolveEndpoint config.fleet {
      service = "otel-collector";
      endpoint = "ai-otlp";
      via = "tailnet";
    }).url;
in
{
  flake.modules.nixos.bifrost =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.services.bifrost;
      secretHelpers = import ../../lib/secrets.nix { inherit lib; };
      netHelpers = import ../../lib/networking.nix { inherit lib; };

      # Containers dial the service address, not host.containers.internal: that
      # name resolves to a bridge gateway the input chain does not admit.
      serviceNetwork = (import ../../policy/globals.nix).serviceNetwork;

      gatewaySettings = builtins.fromJSON (builtins.readFile ../../policy/bifrost-config.json);

      appDir = "/srv/data/bifrost/app";
      logsDir = "${appDir}/logs";
      logsDbPath = "${appDir}/logs.db";
      cacheDir = "${appDir}/cache";
      vectorDir = "${appDir}/vector";

      hostBase = "http://127.0.0.1:${toString cfg.port}";
      containerBase = "http://${serviceNetwork.hostName}:${toString cfg.port}";
    in
    {
      imports = [
        inputs.nix-fleet.modules.nixos.bifrost
        ../backups/state-backups/_consumer.nix
      ];

      options.services.bifrost = {
        secretFiles.host = secretHelpers.mkSecretFileOptionWithDefault "bifrost-host-secrets" ../../secrets/services/bifrost.yaml;

        endpoint.hostBaseUrl = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "${hostBase}/v1";
        };

        endpoint.containerBaseUrl = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "${containerBase}/v1";
        };
      };

      config = {
        services.bifrost = {
          port = lib.mkDefault canonicalPort;

          # Tailnet peers and the service address both reach this listener; the firewall picks which are admitted.
          host = "0.0.0.0";
          environmentFile = config.sops.templates."bifrost.environment".path;

          settings = gatewaySettings // {
            config_store = {
              enabled = true;
              type = "sqlite";
              config.path = "${cfg.stateDir}/config.db";
            };
            plugins = [
              {
                name = "otel";
                enabled = true;
                placement = "post_builtin";
                order = 0;
                config = {
                  enabled = true;
                  traces_enabled = true;
                  protocol = "http";
                  trace_type = "genai_extension";
                  service_name = "bifrost";
                  export_timeout = 5;
                  disable_content_logging = true;
                  collector_url = "${otlpGateway}/v1/traces";
                };
              }
              {
                name = "voyage-normalizer";
                enabled = true;
                placement = "post_builtin";
                order = 0;
                config = { };
                path = "${config.repo.packages.bifrost-voyage-plugin}/lib/bifrost/voyage.so";
              }
            ];
          };
        };

        users.groups.bifrost = { };
        users.users.bifrost = {
          isSystemUser = true;
          group = "bifrost";
        };

        sops.templates."bifrost.environment" = {
          owner = "root";
          group = "root";
          mode = "0400";
          content = ''
            BIFROST_ENCRYPTION_KEY=${config.sops.placeholder.bifrost_encryption_key}
            BIFROST_ADMIN_USERNAME=${config.sops.placeholder.bifrost_admin_username}
            BIFROST_ADMIN_PASSWORD=${config.sops.placeholder.bifrost_admin_password}
            GEMINI_API_KEY=${config.sops.placeholder.bifrost_gemini_api_key}
            DEEPSEEK_API_KEY=${config.sops.placeholder.bifrost_deepseek_api_key}
            OPENCODE_API_KEY=${config.sops.placeholder.bifrost_opencode_api_key}
            OPENROUTER_API_KEY=${config.sops.placeholder.bifrost_openrouter_api_key}
            VOYAGE_API_KEY=${config.sops.placeholder.bifrost_voyage_api_key}
            MERGE_GATEWAY_API_KEY=${config.sops.placeholder.bifrost_merge_gateway_api_key}
            NEURALWATT_API_KEY=${config.sops.placeholder.bifrost_neuralwatt_api_key}
            COMMAND_CODE_API_KEY=${config.sops.placeholder.bifrost_command_code_api_key}
          '';
        };

        sops.secrets = secretHelpers.mkSecretsFromMap cfg.secretFiles.host {
          bifrost_encryption_key = {
            key = "bifrost/encryption_key";
            path = "/run/secrets/bifrost.encryption_key";
          };
          bifrost_admin_username = {
            key = "bifrost/admin_username";
            path = "/run/secrets/bifrost.admin_username";
          };
          bifrost_admin_password = {
            key = "bifrost/admin_password";
            path = "/run/secrets/bifrost.admin_password";
          };
          bifrost_gemini_api_key = {
            key = "bifrost/gemini_api_key";
            path = "/run/secrets/bifrost.gemini_api_key";
          };
          bifrost_deepseek_api_key = {
            key = "bifrost/deepseek_api_key";
            path = "/run/secrets/bifrost.deepseek_api_key";
          };
          bifrost_opencode_api_key = {
            key = "bifrost/opencode_api_key";
            path = "/run/secrets/bifrost.opencode_api_key";
          };
          bifrost_openrouter_api_key = {
            key = "bifrost/openrouter_api_key";
            path = "/run/secrets/bifrost.openrouter_api_key";
          };
          bifrost_voyage_api_key = {
            key = "bifrost/voyage_api_key";
            path = "/run/secrets/bifrost.voyage_api_key";
          };
          bifrost_merge_gateway_api_key = {
            key = "bifrost/merge_gateway_api_key";
            path = "/run/secrets/bifrost.merge_gateway_api_key";
          };
          bifrost_neuralwatt_api_key = {
            key = "bifrost/neuralwatt_api_key";
            path = "/run/secrets/bifrost.neuralwatt_api_key";
          };
          bifrost_command_code_api_key = {
            key = "bifrost/command_code_api_key";
            path = "/run/secrets/bifrost.command_code_api_key";
          };
        };

        networking.firewall.extraCommands = netHelpers.mkServiceIngressRule {
          sourceCIDR = serviceNetwork.containerSourceCIDR;
          address = serviceNetwork.address;
          ports = [ cfg.port ];
        };

        services.state-backups.services.bifrost = {
          enable = true;
          mode = "live";
          paths = [ appDir ];
          exclude = [
            logsDir
            logsDbPath
            "${logsDbPath}-shm"
            "${logsDbPath}-wal"
            cacheDir
            vectorDir
          ];
        };

        systemd = {
          tmpfiles.rules = [
            "d ${appDir} 0700 bifrost bifrost - -"
            "d ${logsDir} 0700 bifrost bifrost - -"
            "d ${cacheDir} 0700 bifrost bifrost - -"
            "d ${vectorDir} 0700 bifrost bifrost - -"
          ];

          # systemd cannot see the rendered env file's content change at its stable path, so a rotation restarts the unit here.
          services.bifrost.restartTriggers = [ cfg.secretFiles.host ];

          # The env file is installed by sops-install-secrets; start only after it.
          services.bifrost = {
            wants = [ "sops-install-secrets.service" ];
            after = [ "sops-install-secrets.service" ];
            unitConfig.RequiresMountsFor = [ appDir ];
            serviceConfig = {
              DynamicUser = lib.mkForce false;
              User = "bifrost";
              Group = "bifrost";
              ProtectSystem = "strict";
              StateDirectoryMode = "0700";
              BindPaths = [ "${appDir}:${cfg.stateDir}" ];
            };
          };
        };
      };
    };
}
