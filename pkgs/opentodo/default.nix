{
  lib,
  buildGoModule,
  buildNpmPackage,
  curl,
  fetchFromGitHub,
  fetchurl,
  gnused,
  jq,
  nix,
  nix-update,
  runCommand,
  writeShellApplication,
}:

let
  version = "1.13.3";

  src = fetchFromGitHub {
    owner = "OpenTodoApp";
    repo = "OpenTodo";
    tag = "v${version}";
    hash = "sha256-iEipmn5VszdWdmJdQgIE9aSQxUnNhqLehBe1EjajtlA=";
  };

  # The release signs the web app's file list. Installed apps that trusted that
  # signature refuse a self-built app, so the build reuses the signature, which
  # is only valid while the files listed are byte for byte the release's.
  releaseManifest = fetchurl {
    url = "https://github.com/OpenTodoApp/OpenTodo/releases/download/v${version}/opentodo-web-manifest-v${version}.json";
    hash = "sha256-++8akwNu+22AxZ990dlV2OtQusFwEW9CTOm7CEowhjY=";
  };

  web = buildNpmPackage {
    pname = "opentodo-web";
    inherit version src;

    sourceRoot = "${src.name}/web";
    # The build writes to ../internal/web/dist, outside the npm root.
    postUnpack = ''
      chmod -R u+w "$sourceRoot/.."
    '';

    npmDepsHash = "sha256-H1pwDBrkb2PiL+8UOck4lC7UESdwY21nbqiAuqOnE00=";

    # Embedded in the app; the release build sets it the same way.
    env.OPENTODO_VERSION = "v${version}";

    nativeBuildInputs = [ jq ];

    installPhase = ''
      runHook preInstall

      dist=../internal/web/dist
      if ! jq -e --slurpfile release ${releaseManifest} \
        '.format == $release[0].format and .payload == $release[0].payload' \
        "$dist/app-manifest.json" >/dev/null; then
        echo "opentodo-web: the built app differs from the files the v${version} release signs" >&2
        exit 1
      fi
      cp ${releaseManifest} "$dist/app-manifest.json"
      cp -r "$dist" "$out"

      runHook postInstall
    '';
  };

  goModule = {
    inherit version src;
    vendorHash = "sha256-iEVu/L6LXBa51kn9R0mA9NZRM42xIFtbC/uGUiAZhBo=";
    env.CGO_ENABLED = 0;
  };

  websign = buildGoModule (
    goModule
    // {
      pname = "opentodo-websign";
      subPackages = [ "cmd/websign" ];
      meta.mainProgram = "websign";
    }
  );
in
buildGoModule (
  finalAttrs:
  goModule
  // {
    pname = "opentodo";

    subPackages = [ "cmd/opentodo" ];

    ldflags = [
      "-s"
      "-w"
      "-X main.version=v${version}"
    ];

    preBuild = ''
      rm -rf internal/web/dist
      cp -r --no-preserve=mode ${web} internal/web/dist
    '';

    # The module fetch does not need the web app.
    overrideModAttrs = _: { preBuild = ""; };

    passthru = {
      inherit web websign;

      tests.signed =
        runCommand "opentodo-signed-test"
          {
            nativeBuildInputs = [
              finalAttrs.finalPackage
              websign
              curl
            ];
          }
          ''
            export HOME=$PWD OPENTODO_DATA_DIR=$PWD/data OPENTODO_ADDR=127.0.0.1:18080
            mkdir data
            opentodo &
            server=$!
            trap 'kill $server' EXIT
            curl --silent --fail --retry 50 --retry-connrefused --retry-delay 1 \
              http://127.0.0.1:18080/healthz >/dev/null
            websign verify -require-signed http://127.0.0.1:18080/
            touch $out
          '';

      updateScript = lib.getExe (writeShellApplication {
        name = "opentodo-update";
        runtimeInputs = [
          gnused
          nix
          nix-update
        ];
        text = ''
          nix-update --flake --subpackage web opentodo "$@"
          version=$(sed -n 's/^  version = "\(.*\)";$/\1/p' pkgs/opentodo/default.nix)
          url="https://github.com/OpenTodoApp/OpenTodo/releases/download/v$version/opentodo-web-manifest-v$version.json"
          hash=$(nix hash convert --hash-algo sha256 --to sri "$(nix-prefetch-url "$url")")
          sed -i "/opentodo-web-manifest/{n;s|hash = \"[^\"]*\";|hash = \"$hash\";|}" pkgs/opentodo/default.nix
        '';
      });
    };

    meta = {
      description = "Self-hosted, offline-first task manager with a web app, CalDAV and MCP";
      homepage = "https://open-todo.app";
      changelog = "https://github.com/OpenTodoApp/OpenTodo/releases/tag/v${version}";
      license = lib.licenses.agpl3Only;
      platforms = lib.platforms.linux;
      mainProgram = "opentodo";
    };
  }
)
