#!/usr/bin/env bash
# Load an image artifact and verify every recorded tag still resolves to the recorded image ID.
#
# Usage: scripts/verify-image-artifact.sh ARTIFACT_DIR
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 ARTIFACT_DIR" >&2
  exit 2
fi

DIR=$1
for file in image.tar image-id.txt tags.txt; do
  if [ ! -s "$DIR/$file" ]; then
    echo "Missing or empty artifact file: $DIR/$file" >&2
    exit 1
  fi
done

expected_id=$(tr -d '\r\n' < "$DIR/image-id.txt")
case "$expected_id" in
  sha256:*) ;;
  *)
    echo "Invalid recorded image ID in $DIR/image-id.txt: $expected_id" >&2
    exit 1
    ;;
esac

docker load --input "$DIR/image.tar" >/dev/null

count=0
while IFS= read -r tag; do
  [ -n "$tag" ] || continue
  actual_id=$(docker image inspect --format '{{.Id}}' "$tag")
  if [ "$actual_id" != "$expected_id" ]; then
    echo "Image ID mismatch for $tag: got $actual_id, expected $expected_id" >&2
    exit 1
  fi
  count=$((count + 1))
done < "$DIR/tags.txt"

if [ "$count" -eq 0 ]; then
  echo "No tags found in $DIR/tags.txt" >&2
  exit 1
fi

printf 'Verified artifact %s: image ID %s, %d tag(s)\n' "$DIR" "$expected_id" "$count"
