#!/usr/bin/env python3
"""Print the backend (OTel) side of a trace from Jaeger's HTTP API.

Usage: scripts/backend-trace.py <trace_id> [--jaeger http://localhost:16686]

Spans whose parent is not in Jaeger are children of a client span: the mobile or
web request that sent the traceparent header. That span is in Sentry if the
client sampled the trace. Against Coralogix or another
OTel backend, swap the fetch for that backend's trace API; the trace ID is the same.
"""
import argparse
import json
import sys
import urllib.error
import urllib.request


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("trace_id")
    parser.add_argument("--jaeger", default="http://localhost:16686")
    parser.add_argument("--json", action="store_true", help="print a JSON summary")
    args = parser.parse_args()

    url = f"{args.jaeger}/api/traces/{args.trace_id}"
    try:
        with urllib.request.urlopen(url, timeout=5) as resp:
            data = json.load(resp).get("data") or []
    except urllib.error.HTTPError as err:
        if err.code == 404:
            data = []
        else:
            raise
    if not data:
        print(f"No backend spans for trace {args.trace_id} (not sent, or dropped by the backend sampler).")
        return 1

    trace = data[0]
    services = {k: v["serviceName"] for k, v in trace["processes"].items()}
    span_ids = {s["spanID"] for s in trace["spans"]}
    rows = []
    for span in sorted(trace["spans"], key=lambda s: s["startTime"]):
        parents = [r["spanID"] for r in span.get("references", []) if r["refType"] == "CHILD_OF"]
        parent = parents[0] if parents else None
        tags = {t["key"]: t["value"] for t in span["tags"]}
        rows.append({
            "service": services[span["processID"]],
            "name": span["operationName"],
            "span_id": span["spanID"],
            "parent_span_id": parent,
            "parent_is_client_span": bool(parent and parent not in span_ids),
            "duration_ms": round(span["duration"] / 1000, 1),
            "error": tags.get("otel.status_code") == "ERROR" or tags.get("error") is True,
            "graphql_error_codes": tags.get("graphql.error.codes"),
        })

    if args.json:
        print(json.dumps({"trace_id": args.trace_id, "jaeger_url": f"{args.jaeger}/trace/{args.trace_id}", "spans": rows}, indent=2))
        return 0

    print(f"Trace {args.trace_id}: {len(rows)} backend spans  ->  {args.jaeger}/trace/{args.trace_id}")
    for r in rows:
        note = []
        if r["parent_is_client_span"]:
            note.append(f"parent {r['parent_span_id']} is the client span")
        if r["error"]:
            note.append("ERROR" + (f" {r['graphql_error_codes']}" if r["graphql_error_codes"] else ""))
        print(f"  {r['service']:18} {r['name'][:38]:38} {r['duration_ms']:>7} ms  {'; '.join(note)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
