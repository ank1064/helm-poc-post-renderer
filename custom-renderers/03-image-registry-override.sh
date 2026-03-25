#!/usr/bin/env bash
#
# Sample renderer: rewrites container image registries.
# Reads YAML from stdin, writes modified YAML to stdout.
#
# Useful for air-gapped / private registry environments.
# Configure via IMAGE_REGISTRY_MAP env var:
#   IMAGE_REGISTRY_MAP="docker.io=my-private-registry.corp.com,gcr.io=my-private-registry.corp.com"

set -euo pipefail

INPUT=$(cat)

if [[ -z "${IMAGE_REGISTRY_MAP:-}" ]]; then
    echo "${INPUT}"
    exit 0
fi

RESULT="${INPUT}"

IFS=',' read -ra PAIRS <<< "${IMAGE_REGISTRY_MAP}"
for pair in "${PAIRS[@]}"; do
    src="${pair%%=*}"
    dst="${pair#*=}"
    RESULT=$(echo "${RESULT}" | sed "s|image: \"${src}/|image: \"${dst}/|g; s|image: ${src}/|image: ${dst}/|g")
done

echo "${RESULT}"
