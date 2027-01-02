# Canonical OCI image refs (registry/repo:tag@sha256:digest).
# Service modules import these; Renovate keeps the full ref current.
{
  tagr = "ghcr.io/suitux/tagr:1.23.1@sha256:f0f1e5e899134fe87864163ee9363676dd2787ed4043f4243962c769b70476cf";

  trek = "docker.io/mauriceboe/trek:latest@sha256:52d70fb70d206105d59a21f210ba4f82542f9cc99e369accd21aeef203aca3a9";

  doclingServe = "quay.io/docling-project/docling-serve:v1.43.0@sha256:8997d99c207148acc01dcbd2b1b37a80545ed057a0126845dcc4eb38f651ed0f";

  paperlessGpt = "ghcr.io/icereed/paperless-gpt:latest@sha256:d668941a829552cc0eddbc7c22506b3480dfbf61bd0d6eae881ad9fcfe2de70c";

  karakeepWeb = "ghcr.io/karakeep-app/karakeep:0.36.0@sha256:b6edd18580d4db13093fcddc6cd1fafc9787524a265c4060352f34c91ca8c9d2";

  karakeepChrome = "ghcr.io/karakeep-app/karakeep-chrome:156.0.8078.47-r1@sha256:4ad61127638dd27bfe685222787c5780dd1d083d23a7658c39af657775814c44";

  karakeepMeilisearch = "docker.io/getmeili/meilisearch:v1.60.2@sha256:b157ba34b1b66bd0a9bfe88a67b50bcd75048a33eea23d5b3a421b42de9fcc64";

  audiomuse = "ghcr.io/neptunehub/audiomuse-ai:3.9.0@sha256:74f7865bccef118a128f89ae80d7beedf7ebb0e24db69646964f5f02cc1c07cf";

  redis7Alpine = "docker.io/library/redis:8-alpine@sha256:7c001f908c1ff6b7cb87fabf75dce17abea4de0f4a4a1e26d94a43a7c2a4ddb2";

  guacd = "docker.io/guacamole/guacd:1.6.0@sha256:8974eaa9ba32f713daf311e7cc8cd7e4cdfba1edea39eed75524e78ef4b08f4f";

  termix = "ghcr.io/lukegus/termix:release-2.1.0@sha256:52e45c1ea3fb85be5b3ade5ff42eed0946fe81131cbd834f6960e00797f17f86";

  omniroute = "ghcr.io/shrub24/omniroute:sha-sha-25965d5@sha256:12d7cf563a5de174f13c32fded4e58c35f841f2a94d97b7af024323a82c78674";

  # Docker Hub directly: the langfuse.com proxy makes its own anonymous pulls and is
  # routinely rate-limited, which fails the unit rather than the pull.
  langfuse = "docker.io/langfuse/langfuse:4.108.0@sha256:0ae6de26017759d5e1fdb1733ecf6f52b07662aa2e54aaf3629586f6569413eb";

  langfuseWorker = "docker.io/langfuse/langfuse-worker:4.108.0@sha256:eac0b45afe9c5ed410aac1b4f4e18737100dac7be3bf44037945356a272980de";

  docsMcpServer = "ghcr.io/arabold/docs-mcp-server:3.9.0@sha256:cc180c94b8f84e76fe7b6db3856c49c289d0dff3e439db4b9e9bea53b26b7e7b";

  hindsight = "ghcr.io/vectorize-io/hindsight:1.4.1-slim@sha256:3a5bb2e759240270e4ee789cdefe452d0207a13be58cc14eaf93dbed3a58e679";

  # GeoPulse ships the backend as a GraalVM native binary and the UI as nginx plus the built
  # SPA; both are multi-arch indexes, and `-native` targets armv8-a, which is Ampere A1.
  geopulseBackend = "docker.io/tess1o/geopulse-backend:2.6.1-native@sha256:ba77f8043b28d34fba92986cf8bf88b5b594b53bea247425ab4f9b795be537f1";

  geopulseUi = "docker.io/tess1o/geopulse-ui:2.6.1@sha256:0c1940c7f6a8e249b6a0a15adcc47b0b9a85013417c313cc86b4c5279fcc17e9";

  # Multi-arch manifest index, including the OCI host's aarch64-linux platform.
  homarr = "ghcr.io/homarr-labs/homarr:v2.17.1@sha256:b0b3ce2b5c025331b78c899938eefc56e073bfe973cb387a0d44957cf60ef33a";

  # Home Assistant's own image: the container is the installation method upstream supports (ADR-0012),
  # and the multi-arch index keeps the pin valid on either architecture.
  homeAssistant = "ghcr.io/home-assistant/home-assistant:2026.12.4@sha256:c3df3045f5b54ba0d889fe0f584284fb0c0feb249e2cfd93c1908e831d6cbfea";

  # Temporary fork pin for system testing: a single arm64 manifest, which is what oci-melb-1
  # runs, with no multi-arch index. Revert to elie222/inbox-zero.
  inboxZero = "ghcr.io/shrub24/inbox-zero:systemone-test@sha256:ffffa35d230a922f1d7562d5d38c4cea11be158e17cd8b947ccabbcad453bbbf";

  # The frontend image serves the application; the API is a separate image.
  sparkyFitness = "docker.io/codewithcj/sparkyfitness:v1.14.1@sha256:5678987c437a6b4eee5b1a129072f2d83c19df026b33d4d14f9c938c32e39291";

  # Fork pin: upstream strips the issuer's trailing slash (`oidcEnvConfig.ts`), which Authentik's
  # issuer can never match (upstream #2772). Revert to codewithcj/sparkyfitness_server on its fix.
  sparkyFitnessServer = "ghcr.io/shrub24/sparkyfitness-backend:oidc-fix@sha256:2d2d650cf582f60eccc983bc94e38a399d6891a19cc629bdfe729e9ec1721c2b";

  # Latitude ships one release tag across all six images, so they move together; the digests
  # are multi-arch index digests, valid on both architectures.
  latitude = {
    web = "docker.io/latitudedata/web:0.3.128@sha256:1a0501210cb67547d3a003bc1aeb306ef13dd39f437530ef60dfe445433662ff";
    api = "docker.io/latitudedata/api:0.3.130@sha256:2c468d96c7e3527d584811f549336957716a475d17dd8fe4fed49239631b7bbc";
    ingest = "docker.io/latitudedata/ingest:0.3.130@sha256:8b14085354cf2fb1c7bfac156883369ca7263ad22e9681d447606f71b07cefb8";
    workers = "docker.io/latitudedata/workers:0.3.130@sha256:fa2f9ce1a7fde77526b72a4e198312c47cb0f23c419f2d9129e3b1a14d9c3ff7";
    workflows = "docker.io/latitudedata/workflows:0.3.130@sha256:ed5ab65841f67b899b8bdc1130003e47aad0391e4b91046094f0d8031a2e1ace";
    migrations = "docker.io/latitudedata/migrations:0.3.130@sha256:24c589cc5c25398c06d8b511db7b72ef888b62be9c96e512d486d0eeeb8092c8";
  };

  latitudeTemporal = "docker.io/temporalio/auto-setup:1.29.7@sha256:f14912b699cf73015ad5c4fc18d522d4b014db90e794039214dfb7c022c2644f";
}
