# OpenTodo: the repository's source build as a native service. Listener and public URL from
# the canonical route, sign-in from the identity contract.
_: {
  ci.updates.packages.opentodo = { };

  perSystem =
    { config, ... }:
    {
      checks.opentodo-signed = config.packages.opentodo.tests.signed;
    };

  flake.modules.nixos.opentodo =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.services.opentodo;
      globals = import ../../policy/globals.nix;
      secretHelpers = import ../../lib/secrets.nix { inherit lib; };
      route = config.repo.web.catalog.opentodo or null;
      oidcClient = config.services.identity.oidc.clients.opentodo or null;
      dataDir = "/srv/data/opentodo";
      dbFile = "${dataDir}/opentodo.db";
      exportDir = "${config.services.state-backups.stagingRoot}/opentodo";
    in
    {
      imports = [
        ../backups/state-backups/_consumer.nix
      ];

      options.services.opentodo = {
        settings = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          description = "OPENTODO_* environment of the server; secrets belong in the rendered environment file.";
        };

        secretFiles = {
          host = secretHelpers.mkSecretFileOptionWithDefault "opentodo-host-secrets" ../../secrets/services/opentodo.yaml;
          oidc = secretHelpers.mkSecretFileOption "opentodo-oidc-secrets";
        };
      };

      config = {
        assertions = [
          {
            assertion = route != null;
            message = "services.opentodo: canonical web-policy route 'repo.web.catalog.opentodo' is missing; declare the opentodo route under its host in policy/web-services.nix.";
          }
          {
            assertion = oidcClient != null;
            message = "services.opentodo: identity client 'opentodo' is missing; declare it in policy/identity.nix.";
          }
        ];

        services.opentodo.settings = lib.mapAttrs (_: lib.mkDefault) {
          OPENTODO_ADDR = "127.0.0.1:${toString route.upstreamPort}";
          OPENTODO_DATA_DIR = dataDir;
          OPENTODO_BASE_URL = route.publicUrl;

          OPENTODO_OIDC_ISSUER = oidcClient.issuerUrl;
          OPENTODO_OIDC_CLIENT_ID = oidcClient.clientId;
          OPENTODO_OIDC_DISPLAY_NAME = oidcClient.providerName;
          # The owner keeps password sign-in under SSO-only; it is the break-glass account.
          OPENTODO_OIDC_SSO_ONLY = "true";
          # SSO-only refuses password registration, so open sign-up admits provider identities only.
          OPENTODO_ALLOW_SIGNUP = "true";

          OPENTODO_PUSH = "on";
          OPENTODO_MAPS = "on";
          OPENTODO_AUTOMATIONS = "on";
          # Presets: they seed the owner's settings on the first start only.
          OPENTODO_CALDAV = "true";
          OPENTODO_CALDAV_PUSH = "true";
          OPENTODO_CALENDAR_FEEDS = "true";
          OPENTODO_MCP = "true";
          OPENTODO_MCP_WRITES = "true";

          OPENTODO_SMTP_HOST = "smtp.resend.com:587";
          OPENTODO_SMTP_SECURITY = "starttls";
          OPENTODO_SMTP_USER = "resend";
          OPENTODO_SMTP_FROM = "OpenTodo <todo@${globals.domain}>";
        };

        sops.secrets =
          secretHelpers.mkSecretsFromMap cfg.secretFiles.host {
            opentodo_setup_token = {
              key = "opentodo/setup_token";
              path = "/run/secrets/opentodo.setup_token";
            };
            opentodo_smtp_password = {
              key = "opentodo/smtp_password";
              path = "/run/secrets/opentodo.smtp_password";
            };
          }
          // secretHelpers.mkSecretsFromMap cfg.secretFiles.oidc {
            opentodo_oidc_client_secret = {
              key = "opentodo/client_secret";
              path = "/run/secrets/opentodo.oidc_client_secret";
            };
          };

        sops.templates."opentodo.environment" = {
          mode = "0400";
          restartUnits = [ "opentodo.service" ];
          content = ''
            OPENTODO_SETUP_TOKEN=${config.sops.placeholder.opentodo_setup_token}
            OPENTODO_OIDC_CLIENT_SECRET=${config.sops.placeholder.opentodo_oidc_client_secret}
            OPENTODO_SMTP_PASSWORD=${config.sops.placeholder.opentodo_smtp_password}
          '';
        };

        users.users.opentodo = {
          isSystemUser = true;
          group = "opentodo";
          home = dataDir;
        };
        users.groups.opentodo = { };

        systemd.tmpfiles.rules = [ "d ${dataDir} 0700 opentodo opentodo - -" ];

        systemd.services.opentodo = {
          description = "OpenTodo";
          wantedBy = [ "multi-user.target" ];
          wants = [
            "network-online.target"
            "sops-install-secrets.service"
          ];
          after = [
            "network-online.target"
            "sops-install-secrets.service"
          ];
          environment = cfg.settings;
          unitConfig.RequiresMountsFor = [ dataDir ];
          serviceConfig = {
            ExecStart = lib.getExe config.repo.packages.opentodo;
            EnvironmentFile = config.sops.templates."opentodo.environment".path;
            User = "opentodo";
            Group = "opentodo";
            # A restore from the web app exits and is applied by the next start.
            Restart = "on-failure";

            ReadWritePaths = [ dataDir ];
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            PrivateDevices = true;
            PrivateUsers = true;
            RemoveIPC = true;
            NoNewPrivileges = true;
            CapabilityBoundingSet = "";
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ProtectProc = "invisible";
            ProcSubset = "pid";
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
              "AF_UNIX"
            ];
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
              "~@resources"
            ];
            UMask = "0077";
          };
        };

        services.notify.events.opentodo.failure = { };

        # `-readonly` keeps a missing database from being created empty and then adopted.
        # The raw copy keeps attachments, the push key pair and panel-entered secrets; the
        # rest is recreated by the server or is upstream's own pre-migration copy.
        services.state-backups.services.opentodo = {
          enable = true;
          mode = "export";
          paths = [ dataDir ];
          exclude = [
            dbFile
            "${dbFile}-wal"
            "${dbFile}-shm"
            "${dataDir}/opentodo.lock"
            "${dataDir}/opentodo-jobs.lock"
            "${dataDir}/tmp"
            "${dataDir}/cache"
            "${dataDir}/backups"
          ];
          exportPaths = [ "${exportDir}/opentodo.db" ];
          prepareCommands = [
            "${pkgs.coreutils}/bin/mkdir -p ${exportDir}"
            "${pkgs.sqlite}/bin/sqlite3 -readonly ${dbFile} ${lib.escapeShellArg ".backup ${exportDir}/opentodo.db"}"
          ];
          cleanupCommands = [ "${pkgs.coreutils}/bin/rm -rf ${exportDir}" ];
        };
      };
    };
}
