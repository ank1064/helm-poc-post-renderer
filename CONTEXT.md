# Harness Helm Post-Render Wrapper POC - Session Context

## What We Built

A drop-in replacement wrapper for the Harness `harness-helm-post-renderer` binary
on the delegate pod, plus a Helm chart to test it with.

## Directory: ~/sandbox/harness-helm-poc/

```
harness-helm-poc/
├── mychart/                        # Helm chart (harness-helm-poc, v0.1.0, nginx)
│   ├── Chart.yaml
│   ├── values.yaml
│   ├── .helmignore
│   └── templates/
│       ├── _helpers.tpl
│       ├── deployment.yaml
│       ├── service.yaml
│       ├── configmap.yaml
│       ├── ingress.yaml
│       ├── serviceaccount.yaml
│       └── NOTES.txt
├── post-render-wrapper.sh          # THE WRAPPER - replaces the Harness binary
├── custom-renderers/               # Pluggable renderer scripts (stdin→stdout)
│   ├── 01-inject-labels.sh         # Injects labels via INJECT_LABELS env var
│   ├── 02-inject-annotations.sh    # Injects annotations via INJECT_ANNOTATIONS env var
│   └── 03-image-registry-override.sh  # Rewrites image registries via IMAGE_REGISTRY_MAP
├── setup.sh                        # Installs wrapper + renderers onto delegate pod
├── test-on-delegate.sh             # Full E2E test script against delegate pod
└── CONTEXT.md                      # This file
```

## Delegate Pod Details

- **Namespace:** ankit-delegate
- **Pod:** ank-delegate-756f899bcf-5rt7q
- **Cluster:** gke_customer-success-244100_us-west1-a_cxe-k8s

### Binary Paths on the Delegate

| What | Path |
|------|------|
| Original Harness binary (backed up) | `/opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer.original` |
| Wrapper script (installed in place) | `/opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer` |
| Custom renderers directory | `/opt/harness-delegate/custom-renderers/` |
| Helm binary on delegate | `/opt/harness-delegate/client-tools/helm/v3.13.3/helm` |
| Chart copied to delegate | `/tmp/harness-helm-poc/mychart/` |

## How the Wrapper Works

```
Harness calls what it thinks is its binary
  │
  stdin (rendered manifests)
  │
  ├─→ 01-inject-labels.sh           (custom, alphabetical order)
  ├─→ 02-inject-annotations.sh      (custom)
  ├─→ 03-image-registry-override.sh (custom)
  ├─→ harness-helm-post-renderer.original  (real Harness binary, always last)
  │
  stdout → back to Helm
```

## Current Status

### COMPLETED
1. Helm chart created and validated (renders cleanly)
2. Post-render wrapper script created and tested locally
3. Custom renderers (labels, annotations, image override) created and tested
4. setup.sh - copies everything to delegate and swaps the binary
5. test-on-delegate.sh - automated E2E test
6. **Files deployed to delegate pod** (steps 1-5 of test-on-delegate.sh ran successfully)
7. **Custom renderers work** (step 6 with SKIP_HARNESS_RENDERER=true passes)
8. Harness MCP server configured at ~/.cursor/mcp.json

### KNOWN ISSUE
- The original Harness binary needs a `.release` folder context that only exists
  when Harness orchestrates the deployment (not when running `helm template` directly)
- Error: `unable to load release: release folder '.release' doesn't exist`
- This is EXPECTED for local testing. The binary will work when triggered via a
  real Harness pipeline.
- Use `SKIP_HARNESS_RENDERER=true` for local/direct helm testing

## Next Steps

1. **Reload Cursor** to activate Harness MCP server
2. Use MCP to trigger a real Harness Helm pipeline that will exercise the full
   wrapper (custom renderers + original Harness binary) end-to-end
3. Verify the custom labels/annotations appear in the deployed resources

## Rollback Command

```bash
kubectl exec -n ankit-delegate ank-delegate-756f899bcf-5rt7q -- \
  mv /opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer.original \
     /opt/harness-delegate/client-tools/harness-helm-post-renderer/v0.1.7/harness-helm-post-renderer
```

## Cleanup Commands

```bash
kubectl exec -n ankit-delegate ank-delegate-756f899bcf-5rt7q -- rm -rf /tmp/harness-helm-poc
kubectl exec -n ankit-delegate ank-delegate-756f899bcf-5rt7q -- rm -rf /opt/harness-delegate/custom-renderers
```

## Harness MCP Config

File: `~/.cursor/mcp.json`
- Account ID: CY1YpsojTmOTyXeQ02NTKQ (auto-extracted from PAT)
- Default Org: default
- Toolsets: platform, pipelines, services, environments, connectors, infrastructure, delegates, templates
