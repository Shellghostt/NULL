# Cloudflare foundation smoke check

Passed on 2026-12-23 using Wrangler 4.177.0, the committed Rust Worker, a new temporary D1 database, and only the public synthetic foundation marker. Browser OAuth credentials remained in the provider's external credential store. The all-zero local Wrangler configuration was not modified; the temporary configuration/evidence is outside the repository on D:.

| Check | Actual result |
| --- | --- |
| Remote migration | 0001_foundation.sql applied |
| Remote D1 query | Expected `NULL foundation` marker |
| HTTPS GET /health | 200, ready, no-store |
| GET /register | 404 |
| POST /health | 405, Allow GET |
| Changed synthetic D1 marker | Generic 503 without database details |
| Restored marker | 200 |
| Cleanup | Temporary Worker and database deleted successfully |

Initial TLS handshakes failed during provisioning; all HTTP checks above ran after HTTPS became ready with certificate verification enabled. Uploaded Worker: 230.58 KiB (65.13 KiB compressed); reported startup: 7 ms. No account/vault/sync endpoints, secrets, production resources, or paid subscriptions were created. The account's workers.dev namespace was registered for deployment.

Local evidence: `D:\Developer\NULL\cloudflare-smoke`. [PR validation comment](https://github.com/Shellghostt/NULL/pull/1#issuecomment-7983682804). No persistent app backend is left running; this was a foundation feasibility check.

Current documented limits were checked against [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) and [D1 limits](https://developers.cloudflare.com/d1/platform/limits/). The smoke test does not establish full sync throughput, ongoing free-tier suitability, backup reliability, or security acceptance; measure those in the relevant later milestones.
