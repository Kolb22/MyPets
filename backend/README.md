# MyPets backend

The backend uses Axum and PostgreSQL. See the
[MVP backlog and API contract](../openwiki/mvp-backlog.md).

The domain defines accounts, sessions, and pet profiles. The application layer
owns login and profile use cases and declares their ports. Infrastructure
implements persistence and cryptography. The HTTP layer maps requests and
responses. The entry point wires the layers together, applies migrations, and
starts the server.

## Local startup with Docker Desktop

With Docker Desktop running, execute the following from this directory in
PowerShell.

```powershell
$env:DEMO_EMAIL = 'dueno@example.test'
$env:DEMO_PASSWORD = 'prueba-local-mypets'
docker compose up --build -d
docker compose logs backend
```

Compose waits for PostgreSQL and the backend applies migrations at startup.
The API is published at `http://127.0.0.1:8080`. PostgreSQL is reachable inside
the Compose network and persists data in the `postgres_data` volume.

Compose enables CORS for HTTP loopback origins so the local Flutter web app
can call the API from its development port. Set `MYPETS_ALLOW_LOOPBACK_WEB=false`
to disable it. The standalone backend enables it only with
`ALLOW_LOOPBACK_WEB=true`.

Providing both demo variables creates the account at startup. If the email
already exists, its password is preserved. The service hashes passwords with
Argon2id. Login returns an opaque token that expires in one hour. PostgreSQL
stores the token's SHA-256 digest. Invalid credentials return
`401 unauthenticated`.

Use `docker compose down` to stop the services and retain the database volume.

## Swagger UI

Open [Swagger UI](http://127.0.0.1:8080/docs). The running server exposes
the specification at [OpenAPI JSON](http://127.0.0.1:8080/openapi.json).

1. Run `POST /api/v1/auth/login` with the demo credentials.
2. Copy the response's `accessToken` into **Authorize**.
3. Use **Try it out** on the pet endpoints, including share-link creation.

The backend bundles the JavaScript and styles for Swagger UI.

## Owner registration

Call `POST /api/v1/auth/register` with a JSON body containing `email` and
`password`. A successful request returns `201` with the owner's ID and
normalized email. The password must contain at least 12 characters. A
registered email returns `409 email_in_use`. Sign in through
`POST /api/v1/auth/login` to start a session.

## Owner profiles

Use the token from sign-in as `Authorization: Bearer <accessToken>`.

```powershell
$base = 'http://127.0.0.1:8080'
$loginBody = @{ email = $env:DEMO_EMAIL; password = $env:DEMO_PASSWORD } | ConvertTo-Json
$login = Invoke-RestMethod -Method Post -Uri "$base/api/v1/auth/login" -ContentType 'application/json' -Body $loginBody
$headers = @{ Authorization = "Bearer $($login.accessToken)" }
$petBody = @{ name = 'Mia'; feedingInstructions = 'One serving at 08:00.' } | ConvertTo-Json
$pet = Invoke-RestMethod -Method Post -Uri "$base/api/v1/pets" -Headers $headers -ContentType 'application/json' -Body $petBody
Invoke-RestMethod -Uri "$base/api/v1/pets" -Headers $headers
Invoke-RestMethod -Uri "$base/api/v1/pets/$($pet.id)" -Headers $headers
```

The [smoke test](tests/smoke-pets.ps1) checks the contract and ownership with two
accounts. It creates two profiles in the first account. To seed a second account
in a test database, set the demo variables to the new credentials and run
`docker compose up -d backend` again. The first account remains in the volume.

## Edit an owned pet profile

Use `PATCH /api/v1/pets/{id}` with the owner's bearer token and a JSON body
containing the fields to change. Omitting a field preserves its current value.
Set an optional field to `null` to clear it. The API returns the updated profile.

```json
{
  "routines": "Evening walk",
  "medicationInstructions": null,
  "emergencyContact": {"name": "Care coordinator", "phone": "555-0100"}
}
```

Active caregiver links show the latest feeding, routine, and medication
instructions when reloaded. The emergency contact is private by default.

## Share links

`GET /api/v1/pets/{id}/share/preview` shows the active link's current content
to the signed-in owner. Use `?includeEmergencyContact=true` or `false` to
preview a different choice. The preview does not change the link.

`POST /api/v1/pets/{id}/share` takes the owner's bearer token and returns
`200` with `{"url":"https://pets.example/s/<token>"}`. Optionally send
`{"includeEmergencyContact":true}` or `false` to update what anyone with the
active link can see. An empty request preserves an existing setting. New links
default to hiding the contact. Changing the setting preserves the active URL.
Open the returned URL in a browser to view the pet name and available feeding,
routine, and medication instructions. The caregiver page at `GET /s/{token}` requires no session.
Unknown or revoked links return an HTML page with status `404`.

Compose uses the published loopback port for the URL by default. Set
`MYPETS_PUBLIC_BASE_URL` to the origin a recipient will use when the API runs
behind a proxy or on a different host. For a standalone backend binary, the
equivalent variable is `PUBLIC_BASE_URL`.

To revoke access, call `DELETE /api/v1/pets/{id}/share` with the owner's bearer
token. It returns `204` whether the link was just revoked or the pet already had
no active link. The old URL returns `404`. A subsequent POST creates a different
URL with the emergency contact hidden by default.

## API port forwarding

Compose publishes `127.0.0.1:8080` to port 8080 in the container. To pick a
different host port and confirm the mapping, run the following from this directory.

```powershell
$env:MYPETS_PORT = '18080'
docker compose up -d backend
docker compose port backend 8080
```

For an Android device connected over USB or an emulator, run
`adb reverse tcp:8080 tcp:18080`. This maps port 8080 on Android to port
18080 on the host, so Flutter uses `http://127.0.0.1:8080` on Android. When
Compose uses the default host port, use `adb reverse tcp:8080 tcp:8080`.
[Android port forwarding guide](https://developer.android.com/develop/ui/views/layout/webapps/access-local-server)

To connect from another machine on a development network, set
`MYPETS_BIND_IP` to the host's local address before recreating the backend.
The host URL is `http://<host-address>:<MYPETS_PORT>`.

## HTTPS pilot deployment

For the existing Colima, Traefik, and Cloudflare Tunnel setup, use the
[homelab runbook](HOMELAB.md).

Use [compose.deploy.yaml](compose.deploy.yaml) on the Docker host with an HTTPS
reverse proxy. The deployment has its own persistent database and omits demo
accounts. Connect the proxy to the Compose `edge` network and forward requests
to `http://backend:8080`. PostgreSQL is on a separate internal network.
Preserve the HTTP path, disable caching for `/s/*`, and omit full share URLs
from proxy access logs.

For a named Cloudflare Tunnel, configure the public hostname in Cloudflare to
route to `http://backend:8080`. In an ignored `backend/.env` file on the deployment
host, set `MYPETS_PUBLIC_HOST` to that hostname, `MYPETS_DB_PASSWORD` to a
random URL-safe password (for example, 64 hexadecimal characters), and
`MYPETS_TUNNEL_TOKEN` to the connector token. Keep the file outside source
control. Then run these commands from the repository root.

```powershell
docker compose --env-file backend/.env -f backend/compose.deploy.yaml --profile tunnel up -d --build
docker compose --env-file backend/.env -f backend/compose.deploy.yaml --profile tunnel ps
curl.exe --fail --silent --show-error --location https://pets.example.com/docs/
```

Substitute the configured hostname for `pets.example.com`. Swagger is available
at `/docs/`. A separately managed proxy can serve the same deployment by
starting only the `backend` service and attaching the proxy to the edge network.
Build the Android pilot from the repository root with the same HTTPS origin.

```powershell
flutter build apk --debug --dart-define=MYPETS_API_URL=https://pets.example.com
```

### Local Wi-Fi pilot

Use this mode for a test on a trusted local network. In an ignored
`backend/.env.pilot` file, set `MYPETS_PUBLIC_HOST`
to the host's Wi-Fi IP and `MYPETS_DB_PASSWORD` to a random URL-safe password.
The optional `MYPETS_LAN_PORT` defaults to `18080`. Run from the repository root.

```powershell
docker compose --env-file backend/.env.pilot -p mypets-pilot -f backend/compose.deploy.yaml -f backend/compose.lan.yaml up -d --build backend
flutter build apk --debug --dart-define=MYPETS_API_URL=http://192.168.68.110:18080
```

In Android Studio, select the **MyPets LAN** run configuration to build on a connected phone with this origin.

The LAN override uses HTTP and publishes the API on the selected IP only.
Both devices need access to that address over Wi-Fi. Use the same IP and port
for Flutter and Swagger at `/docs/`. Share links use the LAN address by default.
If the phones can resolve a DNS name to the same LAN address, set
`MYPETS_PUBLIC_BASE_URL` to that HTTP origin in `backend/.env.pilot` and recreate
the backend. This setting changes the URLs returned for sharing. If the
IP changes, update the URL in the build command and the Android debug
network-security allowlist. Use the HTTPS configuration above for a public
deployment.

### Two-phone acceptance test

Use two phones with WhatsApp and two newly registered owner accounts. Use
fictional care instructions and emergency contact details.

1. On phone A, sign in with account A, create a profile, and open it from My Pets.
   Add a feeding instruction, a routine, and an emergency contact.
2. On phone B, sign in with account B and confirm My Pets does not contain
   account A's profile.
3. On phone A, open the shared profile preview and leave the emergency contact
   disabled. Use **Share via apps** to send the link through WhatsApp to phone B.
   On phone B, open the message link in a browser and check that the profile and
   care instructions are visible without signing in. Check that the emergency
   contact is hidden.
4. Edit the feeding instruction on phone A. Reload the browser page on phone B
   and check that the new instruction is visible.
5. Revoke the link on phone A. Reopen the original WhatsApp message link on
   phone B and confirm that the browser shows the link-unavailable page. The
   endpoint should return HTTP 404.
6. Generate a new link on phone A and send it through WhatsApp. Confirm that
   phone B can open the replacement and that the original still returns 404.

Run [smoke-pets.ps1](tests/smoke-pets.ps1) against the deployed HTTPS origin with the
two accounts to verify API-level ownership and revocation as well.
