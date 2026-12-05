# Canonical OCI image refs (registry/repo:tag@sha256:digest).
# Service modules import these; Renovate keeps the full ref current.
{
  tagr = "ghcr.io/suitux/tagr:1.19.1@sha256:bcf952f7114036d9b8cf9731c5e46e7fda8c22780808f38f3040b79e1217902f";

  trek = "docker.io/mauriceboe/trek:latest@sha256:9ae862e870f0ebdbc724125a78b5a1cfd447c5e6965536acbc818bbdab083ede";

  doclingServe = "quay.io/docling-project/docling-serve:v1.41.0@sha256:77be9c6a9bf12bec31206679358a5fe0f74361cbfbe1b3f013fc2dfe10abb740";

  paperlessGpt = "ghcr.io/icereed/paperless-gpt:latest@sha256:d668941a829552cc0eddbc7c22506b3480dfbf61bd0d6eae881ad9fcfe2de70c";

  karakeepWeb = "ghcr.io/karakeep-app/karakeep:0.35.0@sha256:6f7d32ef296ddf1fc7c67ff56b8a201b7006a6a47b92b202afee1338841b353d";

  karakeepChrome = "ghcr.io/karakeep-app/karakeep-chrome:156.0.8078.47-r1@sha256:4ad61127638dd27bfe685222787c5780dd1d083d23a7658c39af657775814c44";

  karakeepMeilisearch = "docker.io/getmeili/meilisearch:v1.59.0@sha256:159db8c7967f7443f7f4b73fe0382e31cbdc27727641d9867d246c71685ad0e5";

  audiomuse = "ghcr.io/neptunehub/audiomuse-ai:3.8.0@sha256:7e75b8b3586bcd460da9028534ce8e8111f9591d5669961d0044596b64cb1547";

  redis7Alpine = "docker.io/library/redis:8-alpine@sha256:87c61606a75b9881ae72965b6c1e3a6d676294877cad108035812c34b06b7434";

  guacd = "docker.io/guacamole/guacd:1.6.0@sha256:8974eaa9ba32f713daf311e7cc8cd7e4cdfba1edea39eed75524e78ef4b08f4f";

  termix = "ghcr.io/lukegus/termix:release-2.1.0@sha256:52e45c1ea3fb85be5b3ade5ff42eed0946fe81131cbd834f6960e00797f17f86";

  omniroute = "ghcr.io/shrub24/omniroute:sha-sha-25965d5@sha256:12d7cf563a5de174f13c32fded4e58c35f841f2a94d97b7af024323a82c78674";

  # Docker Hub directly: the langfuse.com proxy makes its own anonymous pulls and is
  # routinely rate-limited, which fails the unit rather than the pull.
  langfuse = "docker.io/langfuse/langfuse:4.94.0@sha256:6a08d0f90e11e05149197117602735d9aaa98c30eeeb445bc1844538f499aa67";

  langfuseWorker = "docker.io/langfuse/langfuse-worker:4.94.0@sha256:32b94b87c99ad51375e5dddf15c57f572e3d8a59aa602c63e68158c014caad8d";

  docsMcpServer = "ghcr.io/arabold/docs-mcp-server:3.5.0@sha256:290580d5954755277f137a6bc4e064086d74c6d9c351f9b22fabe7c6d9ce39fa";

  hindsight = "ghcr.io/vectorize-io/hindsight:1.3.1-slim@sha256:16f12a9518a3b736bd48ed19b764dcc18130fbbbd167e7856f9a473aa695076d";

  tududi = "docker.io/chrisvel/tududi:1.15.1@sha256:2b15d6b8ce51c61253cc9b588fa19abce6ce939565ff9683ffd56a1ab251b015";

  # GeoPulse ships the backend as a GraalVM native binary and the UI as nginx plus the built
  # SPA; both are multi-arch indexes, and `-native` targets armv8-a, which is Ampere A1.
  geopulseBackend = "docker.io/tess1o/geopulse-backend:2.5.1-native@sha256:9e467a5aff37d602221116cb74e6e2b82e4593d6260b745c69eee9659c8453c4";

  geopulseUi = "docker.io/tess1o/geopulse-ui:2.5.1@sha256:5052a3c4de1bc0dd87bcc5cae83e8474790e28b8c025ad4f4f05c402ea86a272";

  # Multi-arch manifest index, including the OCI host's aarch64-linux platform.
  homarr = "ghcr.io/homarr-labs/homarr:v2.16.0@sha256:8f697d0d94c04170708d2ea0aa42420ace43ad741639dcb325e232bc1c8bcabc";

  # Home Assistant's own image: the container is the installation method upstream supports (ADR-0012),
  # and the multi-arch index keeps the pin valid on either architecture.
  homeAssistant = "ghcr.io/home-assistant/home-assistant:2026.12.0@sha256:c9919da0a62f34530d1c640e15c4ec145e86360e22c30d6c55fb59304824f6b6";

  # Temporary fork pin for system testing: a single arm64 manifest, which is what oci-melb-1
  # runs, with no multi-arch index. Revert to elie222/inbox-zero.
  inboxZero = "ghcr.io/shrub24/inbox-zero:systemone-test@sha256:ffffa35d230a922f1d7562d5d38c4cea11be158e17cd8b947ccabbcad453bbbf";

  # The frontend image serves the application; the API is a separate image.
  sparkyFitness = "docker.io/codewithcj/sparkyfitness:v1.13.2@sha256:155cb6ad2cc0de06007199f5ba7628c37bdeedbe10068527d855e6f2fc961837";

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
