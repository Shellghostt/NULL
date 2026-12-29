# Connect NULL to Cloudflare Free

This guide deploys NULL's single-owner sync service to **your own Cloudflare Workers Free and D1 Free account**. Local vault use does not require it. Validate deployments with synthetic data and read the [release verification notes](release.md). These are instructions, not a claim that a server is currently deployed for you.

The README reserves space for the owner's upcoming video. This guide contains the complete written procedure. [User guide](user-guide.md)

## 1. Prepare tools and your account

Create a free [Cloudflare account](https://dash.cloudflare.com/sign-up). Check that Workers is on **Free**; do not activate Paid, buy a domain or increase CPU limits. The free `workers.dev` address is sufficient. In the dashboard, establish your Workers subdomain if you have not used Workers before.

Install Git and the repository's pinned Node 22.22.3, Rust 1.100.1 (`wasm32-unknown-unknown` target), and `worker-build` 0.9.0. See [tool setup](setup.md). On the existing developer machine, source `scripts/dev-env.ps1`; other machines should configure their own paths.

From the repository root:

```sh
cd server
npm ci --no-audit --no-fund
cargo install worker-build --version 0.9.0 --locked
rustup target add wasm32-unknown-unknown --toolchain 1.100.1
npx --no-install wrangler login
npm run build
```

Wrangler opens Cloudflare login in your browser. Authenticate privately; never paste API tokens into commands, this repository, recordings or chat. `npm ci` installs the locked Wrangler 4.177.0, not an unpinned latest version.

## 2. Create a private deployment configuration

Keep the committed `server/wrangler.jsonc` unchanged: it is loopback-only with a synthetic database ID. Make an ignored copy in the same directory:

```sh
# From server/; cp works in Bash and PowerShell.
cp wrangler.jsonc .local-cloudflare.jsonc
npx --no-install wrangler d1 create null-sync --config .local-cloudflare.jsonc
```

Copy the returned D1 database ID into `.local-cloudflare.jsonc`. If Wrangler offers automatic config edits, verify the resulting file. Replace its contents with this structure, substituting your actual Worker name, subdomain and database UUID. The sample origin is a placeholder and will not work unchanged:

```json
{
  "$schema": "node_modules/wrangler/config-schema.json",
  "name": "null-sync",
  "main": "build/worker/shim.mjs",
  "compatibility_date": "2026-12-22",
  "workers_dev": true,
  "preview_urls": false,
  "observability": { "enabled": false },
  "vars": {
    "PUBLIC_ORIGIN": "https://null-sync.YOUR-SUBDOMAIN.workers.dev",
    "ALLOW_LOOPBACK": "false"
  },
  "d1_databases": [{
    "binding": "NULL_DB",
    "database_name": "null-sync",
    "database_id": "REPLACE-WITH-YOUR-D1-UUID",
    "migrations_dir": "migrations"
  }]
}
```

The binding must remain `NULL_DB`. `PUBLIC_ORIGIN` must exactly match your final HTTPS origin, with no path or trailing slash. Do not put Cloudflare credentials in `vars`. Do not place this copy in a different directory without correcting relative `main` and migration paths.

## 3. Migrate and deploy

```sh
# From server/; these operate on the selected remote database/Worker.
npx --no-install wrangler d1 migrations apply NULL_DB --remote --config .local-cloudflare.jsonc
npx --no-install wrangler deploy --config .local-cloudflare.jsonc
```

Review migration confirmation and retain all four checked-in migrations. Visit `https://YOUR-WORKER.YOUR-SUBDOMAIN.workers.dev/health`; expect `{"status":"ok","database":"ready"}`. If the actual deployed hostname differs, correct `PUBLIC_ORIGIN` and deploy again. Health proves migrated storage, not that enrollment or independent review is complete.

Do not enable body/SQL/credential logging or install an interactive Cloudflare Access login in front of these native-client API routes. The client requires normal TLS, no redirects and an exact origin.

## 4. Create the one-time owner setup grant

Registration is closed until an administrator provisions a random 32-byte expiring grant. D1 stores only its **SHA-256 digest of the raw bytes**, never the grant. The server atomically consumes it when the first vault enrolls.

On Windows, run the included private local helper from the repository root:

```powershell
powershell.exe -NoProfile -STA -File .\scripts\new-owner-setup.ps1
```

It opens a masked dialog and prints only the path of a SQL file containing the public digest and expiry. The raw grant is held in memory, not written to the file or console. Do not record the dialog. It offers manual reveal on a private screen or copying with conditional 30-second clipboard clearing; OS clipboard history can still retain copies.

Keep that dialog open. In a **second terminal**, from `server/`, apply the exact generated file path:

```powershell
npx --no-install wrangler d1 execute NULL_DB --remote --config .local-cloudflare.jsonc --file "D:\PATH\TO\THE\GENERATED\owner-setup-UNIQUE.sql"
```

Replace the placeholder with the path actually printed by the helper. The statement only provisions an unregistered server with no currently active grant. It expires 15 minutes after generation. Confirm one row changed; if zero changed, check whether an owner or unexpired grant already exists. Do not delete accounts or reset the database to force enrollment. Wait for an old grant to expire before generating/applying a new one.

This convenience helper currently requires Windows. On other systems an administrator must securely generate 32 random bytes, encode as canonical unpadded base64url, provision only the raw-byte digest and a Unix-seconds expiry, and deliver the raw grant privately. Do not hash the encoded text or persist the raw token in SQL/logs. The [wire contract](../server/README.md) defines the existing fields.

## 5. Enroll NULL and connect another device

On the first device, unlock the intended **synthetic local vault**:

1. Open **Settings → Cloud sync and devices**.
2. Select **Enroll this local vault**.
3. Enter the exact deployed **Server origin**, local **Master password**, **Recovery key** and private **Owner setup grant**.
4. Confirm you trust the server and connect before the grant expires.
5. Choose **Sync now**. Copy the displayed **Public vault ID** for your other device.

Do not enter Cloudflare API credentials in NULL. Master/recovery input is used locally to derive the existing authentication material; plaintext passwords and vault/recovery keys are not sent to Cloudflare.

On a second **empty installation**, choose **Connect an existing cloud vault**, then enter the same server origin, public vault ID and current master password. Do not create/enroll a second independent vault into this single-owner service. Lock/exit clears sessions on each device; sign in again to sync. Inspect conflict review before choosing which version to keep.

## 6. Keep it on Free and protect the data

Cloudflare currently lists Workers Free at 100,000 requests/day and 10 ms CPU per request. D1 Free includes 5 million rows read/day, 100,000 rows written/day and 5 GB total storage. Limits are account-wide where documented and can change; check the official pages below before deployment. NULL deliberately imposes lower request/storage bounds and chunk transport; those do not guarantee capacity for every workload or prevent edge-quota exhaustion.

Monitor Worker CPU/request failures and D1 row/storage metrics. On quotas, retain local edits and wait for reset/cooldown; do not upgrade or raise paid allowances. Public health checks also consume the app admission budget, so avoid constant polling.

Make independently restorable encrypted app backups. D1 retention is not a replacement. Keep development and future production resources separate. Before restoring/replacing a D1 database, stop serving traffic, restore the encrypted state, set `sync_state.generation` to a fresh random ID and only then reopen service. Clients must sign in and reconcile; do not reset history/outboxes to hide errors. See [sync recovery](sync-v1.md).

## Troubleshooting

| Response | Check |
| --- | --- |
| 503 / health unavailable | Correct database binding and all migrations applied to the intended remote database. |
| 403 `untrusted_origin` | Deployed origin exactly matches `PUBLIC_ORIGIN`; HTTPS, no trailing slash/path or redirect. |
| 401 on first enrollment | Grant applied, not expired, raw token entered correctly, and no existing owner. |
| 401 after lock or password change | Sign in again; sessions intentionally clear/revoke. |
| 429 / free quota errors | Retain pending edits, respect cooldown and inspect account metrics. |
| 507 `storage_full` | App storage/history bound reached; preserve local data/backups and review capacity. Do not casually delete tombstones/history. |

## Official references

- [Wrangler D1 creation, execution and migrations](https://developers.cloudflare.com/workers/wrangler/commands/d1/)
- [Wrangler configuration](https://developers.cloudflare.com/workers/wrangler/configuration/)
- [Workers Free limits](https://developers.cloudflare.com/workers/platform/limits/)
- [D1 pricing and quotas](https://developers.cloudflare.com/d1/platform/pricing/)
