#!/bin/sh
# Puts SigLIP 2 on a vault, or takes it off, as PhotoVault Installer does.
#
# Usage: Scripts/install-tagger.sh <mounted vault> [siglip|none]
#
# Any other model in .catalog/models — an earlier version's — goes first, so
# the vault never needs room for both. Tags already made stay in the catalog.
# SigLIP 2 is copied by Scripts/siglip/install.sh, from the package built in
# this checkout.
set -eu
cd "$(dirname "$0")/.."
MOUNT="${1:-}"
MOUNT="${MOUNT%/}"
CHOICE="$(printf '%s' "${2:-siglip}" | tr '[:upper:]' '[:lower:]')"
[ -n "$MOUNT" ] || { echo "usage: Scripts/install-tagger.sh <mounted vault> [siglip|none]" >&2; exit 64; }
case "$CHOICE" in
    siglip|none) ;;
    *) echo "error: tagging is siglip or none (got $CHOICE)" >&2; exit 64 ;;
esac
[ -d "$MOUNT/.catalog" ] || [ -d "$MOUNT/Photos" ] || { echo "error: $MOUNT doesn't look like a vault" >&2; exit 1; }

MODELS="$MOUNT/.catalog/models"
remove() {
    folder="$1"; name="$2"
    rm -rf "$MODELS/.$folder-incoming" "$MODELS/.$folder-outgoing"
    if [ -d "$MODELS/$folder" ]; then
        rm -rf "$MODELS/$folder"
        echo "$name: taken off the vault (its tags are kept)"
    fi
}

if [ -d "$MODELS" ]; then
    for dir in "$MODELS"/*/; do
        [ -d "$dir" ] || continue
        folder="$(basename "$dir")"
        [ "$folder" = SigLIP2 ] || remove "$folder" "An earlier version's tagging model ($folder)"
    done
fi

case "$CHOICE" in
    siglip) Scripts/siglip/install.sh "$MOUNT" ;;
    none) remove SigLIP2 "SigLIP 2"; echo "Tagging: none on this vault" ;;
esac
