#!/usr/bin/env bash
# Deploy the EVE currency package to a deployment env.
# Assumes the target node is already running (for localnet, start it separately).
#
# Usage: ./scripts/deploy.sh [localnet|dev|test|uat|live] [deploy|publish|upgrade]
source "$(dirname "$0")/lib.sh"

PKG=currency

setup
ENV=$(get_env "${1:-}")
MODE="${2:-publish}"
NETWORK=$(get_network "$ENV")
DEPLOY_DIR="deployments/$ENV"
ensure_deploy_dir "$ENV"
start_logging "$ENV" "deploy-currency ($MODE)"

# `deploy` (workflow term for a new lineage) is a synonym for `publish`.
case "$MODE" in
    deploy|publish) MODE="publish" ;;
    upgrade) ;;
    *) echo "Usage: $0 [localnet|dev|test|uat|live] [deploy|publish|upgrade]" >&2; exit 1 ;;
esac

ensure_client_env "$ENV" "$(get_rpc "$ENV")"

# localnet test-publishes into an ephemeral pubfile; named envs use the
# committed Published.toml maintained by sui.
PUBFILE=""
if [[ "$ENV" == "localnet" ]]; then
    if [[ "$MODE" == "publish" ]]; then
        # A fresh localnet publish starts a new lineage; drop the stale manifest.
        rm -f "$(manifest_path "$ENV")"
    fi
    PUBFILE="$REPO_ROOT/$DEPLOY_DIR/Pub.$ENV.toml"
    rm -f "$PUBFILE" "$REPO_ROOT/contracts/$PKG/Pub.$ENV.toml"
fi

echo "Running '$MODE' for [$PKG] to $ENV (network: $NETWORK) ..."
if [[ "$MODE" == "upgrade" ]]; then
    upgrade "$PKG" "$ENV" "$DEPLOY_DIR/$PKG.publish.json"
else
    publish "$PKG" "$ENV" "$PUBFILE" "$DEPLOY_DIR/$PKG.publish.json"
fi

pnpm exec tsx ts-scripts/build-manifest.ts "$DEPLOY_DIR" "$ENV" "$(chain_id)" "$PKG"

# Only a publish creates the Currency; an upgrade keeps the existing registration
# (build-manifest preserves sharedObjects.eveCurrency).
if [[ "$MODE" == "publish" ]]; then
    ./scripts/finalize-currency.sh "$ENV"
fi

echo "Done ('$MODE') currency to $ENV."
echo "  Manifest: $(manifest_path "$ENV")"
echo "  Log:      $DEPLOY_DIR/deploy.log"
