#!/usr/bin/env bash
# Scan a locally built/pulled image with Trivy and enforce the explicit CVE policy.
#
# Usage: scripts/trivy-scan.sh IMAGE NAME [REPORT_DIR]
#
# Always writes a complete JSON report (all severities, no ignore file) to REPORT_DIR.
# The blocking gate checks CRITICAL/HIGH findings, including unfixed ones, minus the
# explicitly justified entries in .trivyignore.yaml. New findings are not suppressed
# automatically.
set -euo pipefail

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  echo "Usage: $0 IMAGE NAME [REPORT_DIR]" >&2
  exit 2
fi

IMAGE=$1
NAME=$2
REPORT_DIR=${3:-trivy-reports}
REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TRIVY_IMAGE="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
CACHE_DIR=${TRIVY_CACHE_DIR:-${RUNNER_TEMP:-/tmp}/trivy-cache}
IGNORE_FILE="$REPO_ROOT/.trivyignore.yaml"

test -f "$IGNORE_FILE"
mkdir -p "$REPORT_DIR" "$CACHE_DIR"
REPORT_DIR=$(cd "$REPORT_DIR" && pwd)

# Metadata is stored next to the full scan artifact for traceability.
{
  echo "image=$IMAGE"
  echo "name=$NAME"
  echo "image_id=$(docker image inspect --format '{{.Id}}' "$IMAGE")"
  echo "trivy_version=0.77.0"
  echo "scanned_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit_sha=${GITHUB_SHA:-local}"
} > "$REPORT_DIR/${NAME}-trivy-metadata.txt"

# 1. Preserve a complete scan artifact: all severities, no ignore file, no suppression.
docker run --rm \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$CACHE_DIR:/root/.cache/trivy" \
  -v "$REPORT_DIR:/reports" \
  "$TRIVY_IMAGE" image \
    --scanners vuln \
    --timeout 20m \
    --no-progress \
    --ignorefile "" \
    --format json \
    --output "/reports/${NAME}-trivy-full.json" \
    "$IMAGE"

# 2. Blocking policy gate: fail on every CRITICAL/HIGH finding not explicitly listed
#    in .trivyignore.yaml, including findings without a FixedVersion.
docker run --rm \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$CACHE_DIR:/root/.cache/trivy" \
  -v "$IGNORE_FILE:/root/.trivyignore.yaml:ro" \
  "$TRIVY_IMAGE" image \
    --scanners vuln \
    --timeout 20m \
    --no-progress \
    --ignorefile /root/.trivyignore.yaml \
    --severity CRITICAL,HIGH \
    --exit-code 1 \
    "$IMAGE" | tee "$REPORT_DIR/${NAME}-trivy-gate.txt"
