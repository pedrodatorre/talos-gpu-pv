#!/bin/bash
set -euo pipefail
export OLLAMA_MODELS=/lab/models OLLAMA_CONTEXT_LENGTH=1024 OLLAMA_DEBUG=1
if [[ -d /models ]]; then export OLLAMA_MODELS=/models; fi
ollama serve >/tmp/server.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; tail -30 /tmp/server.log' EXIT
for i in {1..60}; do curl -fsS localhost:11434/api/version && break; sleep 1; done
ollama show qwen2.5:0.5b >/dev/null 2>&1 || ollama pull qwen2.5:0.5b >/tmp/pull.log 2>&1
curl -fsS --max-time 180 localhost:11434/api/generate -d '{"model":"qwen2.5:0.5b","prompt":"Reply only with the number equal to 6 times 7.","stream":false,"options":{"temperature":0,"num_predict":16}}'
echo
ollama ps
curl -fsS localhost:11434/api/ps
echo
