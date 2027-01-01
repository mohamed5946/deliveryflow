# DF Invite Generator (trial)

Owner-only companion app for DeliveryFlow invite codes. It shows the
current 6-digit code with a 5-minute countdown ring/bar and status
(active / used / expired), and can issue a fresh code (reset), copy,
or share it. Codes are issued and judged by the Worker — nothing is
generated on-device.

## Worker contract

| Call | Auth | Returns |
| --- | --- | --- |
| `GET /v1/invite/current` | `Authorization: Bearer <owner key>` | `{ok, status, code?, expiresAt?, createdAt?, ttlSeconds?}` |
| `POST /v1/invite/reset` | `Authorization: Bearer <owner key>` | same shape, fresh code |

`status` is one of `active`, `used`, `expired`, `none`.

The DeliveryFlow app redeems with `POST /v1/invite/redeem`
`{code, deviceId?}` → `{ok, status, expiresAt?, attemptsLeft?,
retryAfterSeconds?}` (see `lib/features/registration/invite_api.dart`
in the main app).

## Build (trial / staging only)

```bash
flutter build apk --release --target-platform android-arm64 \
  --dart-define=INVITE_API_BASE_URL=https://<your-worker>
```

- `INVITE_API_BASE_URL` — Worker base URL. Can also be typed in-app.
- `INVITE_OWNER_KEY` — optional. **Prefer in-app entry**: a dart-define
  value is embedded in the APK and extractable from it. A key typed
  in-app is encrypted with an AES-256-GCM key in the Android Keystore;
  only ciphertext is stored on the device.
- Release signing is currently the debug key (trial build). Give this
  app its own release keystore before any wider distribution, and
  never distribute it to drivers — it holds the owner key.

No real server URL or owner key exists in this repository.
