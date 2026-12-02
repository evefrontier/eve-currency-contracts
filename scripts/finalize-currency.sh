#!/usr/bin/env bash
# Finalize EVE currency registration in the CoinRegistry (0xc) after a publish.
#
# `init` sends Currency<EVE> to the registry address; finalize_registration
# receives it and shares it. Records the shared Currency as
# sharedObjects.eveCurrency in the env manifest. Idempotent.
#
# Usage: ./scripts/finalize-currency.sh <localnet|dev|test|uat|live>
source "$(dirname "$0")/lib.sh"

PKG=currency
COIN_REGISTRY_ID="0xc"

setup
ENV=$(get_env "${1:-}")
MANIFEST=$(manifest_path "$ENV")
PUBLISH_JSON="deployments/$ENV/$PKG.publish.json"
require_manifest "$ENV"

# Types keep the package's original id across upgrades.
PKG_ID=$(jq -r --arg p "$PKG" '.packages[$p].originalId // .packages[$p].publishedAt // empty' "$MANIFEST")
[[ -z "$PKG_ID" ]] && { echo "ERROR: $MANIFEST missing packages.$PKG" >&2; exit 1; }

COIN_TYPE="$PKG_ID::EVE::EVE"
CURRENCY_TYPE="0x2::coin_registry::Currency<$COIN_TYPE>"

if [[ "$(jq -r '.sharedObjects.eveCurrency.type // empty' "$MANIFEST")" == "$CURRENCY_TYPE" ]]; then
    echo "sharedObjects.eveCurrency already set; skipping."
    exit 0
fi

[[ -f "$PUBLISH_JSON" ]] || { echo "ERROR: missing publish output: $PUBLISH_JSON" >&2; exit 1; }
CURRENCY_ID=$(jq -r --arg t "$CURRENCY_TYPE" \
    '.objectChanges[] | select(.type=="created" and .objectType==$t) | .objectId' \
    "$PUBLISH_JSON" | head -1)
[[ -z "$CURRENCY_ID" ]] && { echo "ERROR: $CURRENCY_TYPE not created in $PUBLISH_JSON" >&2; exit 1; }

ensure_client_env "$ENV" "$(get_rpc "$ENV")"

OUT="deployments/$ENV/$PKG.finalize.json"
tmp=$(mktemp)
tmp_err=$(mktemp)
sui client ptb \
    --move-call 0x2::coin_registry::finalize_registration "<$COIN_TYPE>" \
        "@$COIN_REGISTRY_ID" "@$CURRENCY_ID" \
    --json > "$tmp" 2> "$tmp_err" || true
if [[ "$(head -c1 "$tmp")" != "{" ]]; then
    echo "ERROR: finalize_registration failed:" >&2
    cat "$tmp" "$tmp_err" >&2
    rm -f -- "$tmp" "$tmp_err"
    exit 1
fi
if [[ -s "$tmp_err" ]]; then
    cat "$tmp_err" >&2
fi
rm -f -- "$tmp_err"
mv "$tmp" "$OUT"

# A shared Currency<EVE> in the changes is the proof the registration succeeded.
shared=$(jq -c --arg t "$CURRENCY_TYPE" '
    [.objectChanges[]
     | select(.type=="created" and .objectType==$t and (.owner|type=="object") and (.owner|has("Shared")))]
    | first // empty' "$OUT")
[[ -z "$shared" ]] && { echo "ERROR: no shared $CURRENCY_TYPE created in $OUT" >&2; exit 1; }

tmp=$(mktemp)
jq --argjson c "$shared" '
    .sharedObjects = (.sharedObjects // {})
    | .sharedObjects.eveCurrency = {
        id: $c.objectId,
        initialSharedVersion: ($c.owner.Shared.initial_shared_version | tostring),
        type: $c.objectType
      }' "$MANIFEST" > "$tmp" && mv "$tmp" "$MANIFEST"

echo "EVE currency finalized in CoinRegistry."
echo "  Digest: $(jq -r '.digest // .effects.transactionDigest // empty' "$OUT")"
echo "  sharedObjects.eveCurrency=$(jq -r '.sharedObjects.eveCurrency.id' "$MANIFEST")"
