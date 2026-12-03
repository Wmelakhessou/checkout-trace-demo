#!/usr/bin/env bash
# From a Sentry issue to its backend (OTel) trace, with the Sentry CLI (https://cli.sentry.dev).
# Usage: scripts/issue-to-backend.sh <org>/<ISSUE-SHORT-ID>   e.g. my-org/CHECKOUT-WEBVIEW-1
set -euo pipefail
issue="${1:?usage: $0 <org>/<ISSUE-SHORT-ID>}"

trace_id=$(sentry issue view "$issue" --json --fields event.contexts.trace.trace_id 2>/dev/null \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["event"]["contexts"]["trace"]["trace_id"])')

echo "Latest event of $issue is in trace $trace_id"
echo
"$(dirname "$0")/backend-trace.py" "$trace_id"
