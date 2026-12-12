# MyPets MVP engineering backlog

The owner saves a pet care profile in Flutter and shares its link through
WhatsApp. A caregiver can open it in a browser without an account. Axum serves
the API and caregiver page. PostgreSQL stores the profiles and links.

## P0 · First end-to-end flow

| Order | Area | Task | Acceptance criterion |
| --- | --- | --- | --- |
| 1 | Flutter + Rust | [Define the minimum API contract](#minimum-api-contract). | Both clients have documented routes, examples, access rules, and errors. |
| 2 | Rust | Set up Axum, PostgreSQL, and migrations for users, pets, and share links. Enable sign-in with a demo account. | A fresh database initializes and the demo account can sign in. |
| 3 | Rust | Implement profile creation, listing, and detail for the owner. | A profile persists after a restart. Only its owner can read it through the authenticated API. |
| 4 | Flutter | Connect sign-in and integrate a remote provider behind `PetRepository`. Add the minimum form and My Pets list. | The owner can save and retrieve a profile. The form reports failed requests and prevents a double tap from submitting twice. |
| 5 | Rust | Generate and reuse a share link. | Only the owner can request the link. Concurrent requests return the same active link. |
| 6 | Rust + web | Serve the read-only profile on a mobile-friendly page. | A caregiver can open a valid link without a session. An unknown token displays a link-unavailable page. |
| 7 | Flutter | Connect `ShareIconButton` to the API and let the owner share or copy the URL. | A URL sent through WhatsApp opens the correct profile on another phone. |

## P0 · Prepare the pilot

| Order | Area | Task | Acceptance criterion |
| --- | --- | --- | --- |
| 8 | Rust + Flutter | Add profile editing and optional fields for routines, medication instructions, and an emergency contact. | Reopening the profile shows saved changes to shared fields. |
| 9 | Rust + Flutter | Preview the shared profile and let the owner include the emergency contact. | The contact is excluded by default. The preview matches the caregiver page. |
| 10 | Rust + Flutter | Let the owner revoke the link and generate a new one. | The revoked link shows the link-unavailable page and the new link opens the profile. |
| 11 | Rust + Flutter | Complete owner registration and connect it to the API. | A family can register, sign in, and retrieve its profiles without assistance from the team. |
| 12 | Rust + Flutter | [Deploy over HTTPS and test with two accounts and two phones](../backend/README.md#https-pilot-deployment). | Creation, opening from WhatsApp, editing, owner isolation, and link revocation work end to end. |

Task 12 status: the Wi-Fi pilot passed the two-account API and Flutter tests. A Samsung browser displayed the active profile, the revoked-link 404, and the replacement profile. A separate loopback test verified the TLS certificate, Swagger, and share-link revocation over HTTPS. The stable HTTPS deployment and WhatsApp delivery between two phones are pending.

Pilot with five families or caregivers. Observe whether caregivers find the
instructions during a real booking and whether owners share the profile again
the next time they arrange care. Photos, QR codes, PDF export, reminders,
history, and per-caregiver permissions follow the pilot.

## Minimum API contract

### Routes and authentication

Flutter configures its API origin per environment. Axum configures the public
origin for share URLs. In the pilot, both use HTTPS and can use the same host.
The running API
documents implemented routes in [Swagger UI](../backend/README.md#swagger-ui).

| Method and path | Access | Request | Success response |
| --- | --- | --- | --- |
| `POST /api/v1/auth/register` | No session | JSON with `email` and `password`. | `201` with the new owner's `id` and normalized `email`. |
| `POST /api/v1/auth/login` | No session | JSON with `email` and `password`. | `200` with `accessToken` and `expiresIn` in seconds. |
| `POST /api/v1/pets` | Signed-in owner | JSON with `name` and optional care fields. | `201` with the saved profile and `Location: /api/v1/pets/{id}`. |
| `GET /api/v1/pets` | Signed-in owner | No body. | `200` with `{"items":[]}` or the owner's profiles, newest first by creation time, with ID as the tie-breaker. |
| `GET /api/v1/pets/{id}` | Profile owner | No body. | `200` with the profile. |
| `PATCH /api/v1/pets/{id}` | Profile owner | JSON with fields to change. Use `null` to clear optional fields. | `200` with the updated profile. |
| `GET /api/v1/pets/{id}/share/preview` | Profile owner | Optional `includeEmergencyContact` query flag. | `200` with a preview that leaves the active link unchanged. |
| `POST /api/v1/pets/{id}/share` | Profile owner | Optional JSON `includeEmergencyContact` flag. | `200` with `{"url":"https://pets.example/s/<token>"}`, whether the link was created or reused. |
| `DELETE /api/v1/pets/{id}/share` | Profile owner | No body. | `204` once the pet has no active link. |
| `GET /s/{token}` | Anyone with an active link | No body. | `200` with read-only UTF-8 HTML. |

Owner routes accept `Authorization: Bearer <accessToken>`. The server gets the
owner's identity from the session. When the session expires, Flutter returns to
sign-in. The backend provisions the demo account for the first delivery.
JSON request bodies use `Content-Type: application/json`.

### Profile fields and creation example

| Field | Type | Rule |
| --- | --- | --- |
| `id` | UUID string | Generated by the server and returned to the owner. |
| `name` | String | Required. 1–80 Unicode characters after trimming leading and trailing whitespace. |
| `feedingInstructions` | String or null | Optional. Whitespace-only input becomes `null`. The limit is 1,000 Unicode characters after trimming. Internal line breaks are preserved. |

`routines` and `medicationInstructions` use the same rules as `feedingInstructions`.
`emergencyContact` is optional and accepts `null` or an object with a name (1–80
characters) and a phone number (1–40 characters). It is private by default.
The owner can include it in the active share link. Updates preserve omitted fields. Both write routes reject unknown fields. Flutter maps the response to
`OwnedPet`. The existing `Pet` model represents demo data with an integer ID,
a pet code, and fields outside this contract.

Example body for `POST /api/v1/pets`

```json
{
  "name": "Mia",
  "feedingInstructions": "One serving at 08:00 and another at 18:00."
}
```

Example `201 Created` response

```json
{
  "id": "a6378d9b-f508-4fbc-8298-a8b0fea74031",
  "name": "Mia",
  "feedingInstructions": "One serving at 08:00 and another at 18:00.",
  "routines": null,
  "medicationInstructions": null,
  "emergencyContact": null
}
```

### Share-link behavior

- The link uses a cryptographically random token with at least 128 bits of
  entropy. The token is independent of the UUID and demo pet code.
- Each profile has at most one active link. The backend enforces this rule
  atomically, including under concurrent requests.
- Each visit reads the saved profile and displays the name and any available feeding,
  routine, and medication instructions. The page escapes user-entered text when rendering HTML.
- Anyone who receives the link can use it, including forwarded recipients. The
  page uses `Cache-Control: no-store`, `Referrer-Policy: no-referrer`, and
  `X-Robots-Tag: noindex`. Access logs omit the token.
- Links have no expiration date. The owner can revoke an active link, which
  then returns `404`. The next share request generates a new token with the
  emergency contact hidden by default.

### Errors

Routes under `/api/v1` return an `error` object containing a stable `code` and
a readable `message`. Flutter can use codes for translation and `fields`
to identify invalid form controls.

| Status | Code | When returned |
| --- | --- | --- |
| `400` | `invalid_request` | Malformed JSON or an invalid ID format. |
| `401` | `unauthenticated` | Wrong credentials or a missing, invalid, or expired token. |
| `404` | `pet_not_found` | The profile does not exist or belongs to another owner. |
| `409` | `email_in_use` | The normalized email already belongs to an account. |
| `413` | `invalid_request` | The request body exceeds the endpoint's size limit. |
| `415` | `unsupported_media_type` | A JSON endpoint receives a different content type. |
| `422` | `validation_failed` | A well-formed body contains missing fields, unknown fields, incorrect types, or invalid values. |
| `500` | `internal_error` | Unexpected server failure. |

Example `422` response

```json
{
  "error": {
    "code": "validation_failed",
    "message": "Check the pet fields.",
    "fields": {"name": "required"}
  }
}
```

Profile field codes are `required`, `invalid_type`, `too_long`,
`invalid_value` (null character), and `unknown_field`. The caregiver
route returns HTML and status `404` when the token is unknown or revoked.
