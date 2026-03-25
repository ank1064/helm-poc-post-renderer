#!/usr/bin/env bash
#
# Sample renderer: injects custom labels into all Kubernetes resources.
# Reads YAML from stdin, writes modified YAML to stdout.
#
# Configure labels via INJECT_LABELS env var (comma-separated key=value):
#   INJECT_LABELS="team=platform,cost-center=eng"

set -euo pipefail

INPUT=$(cat)

if [[ -z "${INJECT_LABELS:-}" ]]; then
    echo "${INPUT}"
    exit 0
fi

RESULT="${INPUT}"
TMPFILE=$(mktemp)
trap 'rm -f "${TMPFILE}"' EXIT

IFS=',' read -ra PAIRS <<< "${INJECT_LABELS}"
for pair in "${PAIRS[@]}"; do
    key="${pair%%=*}"
    value="${pair#*=}"
    echo "${RESULT}" | awk -v k="${key}" -v v="${value}" '
        {
            # Track when we enter a metadata: block and its indentation level
            if ($0 ~ /^[[:space:]]*metadata:/) {
                match($0, /^[[:space:]]*/);
                meta_indent = RLENGTH;
                in_metadata = 1;
            } else if (in_metadata) {
                match($0, /^[[:space:]]*/);
                cur_indent = RLENGTH;
                # Exited metadata block if indentation is same or less (and not blank)
                if (cur_indent <= meta_indent && $0 !~ /^[[:space:]]*$/) {
                    in_metadata = 0;
                }
            }

            if (in_metadata && $0 ~ /^[[:space:]]*labels:/) {
                print;
                match($0, /^[[:space:]]*/);
                indent = substr($0, RSTART, RLENGTH) "  ";
                print indent k ": " v;
                next;
            }
            print;
        }
    ' > "${TMPFILE}"
    RESULT=$(cat "${TMPFILE}")
done

echo "${RESULT}"
