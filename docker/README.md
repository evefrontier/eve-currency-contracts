# Docker

One Dockerfile, one pinned toolchain: `SUI_VERSION=testnet-v1.78.0` (plus
`PNPM_VERSION=12.10.1`), declared as build `ARG`s in [`Dockerfile`](Dockerfile).
Keep it in step with world-contracts. The CI workflows build this Dockerfile,
so they inherit the pin automatically.

| Stage | Used by |
|-------|---------|
| **ci-stage** | `pr.yml`, `release.yml` — format + lint + test contracts |
| **build-stage** | `release-stage` — prebuilt contracts |
| **release-stage** | `release.yml` pushes it to GHCR; `deploy.yml` runs a pinned tag of it to deploy/upgrade an env |

Every deploy writes `deployments/<env>/currency.json` — the manifest (chainId,
package ids, `sharedObjects.eveCurrency`, MVR ids) downstream consumers read.

## Release image

Deploy vehicle: given `SUI_NETWORK` (deployment env: `localnet|dev|test|uat|live`)
and `DEPLOYER_PRIVATE_KEY` (via `.env` or env vars) it publishes the currency
package, finalizes the `Currency<EVE>` in the CoinRegistry and writes
`currency.json`. MVR registration is done by the Deploy workflow
(`scripts/ci-deploy.sh`).

```bash
docker compose -f docker/compose.yml run --rm deploy   # reads ../.env
```
