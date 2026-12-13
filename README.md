# MyPets

MyPets is a Flutter app for managing pet care profiles. The Rust API stores
profiles in PostgreSQL and serves interactive API documentation.

## Run locally

Start Docker Desktop and follow the [backend setup](backend/README.md) to
start the API. You can also provision a demo account. Open
[Swagger UI](http://127.0.0.1:8080/docs) to try the API.

For Android, connect a device or start an emulator and run these commands
from the repository root.

```powershell
adb reverse tcp:8080 tcp:8080
flutter pub get
flutter run --dart-define=MYPETS_API_URL=http://127.0.0.1:8080
```

For Chrome, run `flutter run -d chrome`. Compose allows the local Flutter
development origin, including the port Flutter chooses automatically.

Choose **Register** to create an owner account, then sign in and choose **Add pet** in **My Pets**. Use the
share icon beside a pet to copy the link or open the device's share sheet and
choose WhatsApp. The link uses the backend's configured public origin. Set
[`MYPETS_PUBLIC_BASE_URL`](backend/README.md#share-links) to an address the
recipient can reach when testing between devices.

If Compose
publishes a different host port, change the second port in `adb reverse`.
Set `MYPETS_API_URL` at build or run time to select a different API origin.

## Tests

Run `flutter test` for the owner-flow widget test with a fake API. To run the
same flow through a live backend, start a fresh test instance on a forwarded port.
The live test registers its own account and creates a pet profile.

```powershell
flutter test --dart-define=MYPETS_LIVE_TEST=true --dart-define=MYPETS_API_URL=http://127.0.0.1:18080
```

## Homelab deployment

Follow the [homelab runbook](backend/HOMELAB.md) to publish and deploy the ARM64
backend through the existing Traefik and Cloudflare Tunnel.

See the [OpenWiki quickstart](openwiki/quickstart.md) and
[MVP backlog](openwiki/mvp-backlog.md) for project context.
