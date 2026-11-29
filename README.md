# Coaching E2E & Security Tests

Browser-level end-to-end and adversarial HTTP tests for the two product services. Everything runs inside Docker with Playwright and Chromium — no local browser, Node or SDK install required.

> Tests: [coaching-platform](https://github.com/RaiyanKhan19-41453-3/coaching-platform) and [proctored-exam-service](https://github.com/RaiyanKhan19-41453-3/proctored-exam-service)

## Run

```bash
./run-e2e.sh
```

The script:
1. Starts both real Docker stacks and waits for health.
2. Builds the Playwright image (Chromium + system deps).
3. Runs the suites below.
4. Stops the main-platform containers; the exam service is left running.

## Seed data

`seed-main.mjs` and `seed-exam.mjs` fill the dev stacks with realistic demo data (users, courses,
batches, sessions, attendance, invoices, leads, announcements, exams, candidates, attempts,
proctor events, evidence and reports). Both are idempotent and safe to re-run. Run them with both
stacks up, before capturing screenshots:

```bash
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e seed-main.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e seed-exam.mjs
```

`seed-exam.mjs` writes `/work/seed-exam.json` so `capture.mjs` can show a live candidate
session (`SEED_FILE=/work/seed-exam.json`). It is gitignored. Writing tokens into that
file is **opt-in**: by default it contains only IDs (no reusable credentials). Set
`SEED_WRITE_TOKENS=1` to include the fresh single-use candidate/attempt tokens when a
capture actually needs to drive a live session.

## Suites

| File | What it verifies |
| --- | --- |
| `tests/main.spec.ts` | Platform UI sign-in, live SignalR notification delivered from an API-created announcement, presigned material upload through the UI |
| `tests/exam.spec.ts` | Main-platform JWT accepted by the exam service, examiner seeds an exam, candidate enters token/attempt token in the UI, answers MCQ, submits, sees report, results published |
| `attack.mjs` | Auth forgery (wrong key, `alg:none`), missing tokens, tenant-header spoofing, RBAC escalation, integration key, injection, validation, path traversal, cross-tenant reads, brute-force rate limiting |
| `attack2.mjs` | Cross-tenant IDOR using real IDs, cross-candidate attempt/evidence/report access, foreign attempt tokens and question IDs, token reuse |
| `attack3.mjs` | Expired tokens, malformed JSON, invalid enums, negative values, rate limits, parallel report-generation races |
| `attack4.mjs` | Annihilation suite: JWT claim abuse, JSON/path/query fuzzing, CORS and header smuggling, content-type confusion, 30-way uniqueness race, 25-way attempt-token race, webhook replay flood |
| `smoke.mjs` | Opens every frontend route in both UIs and asserts it renders without redirects or page errors |
| `inbox.mjs` | Replays the exam-results webhook with a stable event id and asserts exactly one notification is created, while a new event id creates another |

The attack scripts sign JWTs with the repository's known development key — that is why production must replace `JWT_KEY` and refuses to start with the default.

## Run individual suites

```bash
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e attack.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e attack2.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e attack3.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e attack4.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e smoke.mjs
docker run --rm --network host -v "$PWD":/work -w /work --entrypoint node coaching-e2e inbox.mjs
```

## Layout

```
playwright.config.ts   Playwright settings (headless, 1 worker, traces on failure)
helpers.ts             JWT generation and API helpers
tests/                 Browser specs
attack*.mjs            Adversarial HTTP suites
Dockerfile             node:22-bookworm + @playwright/test + chromium deps
run-e2e.sh             Orchestration
```

## Screenshots

`capture.mjs` and `capture-main-clean.mjs` capture the UI screenshots embedded in both service READMEs.

```
# All platform + exam screenshots (captures against the running stacks)
docker run --rm --network host -v "$PWD":/work -w /work \
  -v /home/shoue/coaching-platform/docs/screenshots:/main \
  -v /home/shoue/exam-service/docs/screenshots:/exam \
  -e MAIN_SHOT_DIR=/main -e EXAM_SHOT_DIR=/exam \
  --entrypoint node coaching-e2e capture.mjs

# Fresh-tenant platform screenshots (clean dashboard, live notifications, uploads)
docker run --rm --network host -v "$PWD":/work -w /work \
  -v /home/shoue/coaching-platform/docs/screenshots:/main \
  -e MAIN_SHOT_DIR=/main \
  --entrypoint node coaching-e2e capture-main-clean.mjs
```

## Expectations

All suites exit 0 when healthy. A `VULN` line means an attack succeeded and must be fixed in the corresponding service before release.
