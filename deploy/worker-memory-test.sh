#!/usr/bin/env bash
# Measures the worker's peak memory while it analyses four photos at once
# (jobs.AnalysisWorkers), and the API's while it takes them two at a time, under the
# limits a server gives them (deploy/stack.sh; ADR 0022): the worker must make an item
# of each, and the kernel must stop nothing. Four rounds: a phone's JPEG and a PNG of
# 12 megapixels, a cut-out with noisy transparency, and a JPEG of 40 megapixels on its
# side; it prints the peak of each.
# Then the API must refuse pictures made to cost memory (ADR 0009), take as many uploads
# at once as it lets in, each of the largest size, and still run.
#
# The stack is the server's own (deploy/compose.sh's rendered configuration with
# throwaway settings), because the mock AI of development never decodes a photo in
# the worker. The AI is a stand-in inside the stack: the network has no way out,
# api.openai.com is a container of this test with this test's own certificate, and
# the key is made up, so no AI is called. The stand-in answers only when four
# requests wait at once, which proves that four photos were in work together.
#
# Uses the images of LOOKLY_VERSION (default: the checked-out commit); builds none.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ -e deploy/server.env ]]; then
  echo "worker-memory-test: deploy/server.env exists; run this in a checkout without server settings" >&2
  exit 1
fi
LOOKLY_VERSION=${LOOKLY_VERSION:-$(git rev-parse HEAD)}
export LOOKLY_VERSION
tmp=$(mktemp -d)
stack() { docker compose -p lookly-memory -f "$tmp/stack.json" "$@"; }
finish() {
  local rc=$?
  trap - EXIT
  if [[ $rc != 0 && -s $tmp/stack.json ]]; then stack logs --no-color --tail 40 api worker api.openai.com >&2 || true; fi
  if [[ -s $tmp/stack.json ]]; then stack down -v --remove-orphans >/dev/null 2>&1 || true; fi
  rm -rf "$tmp" deploy/server.env
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT TERM

printf '%s\n' "sk-test-$(openssl rand -hex 16)" "" "" | deploy/new-server-env.sh memory.example.com >/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=api.openai.com -addext subjectAltName=DNS:api.openai.com \
  -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
cat >"$tmp/ai.js" <<'JS'
// Answers as OpenAI does, but only when four requests wait at once (or 50 s passed).
const fs = require("node:fs");
const answer = JSON.stringify({
  subject: "single_garment", category: "pants", subcategory: "jeans", colors: ["blue"], pattern: "denim", material: "denim",
  sleeveLength: null, fit: "slim", style: "casual", season: ["spring"], gender: "unisex", formality: "casual",
  confidence: Object.fromEntries(process.env.CONFIDENCE.split(",").map((k) => [k, 0.9])),
});
let waiting = [];
const release = () => {
  console.log(`together ${waiting.length}`);
  for (const res of waiting) res.end(JSON.stringify({ choices: [{ finish_reason: "stop", message: { content: answer } }], usage: {} }));
  waiting = [];
};
let timer;
require("node:https").createServer({ key: fs.readFileSync("/ai/key.pem"), cert: fs.readFileSync("/ai/cert.pem") }, (req, res) => {
  req.resume().on("end", () => {
    res.setHeader("content-type", "application/json");
    waiting.push(res);
    clearTimeout(timer);
    if (waiting.length === 4) release();
    else timer = setTimeout(release, 50_000);
  });
}).listen(443);
JS
chmod 755 "$tmp"
chmod 644 "$tmp"/*
# The names of the answer's confidences, from the source the worker is built from.
confidence=$(grep -h '^var ConfidenceKeys = ' apps/api/internal/vision/*.go | grep -o '"[A-Za-z]*"' | tr -d '"' | paste -sd,)
[[ -n $confidence ]] || { echo "worker-memory-test: the confidence keys were not found" >&2; exit 1; }
# The server's configuration, with this test's network and stand-in. The limits
# are what deploy/compose.sh gave the server's containers.
# The stand-in has a health check because `up --wait` of older Compose versions (2.38,
# CI's) fails for a container whose check is off.
listens='require("node:net").connect(443, "127.0.0.1", () => process.exit(0)).on("error", () => process.exit(1))'
deploy/compose.sh config --format json |
  jq --arg listens "$listens" --arg tmp "$tmp" --arg confidence "$confidence" '
    .name = "lookly-memory"
    | .services |= {postgres, migrate, api, worker, "api.openai.com": {
        image: .web.image, pull_policy: "never", entrypoint: ["node", "/ai/ai.js"], environment: {CONFIDENCE: $confidence},
        healthcheck: {test: ["CMD", "node", "-e", $listens], interval: "1s", retries: 60}, volumes: ["\($tmp):/ai:ro"]}}
    | .services[] |= (del(.networks) | .restart = "no")
    | .services.worker.environment.SSL_CERT_FILE = "/ai-cert.pem"
    | .services.worker.environment.AI_VISION_TIMEOUT_MS = "55000"
    | .services.worker.volumes += [{type: "bind", source: "\($tmp)/cert.pem", target: "/ai-cert.pem", read_only: true}]
    | .networks = {default: {internal: true}}
    | .volumes |= map_values({})' >"$tmp/stack.json"
limit=$(jq -r '.services.worker.mem_limit' "$tmp/stack.json")
gomemlimit=$(jq -r '.services.worker.environment.GOMEMLIMIT' "$tmp/stack.json")

stack up -d --wait --wait-timeout 180 api worker api.openai.com >"$tmp/up.log" 2>&1 ||
  { cat "$tmp/up.log" >&2; stack ps -a >&2; exit 1; }
address() { docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$(stack ps -q api)"; }
base=http://$(address):8080

# peaks <service>: "<the process> <the container's cgroup>", in MiB, since it
# started. The cgroup counts the files the kernel keeps in memory too, which it
# gives back when the limit is near.
peaks() {
  local id pid path file
  id=$(stack ps -q "$1")
  pid=$(docker inspect -f '{{.State.Pid}}' "$id")
  if path=$(grep -oP '^0::\K.*' "/proc/$pid/cgroup") && [[ -e /sys/fs/cgroup$path/memory.peak ]]; then
    file=/sys/fs/cgroup$path/memory.peak
  else
    file=/sys/fs/cgroup/memory$(grep -oP '^[0-9]+:memory:\K.*' "/proc/$pid/cgroup")/memory.max_usage_in_bytes
  fi
  echo "$(($(awk '/^VmHWM:/ { print $2 }' "/proc/$pid/status") / 1024)) $(($(<"$file") / 1048576))"
}
# api_runs: the API's container was never stopped or started again.
api_runs() {
  [[ $(docker inspect -f '{{.State.OOMKilled}} {{.RestartCount}} {{.State.Running}}' "$(stack ps -q api)") == "false 0 true" ]] ||
    { echo "worker-memory-test: the API was stopped (out of memory?)" >&2; exit 1; }
}
round=0
tokens=()
for kind in jpeg png cutout large; do
  round=$((round + 1))
  # The photos wait for a worker that has just started: it takes four at once,
  # and its peak is this round's.
  stack stop worker >/dev/null 2>&1
  token=$(python3 -I -B deploy/worker-memory.py upload "$base" "$kind") || { api_runs; exit 1; }
  tokens+=("$token")
  stack start worker >/dev/null 2>&1
  python3 -I -B deploy/worker-memory.py wait "$base" "$token"
  read -r process container <<<"$(peaks worker)"
  worker=$(stack ps -q worker)
  [[ $(docker inspect -f '{{.State.OOMKilled}} {{.RestartCount}} {{.State.Running}}' "$worker") == "false 0 true" ]] ||
    { echo "worker-memory-test: the worker was stopped (out of memory?)" >&2; exit 1; }
  [[ $(stack logs --no-color --no-log-prefix api.openai.com | grep -c '^together 4$') == "$round" ]] ||
    { echo "worker-memory-test: the four photos were not in work at once" >&2; exit 1; }
  api_runs
  echo "PEAK $kind: worker process $process MiB, its container $container MiB with file cache; limit $((limit / 1048576)) MiB, GOMEMLIMIT $gomemlimit; the API so far: process $(peaks api | cut -d' ' -f1) MiB"
done
python3 -I -B deploy/worker-memory.py refuse "$base" || { api_runs; exit 1; }
api_runs
echo "PEAK api (16 uploads and 4 refused, two at a time): process $(peaks api | cut -d' ' -f1) MiB"
python3 -I -B deploy/worker-memory.py crowd "$base" "${tokens[@]:1}" || { api_runs; exit 1; }
api_runs
read -r process container <<<"$(peaks api)"
echo "PEAK api (then as many uploads at once as it lets in): process $process MiB, its container $container MiB; limit $(($(jq -r '.services.api.mem_limit' "$tmp/stack.json") / 1048576)) MiB"
echo "worker-memory-test passed"
