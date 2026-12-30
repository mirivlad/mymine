#!/usr/bin/env bash
# Save a locally verified image together with its exact tag list and image ID.
#
# Usage: scripts/save-image-artifact.sh IMAGE TAGS OUTPUT_DIR
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 IMAGE TAGS OUTPUT_DIR" >&2
  exit 2
fi

IMAGE=$1
TAGS=$2
OUT_DIR=$3

mkdir -p "$OUT_DIR"
mapfile -t tags < <(printf '%s\n' "$TAGS" | sed '/^[[:space:]]*$/d' | awk '!seen[$0]++')
if [ "${#tags[@]}" -eq 0 ]; then
  echo "No tags provided for $IMAGE" >&2
  exit 1
fi

image_id=$(docker image inspect --format '{{.Id}}' "$IMAGE")
case "$image_id" in
  sha256:*) ;;
  *)
    echo "Invalid image ID for $IMAGE: $image_id" >&2
    exit 1
    ;;
esac

for tag in "${tags[@]}"; do
  tag_id=$(docker image inspect --format '{{.Id}}' "$tag")
  if [ "$tag_id" != "$image_id" ]; then
    echo "Tag $tag resolves to $tag_id, expected $image_id" >&2
    exit 1
  fi
done

printf '%s\n' "${tags[@]}" > "$OUT_DIR/tags.txt"
printf '%s\n' "$image_id" > "$OUT_DIR/image-id.txt"
docker save --output "$OUT_DIR/image.tar" "${tags[@]}"
test -s "$OUT_DIR/image.tar"

printf 'Saved %s (%s) with %d tag(s) to %s\n' "$IMAGE" "$image_id" "${#tags[@]}" "$OUT_DIR"
