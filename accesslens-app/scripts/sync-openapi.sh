#!/bin/sh
# Copies the frozen contract from the backend into the APIClient target, where the Swift OpenAPI Generator
# build plugin reads it. Run after every contract change, then rebuild. APIClientTests fail while the copy is stale.
set -eu
here="$(cd "$(dirname "$0")/.." && pwd)"
src="$here/../accesslens-backend/packages/contracts/openapi.json"
dst="$here/AccessLensKit/Sources/APIClient/openapi.json"
cp "$src" "$dst"
echo "Synced $(basename "$src") → AccessLensKit/Sources/APIClient/openapi.json"
