#!/usr/bin/env bash
# Re-verify loaded tags against the recorded image ID, then push every recorded tag.
#
# Usage: scripts/push-image-artifact.sh ARTIFACT_DIR
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 ARTIFACT_DIR" >&2
  exit 2
fi

DIR=$1
expected_id=$(tr -d '\r\n' < "$DIR/image-id.txt")
case "$expected_id" in
  sha256:*) ;;
  *)
    echo "Invalid recorded image ID in $DIR/image-id.txt: $expected_id" >&2
    exit 1
    ;;
esac

count=0
while IFS= read -r tag; do
  [ -n "$tag" ] || continue
  actual_id=$(docker image inspect --format '{{.Id}}' "$tag")
  if [ "$actual_id" != "$expected_id" ]; then
    echo "Image ID mismatch for $tag before push: got $actual_id, expected $expected_id" >&2
    exit 1
  fi
  docker push "$tag"
  count=$((count + 1))
done < "$DIR/tags.txt"

if [ "$count" -eq 0 ]; then
  echo "No tags found in $DIR/tags.txt" >&2
  exit 1
fi
