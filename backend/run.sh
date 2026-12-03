#!/usr/bin/env bash
# Start one backend service with OpenTelemetry zero-code instrumentation.
# Usage: ./run.sh gateway|payments
# Env vars follow https://opentelemetry.io/docs/zero-code/js/ ; override any of them.
set -euo pipefail
cd "$(dirname "$0")"

SERVICE="${1:?usage: run.sh gateway|payments}"

export OTEL_SERVICE_NAME="${OTEL_SERVICE_NAME:-checkout-$SERVICE}"
export OTEL_TRACES_EXPORTER="${OTEL_TRACES_EXPORTER:-otlp}"
export OTEL_METRICS_EXPORTER="${OTEL_METRICS_EXPORTER:-none}"
export OTEL_LOGS_EXPORTER="${OTEL_LOGS_EXPORTER:-none}"
export OTEL_EXPORTER_OTLP_ENDPOINT="${OTEL_EXPORTER_OTLP_ENDPOINT:-http://localhost:4318}"
export OTEL_EXPORTER_OTLP_PROTOCOL="${OTEL_EXPORTER_OTLP_PROTOCOL:-http/protobuf}"
# OTel's default sampler. It honors the sampled flag in an incoming traceparent,
# so a trace the mobile SDK did not sample is dropped here too.
# Set OTEL_TRACES_SAMPLER=always_on to keep every backend trace.
export OTEL_TRACES_SAMPLER="${OTEL_TRACES_SAMPLER:-parentbased_always_on}"
export OTEL_NODE_ENABLED_INSTRUMENTATIONS="${OTEL_NODE_ENABLED_INSTRUMENTATIONS:-http,express,graphql,undici}"

exec npm run --silent "$SERVICE"
