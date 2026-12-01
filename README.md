# Currency Contracts

Sui Move smart contracts for EVE Token. The build, release and deploy pipeline mirrors
[world-contracts](https://github.com/evefrontier/world-contracts).

| Path | What |
|------|------|
| `contracts/currency/` | `currency::EVE` Move package + tests; `Published.toml` records each env's on-chain lineage |
| `deployments/<env>/currency.json` | Committed per-env manifest: chainId, package ids, `sharedObjects.eveCurrency`, MVR ids |
| `scripts/` | Deploy helpers (`deploy.sh`, `finalize-currency.sh`, `mvr.sh`, `ci-deploy.sh`, …) |
| `ts-scripts/` | Manifest helpers (`build-manifest.ts`, `clear-published.ts`) |
| `docker/` | CI / release image — see [`docker/README.md`](docker/README.md) |
| `.github/workflows/` | `pr.yml`, `release.yml`, `deploy.yml` |

Envs: `localnet`, `dev` / `test` / `uat` (Sui testnet), `live` (Sui mainnet).

## Quick Start

### Prerequisites
- Docker (only for containerized deployment)
- OR Sui CLI + Node.js (version in `.nvmrc`) + pnpm (for local development)

### Setup

1. **Create environment file and configure:**
   ```bash
   cp env.example .env
   ```
   Set `SUI_NETWORK` to the target env and `DEPLOYER_PRIVATE_KEY` to the deployer key.

2. **Get your private key:**
   ```bash
   # If you have an existing Sui wallet:
   sui keytool export --key-identity YOUR_ADDRESS

   # Or generate a new one:
   sui keytool generate ed25519
   ```
   Copy the `suiprivkey1…` value to `DEPLOYER_PRIVATE_KEY` in `.env`.

## Docker Deployment

### Build Image
```bash
docker build -t eve-currency-contracts:latest --target release-stage -f docker/Dockerfile .
```

### Deploy & Configure
```bash
docker run --rm \
  -v "$(pwd)/.env:/app/.env:ro" \
  -v "$(pwd)/deployments:/app/deployments" \
  eve-currency-contracts:latest
```

Pass `upgrade` as the last argument to upgrade an existing lineage instead of publishing.
Or use compose, which builds and runs the same image:

```bash
docker compose -f docker/compose.yml run --rm deploy
```

The image publishes the package, finalizes `Currency<EVE>` in the CoinRegistry and writes
`deployments/<env>/currency.json`. It does not register with MVR — that is done by the
Deploy workflow. On failure, check `deployments/<env>/deploy.log` for details.

## CI/CD

- **Pull requests** (`pr.yml`): Move format, lint and tests in the `ci-stage` image, plus
  format/typecheck of `ts-scripts/`.
- **Release** (`release.yml`): pushing a `vX.Y.Z` tag runs the
  checks and pushes `ghcr.io/evefrontier/eve-currency-contracts:<tag>`.
- **Deploy** (`deploy.yml`, manual): pick an image tag, env, mode and on-chain version.
  - `deploy` — new lineage: publish, finalize the Currency, create the MVR PackageInfo and
    point the MVR name at it (`set_network`).
  - `upgrade` — upgrade the existing lineage and record git metadata for the new version.

  The workflow opens a PR with the updated `Published.toml` and `currency.json`; merge it to
  keep the records current. It uses the `SUI_DEPLOYER_KEY` / `SUI_APPCAP_KEY` secrets on the
  matching GitHub environment (`dev`, `test`, `uat`, `live`).

### MVR

Names are `@evefrontier/currency-<env>`, and `@evefrontier/currency` for `live`. A `deploy`
needs `mvr.currency.appCap` in the env's `currency.json`. Creating one is a one-time,
manual mainnet step:

```bash
./scripts/mvr.sh bootstrap-appcap <env> currency
```

Or record an existing AppCap:

```bash
./scripts/mvr.sh set-appcap <env> currency <appCapId>
```

## Local Development

### Install Dependencies
```bash
pnpm install
```

### Build Contracts
```bash
pnpm run build
```

### Run Tests
```bash
pnpm run test
```

### Format and Lint
```bash
pnpm run fmt
pnpm run lint
```

### Deploy Locally

Deploys the EVE token package to a **running** localnet. Start a local node first
(e.g. `sui start --with-faucet --force-regenesis`) and fund your active address from the
faucet.

```bash
./scripts/deploy.sh localnet
```
