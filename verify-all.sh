#!/usr/bin/env bash
# Full regression: unit tests, browser E2E, adversarial suites, route smoke, inbox replay,
# and the end-to-end Kafka risk pipeline.
set -uo pipefail
ROOT=/home/shoue
FAIL=0

run() {
  echo "===== $1 ====="
  shift
  "$@" || FAIL=$((FAIL + 1))
}

docker network inspect risk-net >/dev/null 2>&1 || docker network create risk-net
(cd "$ROOT/coaching-platform" && docker compose up -d --build >/dev/null)
(cd "$ROOT/exam-service" && docker compose up -d --build >/dev/null)
(cd "$ROOT/risk-pipeline" && docker compose up -d --build >/dev/null)
for i in $(seq 1 60); do
  curl -fsS http://localhost:18081/health/ready >/dev/null 2>&1 &&
  curl -fsS http://localhost:8002/health >/dev/null 2>&1 &&
  curl -fsS http://localhost:8004/health >/dev/null 2>&1 && break
  sleep 2
done

run "main unit" bash -c "cd $ROOT/coaching-platform && ./scripts/run-tests.sh"
run "exam unit" bash -c "cd $ROOT/exam-service && ./scripts/run-tests.sh"
run "browser e2e" bash -c "cd $ROOT/e2e && ./run-e2e.sh"
(cd "$ROOT/coaching-platform" && docker compose up -d >/dev/null)
for i in $(seq 1 30); do curl -fsS http://localhost:18081/health/ready >/dev/null 2>&1 && break; sleep 2; done
for suite in attack attack2 attack3 attack4; do
  run "$suite" docker run --rm --network host -v "$ROOT/e2e":/work -w /work --entrypoint node coaching-e2e "$suite.mjs"
done
run "route smoke" docker run --rm --network host -v "$ROOT/e2e":/work -w /work --entrypoint node coaching-e2e smoke.mjs
run "inbox replay" docker run --rm --network host -v "$ROOT/e2e":/work -w /work --entrypoint node coaching-e2e inbox.mjs
run "risk pipeline" docker run --rm --network risk-net -v "$ROOT/risk-pipeline":/work -w /work python:3.12-slim python tests/verify_pipeline.py

echo "FAILED SUITES: $FAIL"
exit "$FAIL"
