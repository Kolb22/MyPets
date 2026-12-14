# MyPets homelab runbook

The Mac mini runs the ARM64 backend and PostgreSQL 17 in Colima. The existing
Cloudflare Tunnel sends `mypets.kevinleon.link` to Traefik's `web` entrypoint.
Traefik reaches backend port `8080` through `homelab_proxy`. PostgreSQL is on the
internal `data` network. Compose publishes no host ports and reuses the existing
`mypets-deploy_postgres_data` volume.

## Prepare the host

1. Start the ARM64 Colima profile and confirm the Docker CLI is using that
   context. Use Compose 2.24.4 or later. Check that Traefik uses the Docker
   provider and is attached to `homelab_proxy`. The router's access-log and
   tracing labels require Traefik 3.3 or later. [Traefik Docker labels](https://doc.traefik.io/traefik/v3.3/routing/providers/docker/)
2. In the existing Cloudflare Tunnel, point the hostname
   `mypets.kevinleon.link` at Traefik's HTTP origin on `web`. For a connector
   container on the proxy network with a service named `traefik`, the origin
   is `http://traefik:80`. Preserve the incoming Host header, or set the origin
   HTTP Host Header to `mypets.kevinleon.link` explicitly. Keep `web` reachable
   only by the existing connector and other intended local clients.
3. Checkout the release's Compose files on the Mac. From the repository root,
   create the local environment file once.

   ```sh
   umask 077
   cp backend/.env.example backend/.env
   chmod 600 backend/.env
   openssl rand -hex 32
   ```

   Put the generated password in `MYPETS_DB_PASSWORD` for a fresh database.
   For an existing volume, use the existing database role's password. Changing
   `POSTGRES_PASSWORD` in the environment alone does not change the role in an
   initialized PostgreSQL volume. The backend requires a URL-safe production
   password of at least 32 characters. Keep `MYPETS_PUBLIC_HOST` set to
   `mypets.kevinleon.link` so the API generates HTTPS caregiver links on that host.
4. If the GHCR package is private, sign in to `ghcr.io` using a GitHub account
   with read access to the package and a token scoped to `read:packages`.
   Pass the token via `docker login ghcr.io --username YOUR_GITHUB_USER --password-stdin`
   from a secure source. Keep registry credentials in the host's credential
   store. [GitHub Container registry authentication](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry#authenticating-to-the-container-registry)

## Deploy, update, and roll back

CI validates pull requests and relevant `develop` pushes. A push to
`main` runs the same checks on that commit before publishing `linux/arm64` to
`ghcr.io/kolb22/mypets-backend`. The release publishes `sha-<full-commit-sha>`
and moves the `production` tag. For controlled updates, set
`MYPETS_BACKEND_IMAGE` to the desired SHA tag or published image digest. The
host pulls the image on demand.

Run from the repository root after configuring the environment file.

```sh
sh backend/deploy-homelab.sh
curl -fsS -o /dev/null https://mypets.kevinleon.link/health/live
curl -fsS -o /dev/null https://mypets.kevinleon.link/health/ready
```

Build or run the Flutter client with
`--dart-define=MYPETS_API_URL=https://mypets.kevinleon.link`. Verify sign-in and
open a test caregiver link on a device outside the home network. The
[existing API smoke test](tests/smoke-pets.ps1) covers account isolation,
caregiver headers, and revocation with test accounts.

To roll back, set `MYPETS_BACKEND_IMAGE` to the previous image digest and rerun
the deploy command. Check database compatibility first. SQLx runs migrations
before the API begins serving. Rolling back the image does not reverse database
migrations. Keep a current database backup before any migration-bearing update.
For example, with the same Compose project running, use an access-restricted
backup directory and copy the dump to an independent disk or backup destination.

```sh
umask 077
docker compose --env-file backend/.env -f backend/compose.deploy.yaml \
  -f backend/compose.homelab.yaml exec -T db \
  pg_dump -U mypets -d mypets -Fc > "$HOME/mypets-$(date +%F).dump"
```

Test restoration into a separate database before relying on a dump. Keep the
Compose project name consistent across deploys and omit `--volumes` when
bringing the project down to retain the database volume.

## Edge and application security

- In Cloudflare, add a **Bypass cache** rule matching `mypets.kevinleon.link`
  with a path starting with `/s/` or `/api/`. This protects caregiver pages
  and authenticated responses, including auth endpoints. Ensure the bypass
  takes precedence over any conflicting cache-everything rule and
  exclude this hostname or these paths from Worker or proxy caching. Caregiver
  pages already send `Cache-Control: no-store` and `Referrer-Policy: no-referrer`.
  [Cloudflare Cache Rules](https://developers.cloudflare.com/cache/how-to/cache-rules/settings/)
- Keep URL paths and authorization headers out of proxy access logging,
  traces, and any Cloudflare log exports for this hostname. The MyPets Traefik
  router disables access logs and tracing because `/s/` paths carry access
  tokens. Check that global middleware, error reporting, and exported logs
  also omit them. [Traefik access logging](https://doc.traefik.io/traefik/observe/logs-and-access-logs/)
- Production mode disables Swagger at `/docs` and its subpaths and OpenAPI at
  `/openapi.json`. Use local Swagger for private troubleshooting. If you expose
  documentation through another route, apply authentication only to `/docs`,
  `/docs/` and its subpaths, and `/openapi.json`. Leave `/s/` outside that access
  policy so caregivers can use links without an account.
- The backend allows 30 registration attempts and 120 login attempts per
  minute across all callers, with at most 12 auth requests in flight and four
  concurrent Argon2id operations. A throttled request returns `429` with
  `Retry-After`. Application requests have a 10-second deadline. The origin
  does not read `X-Forwarded-For` or `CF-Connecting-IP` for rate limiting. The
  shared quota means heavy traffic can temporarily throttle legitimate users.
  If adding per-client limits, apply them at the Cloudflare edge using its
  observed client IP. Keep Traefik's insecure forwarded-header trust disabled.
- Production startup rejects demo credentials and loopback CORS. Accounts
  already provisioned in a reused database remain present. Rotate or remove
  any pilot demo accounts before exposing that database publicly.

## Health and capacity

`/health/live` returns `204` when the HTTP server can respond. `/health/ready`
returns `204` when PostgreSQL answers within one second and `503` otherwise.
Responses carry no diagnostic data. Docker probes readiness using the backend
binary. Both services restart after process or Docker daemon restarts, subject
to the `unless-stopped` policy. Start Colima after a Mac reboot if your existing
host startup configuration does not start it. An unhealthy probe alone does
not restart a container. If only PostgreSQL restarts, the backend stays alive
and the SQLx pool can establish fresh connections when the database returns.

Start with the Compose defaults of **2 CPUs and 256 MiB** for the backend and
**1 CPU and 512 MiB** for PostgreSQL. The SQLx pool allows five connections.
Docker logs rotate at 10 MB with up to three files per service. These are
initial limits for the 8 GB Mac mini. Measure under representative login,
registration, and caregiver traffic before changing them.

```sh
docker stats mypets-deploy-backend-1 mypets-deploy-db-1
docker compose --env-file backend/.env -f backend/compose.deploy.yaml \
  -f backend/compose.homelab.yaml ps
```

Watch memory use against the limits, CPU saturation, health status, and response
latency. Adjust the optional `MYPETS_*_CPUS` and `MYPETS_*_MEMORY` values in
`.env`, then rerun the deployment command.

## Deploy the latest release manually

On the Mac mini, use the manual updater with the deployment checkout at
`~/homelab/apps/mypets`. If the helper is installed outside the checkout, run:

```sh
sh ~/homelab/ops/mypets-deploy/update-homelab.sh
```

You can also run `sh backend/update-homelab.sh` from a checkout containing the
script. The updater fetches `main` and checks that the image tagged for that
exact commit matches GHCR's `production` digest. An unpublished or unpromoted
commit leaves the running deployment in place. Start Colima before deploying.

The checkout advances by fast-forward only. The updater makes a PostgreSQL
dump under `~/homelab/backups/mypets` before applying changes to the migration
files, and records the new image digest in `.env` after Compose reports healthy.
Check `~/homelab/ops/mypets-deploy/last-check` for the latest completed check.
