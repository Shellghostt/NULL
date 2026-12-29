# NULL Cloudflare walkthrough

Narrated explanatory graphics; not a live dashboard recording. No real credentials or music. Follow [the complete guide](../cloudflare.md) for prerequisites and exact commands.

## Connect NULL to Cloudflare Free

Connect NULL to Cloudflare Free. This walkthrough explains the setup using placeholders. NULL is still a development preview. Use synthetic vault data until independent review and release checks are complete.

## Prepare your free account and tools

Create a free Cloudflare account and keep Workers on the Free plan. Install the pinned developer tools from the setup guide. In the server folder, install locked dependencies, sign in privately with Wrangler, and build the Worker.

## Create a D1 database

Copy the local Wrangler configuration into the ignored deployment file. Create a D1 database named null sync using that configuration. Save the returned database identifier. Keep the committed loopback configuration unchanged.

## Match the exact HTTPS origin

Edit the private deployment configuration using the full guide. Set the binding to NULL underscore D B and insert your database identifier. Enable the workers dot dev address, disable loopback access, and set the exact HTTPS public origin. Keep observability disabled.

## Apply migrations, then deploy

Apply all checked in migrations to the intended remote D1 database, then deploy the Worker using the same configuration. Open its health endpoint. Expect status okay and database ready. If the hostname differs, correct the public origin and deploy again.

## Provision one private owner grant

Run the Windows owner setup helper on a private screen. It holds a random grant in a masked dialog and writes only its public digest and expiry to SQL. In a second terminal, apply that generated SQL to your database. The raw grant expires after fifteen minutes. Never record it.

## Enroll your first NULL vault

Unlock your synthetic local vault. Open Settings, Cloud sync and devices, and choose Enroll this local vault. Enter your server origin, master password, recovery key and owner setup grant. Confirm server trust and connect. Choose Sync now and copy the public vault identifier.

## Join from another empty installation

On another empty NULL installation, choose Connect an existing cloud vault. Use the same server origin, public vault identifier and current master password. Do not enroll a second independent vault. Sessions clear on lock or exit, so sign in again when needed. Review conflicting versions carefully.

## Keep backups and stay on Free

Monitor Worker CPU and D1 usage. If free quotas are reached, keep your pending edits, wait and retry instead of upgrading. Export encrypted backups and verify restoration in a separate empty installation. Sync is not a backup. Follow the linked guide for exact commands and troubleshooting.

