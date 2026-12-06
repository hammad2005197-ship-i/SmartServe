# Testing status

This file states exactly what was and was not verified while building the project.

## Verified in the build environment
| Check | Result |
|---|---|
| `node --check` on every backend source/script file | ✅ passes (no syntax errors) |
| `npm test` — chat moderation: 25 must-block cases (phones in many formats, spelled digits, `O3OO…`, emails incl. "at/dot" tricks, wa.me, instagram/facebook/tiktok/t.me links, @handles, "whats app") + 13 must-allow cases (prices, sizes, times, order numbers, Urdu/English chat) | ✅ 38/38 pass |
| `npm test` — commission maths (10% of PKR 10,000 = 1,000 / 9,000, decimals, free mode = 0, invalid input, free-mode expiry) | ✅ 5/5 pass |
| AI demo estimator answers for the four example questions | ✅ produced sensible step-by-step estimates |
| All Flutter relative imports resolve; no symbol used without its import (static script check) | ✅ |
| Logo / launcher icons / splash preview rendered | ✅ |

## NOT verified (no Flutter SDK, SQL Server, Android emulator or internet in the build environment)
- `flutter pub get`, `flutter analyze`, `flutter test`, building/running the APK.
- Running `database/schema.sql` on SQL Server / Azure SQL.
- Starting the backend with real `node_modules` and hitting the endpoints.
- Google Sign-In, Google Maps, Firebase push, SMTP email, Azure Blob, AI API (all need your credentials).
- UI flows on a device: navigation, role selection, provider registration, booking, chat, wallet, admin screens, loading-button behaviour on every screen.

## Recommended test run on your laptop
1. `cd backend && npm install && npm test`
2. `npm run db:init && npm run seed:demo && npm start` → open `/api/health`.
3. `setup.bat` → `flutter analyze` → `flutter test` (includes a LoadingButton double-tap test).
4. `flutter run --dart-define-from-file=run_config.json` and walk through:
   - Register → code (DEMO box) → Role selection → Continue as User → book the demo provider.
   - Log in as provider (different phone/emulator or log out) → accept → chat (try sending `0300 1234567` — it must be blocked) → start → complete.
   - Customer: review the order, file a complaint.
   - Provider: Wallet → Add funds → submit receipt.
   - Admin (long-press logo): approve the top-up, add a new service with a top-up price, toggle Free Mode, change commission, edit payment accounts, verify the provider top-up screen shows the change immediately.
