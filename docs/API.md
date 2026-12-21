# Backend API the app expects

The base URL is set with `--dart-define=API_BASE_URL=https://api.example.com`. All bodies are JSON unless noted, all times are UTC ISO-8601, and all calls except `/auth/login` and `/auth/refresh` need `Authorization: Bearer <accessToken>`.

Errors: use the right HTTP status (400/422 validation, 401 bad or expired token, 403 not your order, 404, 409 conflict, 5xx) and the body `{"message": "human readable"}`.

## Auth
| Method | Path | Body | Returns |
|---|---|---|---|
| POST | `/auth/login` | `{email, password}` | `AuthSession` |
| POST | `/auth/refresh` | `{refreshToken}` | `AuthSession` (with a new refresh token) |
| POST | `/auth/logout` | `{refreshToken}` | 204 |

`AuthSession`:
```json
{ "user": {"id":"u1","name":"Alex Ray","email":"driver@3pl.com","role":"driver","phone":"+1555..."},
  "accessToken":"...", "refreshToken":"...", "expiresAt":"2026-12-20T10:00:00Z" }
```

## Orders
| Method | Path | Body | Returns |
|---|---|---|---|
| GET | `/driver/orders?from=&to=&cursor=&limit=` | none | `{orders: [Order], nextCursor: string or null}` |
| POST | `/orders/{id}/status` | `{status: "in_progress"}` | `Order` |
| POST | `/orders/{id}/proof` | multipart, field `photo` (JPEG) | `Order` (status delivered, `proofUrl` set) |
| POST | `/orders/{id}/fail` | `{reason}` | `Order` |
| POST | `/orders/{id}/postpone` | `{scheduledAt}` | `Order` |
| POST | `/orders/{id}/location` | `{lat?, lng?, zone?, street?, building?, unit?}` | `Order` (`dropoff.place.precision` is `by_driver`) |
| POST | `/orders/{id}/parse` | `{text}` | `{zone, street, building, unit, area, confidence}` (preview only, nothing saved) |
| GET | `/driver/reports/daily?date=YYYY-MM-DD` | none | `{report: string}` |
| POST | `/driver/location` | `{lat, lng, accuracy, at}` | 204. Sent at most once a minute while on duty |
| POST | `/driver/devices` | `{token, platform}` | 204. FCM push token |
| POST | `/app/errors` | `{message, stack, platform, at}` | 204. Auth is optional; rate-limit this endpoint |

The `/orders/{id}/proof` multipart request may also carry the optional text fields `receivedBy` and `otp`. If an order needs an OTP, check it on the server and return 422 when it's wrong.

**Push:** when an order is assigned, changed or cancelled, send an FCM data message (for example `{"type":"orders_changed"}`) to the driver's registered tokens. The app then refreshes its list.

`Order`:
```json
{ "id":"ORD-001",
  "recipient": {"name":"John Doe","phone":"+15550000001"},
  "dropoff": {"address":"123 Maple Street","city":"Springfield","zip":"12345",
              "location":{"lat":39.78,"lng":-89.65},
              "window":{"start":"2026-12-19T10:00:00Z","end":"2026-12-19T12:00:00Z","label":null},
              "place":{"zone":55,"street":null,"building":12,"unit":null,"area":"Al Sadd",
                       "precision":"by_staff","isCustomer":true}},
  "pickup":  {"address":"100 Main St","city":"Springfield","zip":"12345","location":null,
              "window":{"start":"2026-12-19T08:00:00Z","end":"2026-12-19T09:00:00Z"},
              "place":{"zone":38,"street":850,"building":12,"unit":null,"area":"Al Sadd",
                       "precision":null,"isCustomer":false},
              "store":{"name":"Main Store","officePhone":"+97444123456"}},
  "status":"pending",
  "items":[{"name":"Large Box","quantity":1}],
  "completedAt":null, "failureReason":null, "proofUrl":null,
  "updatedAt":"2026-12-19T07:00:00Z" }
```
`dropoff.place`, `pickup.place` and `pickup.store` are additive and optional: `address` stays the flattened text, and older app builds ignore the new fields. `place` holds the structured parts (`zone`, `street`, `building`, `unit`, `area`; each `null` when blank). `precision` is the order's pin accuracy (`exact`, `by_staff`, `by_driver`, `zone_center`, `ai_estimate`, `by_customer` or `null`) and is only set on a customer `dropoff.place`. `isCustomer` is false when that end of the trip is not the customer's address (a return to the client, a hub). `store.name` is the pickup label and `store.officePhone` the seller's office number in E.164, or `null`.

On a `collect_from_customer` leg, `pickup.store.name` is the customer's name (not a merchant) and `pickup.place.isCustomer` is true, with `precision` on `pickup.place`; apps should key display off `place.isCustomer`, not the dropoff/pickup slot.

`status` is one of: `pending`, `in_progress`, `delivered`, `failed`, `postponed`.

**`POST /orders/{id}/location`** (Edit Loc): the driver corrects the customer's drop-off pin and address.
- Body, all optional: `lat` and `lng` (together; -90..90 and -180..180), `zone`, `street`, `building` (whole numbers, 0 or more; strings like `"74"` are accepted) and `unit` (text, up to 10 characters).
- Send `lat` and `lng`, or at least one of `zone`, `street`, `building`; otherwise 422. `unit` alone is not enough.
- The server writes the given fields to the order and sets the order's pin accuracy to `by_driver`, so the returned `dropoff.place.precision` is `by_driver`. Fields not sent are left as they are. It also records a "Location Updated" entry in the order's history.
- `unit` is saved on the order's customer address row; if the order has none, `unit` is accepted and ignored.
- Rules: 403 if the order is not the driver's; 409 if it is delivered, failed or cancelled, or if this stop is not the customer's address (a return to the client or a collection); 422 for a bad value. Sending the same body again returns 200 with the same order and adds no second history entry.

**`POST /orders/{id}/parse`** (AI address parse): reads free text such as `"building 43 zone 74"` and returns the address parts so the driver can review them.
- Body: `{ "text": "<address text>" }`.
- 200: `{ "zone": "74", "street": null, "building": "43", "unit": null, "area": null, "confidence": 0.8 }`. Each part is a string, or `null` when the parser found nothing. `confidence` is 0 to 1.
- Preview only: nothing is written to the order. The app shows the parts, and the driver confirms by sending them to `POST /orders/{id}/location`.
- Rules: 403 if the order is not the driver's; 422 if `text` is missing or blank; 429 after 10 parses in one minute for the same driver; 503 `{message}` if the parser fails or is unavailable (the app falls back to manual entry).

## Server rules (must have)
The app can be bypassed, so the server must enforce these itself (gap A16):
1. **Ownership:** a driver can only read or change orders assigned to them. Take the driver ID from the token, never from the request. Return 403 otherwise.
2. **Allowed status changes only:** pending → in_progress → delivered or failed; pending, in_progress or postponed → postponed; postponed → in_progress. Anything else returns 409. Delivered and failed are final for drivers.
3. **Delivered only through `/proof`** with a real image (check type and size, for example at most 10 MB). `/status` must not accept `delivered` or `failed`.
4. **Failure needs a reason:** non-empty, at most 1,000 characters.
5. **Postpone:** `scheduledAt` in the future and within, say, 60 days.
6. **Retries are safe:** the app may resend a change after a timeout. Sending the same final state twice must succeed or return the current order, never create duplicates.
7. **Tokens:** short-lived access tokens (for example 15 minutes) and refresh tokens that rotate and are revoked on logout. Store password hashes with bcrypt or argon2, and rate-limit `/auth/login`.
8. **Database access only on the server,** using parameterised queries or an ORM, never string-built SQL. Keep database credentials and AI keys in server environment variables, never in the app.
9. **HTTPS only.**
10. **Uploads:** store photos in object storage and return a URL (signed, or behind auth). Remove EXIF location data if privacy requires it.
