#!/usr/bin/env bash
#
# Drop-in replacement for the Harness helm post-renderer binary.
#
# This script lives at the ORIGINAL binary path:
#   /opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer
#
# The real Harness binary is moved to:
#   /opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer.original
#
# When Harness invokes the post-renderer, it hits this script instead.
# Manifests flow through a pipeline of custom renderers (stdin -> stdout)
# and the original Harness binary always runs last.
#
# To add a custom renderer, drop an executable into:
#   /opt/harness-delegate/custom-renderers/
# Each renderer must read YAML from stdin and write YAML to stdout.
# They execute in alphabetical order by filename (use numeric prefixes
# like 01-labels.sh, 02-annotations.sh to control order).
#
# Environment variables (all optional):
#   CUSTOM_RENDERERS_DIR     - Override renderers directory (default: /opt/harness-delegate/custom-renderers)
#   SKIP_CUSTOM_RENDERERS    - Set to "true" to skip all custom renderers
#   SKIP_HARNESS_RENDERER    - Set to "true" to skip the original Harness binary
#   POST_RENDER_DEBUG        - Set to "true" to enable debug logging to stderr

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORIGINAL_BINARY="${SCRIPT_DIR}/harness-helm-post-renderer.original"
CUSTOM_RENDERERS_DIR="${CUSTOM_RENDERERS_DIR:-/opt/harness-delegate/custom-renderers}"
SKIP_CUSTOM_RENDERERS="${SKIP_CUSTOM_RENDERERS:-false}"
SKIP_HARNESS_RENDERER="${SKIP_HARNESS_RENDERER:-false}"
POST_RENDER_DEBUG="${POST_RENDER_DEBUG:-false}"

log() {
    if [[ "${POST_RENDER_DEBUG}" == "true" ]]; then
        echo "[post-render-wrapper] $*" >&2
    fi
}

log "=== Post-render wrapper invoked ==="
log "Script location : ${BASH_SOURCE[0]}"
log "Original binary : ${ORIGINAL_BINARY}"
log "Renderers dir   : ${CUSTOM_RENDERERS_DIR}"

# ── Build the pipeline ────────────────────────────────────────────────
# Collect all executables to run in order:
#   1. Custom renderers from CUSTOM_RENDERERS_DIR (sorted alphabetically)
#   2. Original Harness binary (always last)

PIPELINE=()

if [[ "${SKIP_CUSTOM_RENDERERS}" != "true" ]] && [[ -d "${CUSTOM_RENDERERS_DIR}" ]]; then
    while IFS= read -r renderer; do
        if [[ -x "${renderer}" ]]; then
            PIPELINE+=("${renderer}")
            log "Queued custom renderer: ${renderer}"
        else
            log "Skipping non-executable: ${renderer}"
        fi
    done < <(find "${CUSTOM_RENDERERS_DIR}" -maxdepth 1 -type f | sort)
fi

if [[ "${SKIP_CUSTOM_RENDERERS}" != "true" ]] && [[ ${#PIPELINE[@]} -eq 0 ]]; then
    log "No custom renderers found in ${CUSTOM_RENDERERS_DIR}"
fi

if [[ "${SKIP_HARNESS_RENDERER}" != "true" ]]; then
    if [[ -x "${ORIGINAL_BINARY}" ]]; then
        PIPELINE+=("${ORIGINAL_BINARY}")
        log "Queued original Harness binary: ${ORIGINAL_BINARY}"
    else
        log "ERROR: Original Harness binary not found at ${ORIGINAL_BINARY}"
        log "Manifests will pass through WITHOUT Harness post-rendering"
    fi
fi

log "Pipeline has ${#PIPELINE[@]} stage(s)"

# ── Execute the pipeline ──────────────────────────────────────────────
# Each stage reads stdin, transforms, writes stdout.
# If no stages, just pass through.

if [[ ${#PIPELINE[@]} -eq 0 ]]; then
    log "Empty pipeline, passing manifests through unchanged"
    cat
    exit 0
fi

# Build a shell pipe command: stage1 | stage2 | ... | stageN
# Each stage is a separate process reading from the previous one's stdout.
PIPE_CMD=""
for i in "${!PIPELINE[@]}"; do
    if [[ $i -eq 0 ]]; then
        PIPE_CMD="\"${PIPELINE[$i]}\""
    else
        PIPE_CMD="${PIPE_CMD} | \"${PIPELINE[$i]}\""
    fi
done

log "Executing pipeline: ${PIPE_CMD}"
eval "${PIPE_CMD}"
rc=$?

log "Pipeline exited with code ${rc}"
log "=== Post-render wrapper finished ==="
exit ${rc}
