# SMART SERVE

Home construction, renovation, repair and maintenance **service marketplace**
— Flutter (Android) app + Node.js backend for Microsoft Azure + Azure SQL database.

Three roles: **Customer/User**, **Service Provider**, **Administrator**.

![Splash](assets/branding/splash_preview.png)

---

## 1. What is inside

```
SmartServe/
├── lib/                     Flutter app (clean structure, Provider state management)
│   ├── config/              AppConfig (values come from --dart-define, no secrets)
│   ├── core/                theme (white + blue design system), API client
│   ├── models/              data models
│   ├── repositories/        all backend calls (UI never calls HTTP directly)
│   ├── providers/           AuthProvider (session, roles, admin session)
│   ├── services/            secure storage, biometrics, push, socket, location
│   ├── navigation/          routes + post-login routing
│   ├── widgets/             LoadingButton (global spinner button), cards, fields, dialogs...
│   ├── screens/             auth, customer, provider, admin, chat, ai_assistant, orders, wallet, payments, common
│   └── utils/               validators, formatters
├── backend/                 Node.js + Express REST API + Socket.IO chat
│   ├── src/routes/          auth, users, categories, providers, orders, chat, wallet, admin, files, misc
│   ├── src/services/        moderation, commission, email, storage (Blob), push (FCM), AI, notify, audit
│   ├── scripts/             db:init, create-admin, seed:demo
│   └── tests/               moderation + commission unit tests
├── database/                schema.sql (25+ tables) + seed.sql (21 services, settings, terms)
├── assets/                  logo, launcher icons, splash preview
├── tool/setup_android.dart  patches the Android project (permissions, minSdk, icons, Maps key)
├── setup.bat                one-click Windows setup for the Flutter part
├── run_config.example.json  app configuration template
└── docs/                    AZURE_SETUP.md, API.md, TESTING.md
```

### Changes requested in this version
| Request | How it works |
|---|---|
| **Email verification instead of phone OTP** | After Register (or on Login of an unverified account) the backend emails a **6-digit code** (SMTP). Verify screen has code input, **Resend** with 60-second countdown, 10-minute expiry, max 5 wrong attempts, clear error messages. Forgot Password also uses an emailed code. In demo mode (no SMTP) the code is printed in the backend console and shown on screen in a yellow DEMO box. |
| **Admin can add new services + provider top-up price** | Admin → *Services & Top-up Prices*: add / edit / hide / delete a service with **name, provider top-up price (PKR)**, icon, description, order. The price is the activation fee a provider pays from the wallet to receive orders in that service (valid for N days, default 30 — changeable in Settings). Price 0 = free service. |
| **Admin can make the app FREE for providers anytime** | Admin → *Free Mode, Commission & Settings* → **Make app FREE for providers** (optional end date). While ON: no activation fee and **no commission**; all providers get a notification and see a green "FREE" banner. Turn it OFF anytime. Requires admin password. |
| **Login page: Login button, Register button below it, Google sign-in** | One common page: email + password → **Login** button → **Register** button directly below (switches to the register form, which has **Register** + "Already have an account? Login" below it) → **Continue with Google**. |

### Main features
- Splash screen (logo, name, tagline, animation), white/blue professional theme, 3 visually distinct dashboards (customer = blue, provider = teal, admin = indigo).
- Common login/register → email verification → **Role Selection** (Continue as User / Continue as Provider). Roles are re-checked on the server.
- Provider registration: CNIC number (auto-formatted), CNIC front/back, **live selfie (camera only)**, profile picture, service, experience options, location (+GPS), description, provider terms. Status: Pending / Approved / Rejected / Suspended / Temporarily Blocked / Permanently Blocked. Only approved + active (or free-mode) providers can receive orders.
- Customer dashboard: search, categories, popular services, recommended / top-rated / nearby providers, recent orders, notifications, AI assistant. Filters: category, location, experience, rating, availability.
- Booking: requirements, up to 5 photos, address, date, time, Google Maps location. Statuses Pending → Accepted → In Progress → Completed (or Rejected / Cancelled). Provider sees exact location only after accepting.
- Real-time chat per order (opens after acceptance): text, images, timestamps, sent/delivered/read ticks, typing indicator, history, push for new messages.
- **Server-side contact-sharing moderation** (phone numbers, emails, WhatsApp, Instagram, Facebook, TikTok, Snapchat, Telegram, links, @handles, bypass tricks such as `0 3 0 0…`, `O3OO…`, "zero three…", "name at gmail dot com"). Blocked messages are never delivered, are logged, and repeated attempts auto-restrict chat + flag the account for the admin (limits configurable).
- AI Construction Assistant (customer + provider) via the backend only; built-in **demo estimator** (cement, bricks, tiles, paint, steel, kitchen/bathroom costs) when no AI key is set; history + clear chat.
- Push notifications (FCM) + in-app notification centre with live badge.
- Wallet: balance, total earnings, commission due, transactions, payments, top-up history. Commission = admin-set % (e.g. PKR 10,000 at 10% → 1,000 commission, 9,000 provider).
- Manual top-ups: provider picks a **live** receiving account (fetched from backend), uploads receipt + transaction ID → admin approves/rejects (reason required). Duplicate transaction IDs blocked, approve-once guaranteed by DB locks.
- **Payment Account Management** (admin): add/edit/activate/deactivate/delete/set default; EasyPaisa, JazzCash, SadaPay, NayaPay, Bank Transfer, Other; QR code; instructions; password re-confirmation; change history + audit log.
- Admin panel: live stats, provider verification (view CNIC/selfie), approve/reject/suspend/temp-block/perm-block/delete (with confirmation + password), users (suspend/block/review reports), complaints, orders, moderation logs, audit log, terms editor.
- Reviews only for completed orders (one per order), complaints with image + tracking.
- Fingerprint/Face unlock (local_auth) with password fallback; tokens in encrypted secure storage; no biometric data stored.
- **Every async button uses `LoadingButton`**: spinner inside the button, disabled while running, success/error message, re-enabled in `finally`. Lists use skeleton placeholders.

---

## 2. Requirements (Windows)
1. **Flutter SDK 3.29 or newer** (stable) — https://docs.flutter.dev/get-started/install/windows
2. **Android Studio** (for Android SDK + emulator). Run `flutter doctor` until Android shows ✓.
3. **Visual Studio Code** with the *Flutter* and *Dart* extensions.
4. **Node.js 20 LTS or newer** — https://nodejs.org
5. A **SQL Server database**: Azure SQL Database (free offer) *or* SQL Server Express on your laptop.

---

## 3. Quick start — step by step

### Step A — open the project
1. Extract `SmartServe.zip`.
2. Open VS Code → *File → Open Folder* → choose the extracted `SmartServe` folder.
3. Open the terminal: *Terminal → New Terminal*.

### Step B — database
**Option 1: Azure SQL Database (recommended, free offer)** — see `docs/AZURE_SETUP.md` §2. You get a server name like `smartserve-sql.database.windows.net`, a database `smartserve`, an admin user and password. Add your laptop IP to the server firewall.

**Option 2: SQL Server Express on Windows (offline)**
1. Install *SQL Server 2022 Express* (free) and *SQL Server Management Studio*.
2. In SSMS: Server properties → Security → **SQL Server and Windows Authentication mode**. Create a login (e.g. `smartserve` / strong password) and a database `smartserve`, map the login as `db_owner`.
3. *SQL Server Configuration Manager* → Network Configuration → **enable TCP/IP** → restart the service.
4. In `.env` use `DB_SERVER=localhost`, `DB_INSTANCE=SQLEXPRESS`, `DB_ENCRYPT=false`, `DB_TRUST_CERT=true`.

### Step C — backend
```bat
cd backend
copy .env.example .env
notepad .env            (fill DB_* values; keep DEMO_MODE=true for now)
npm install
npm run db:init         (creates all tables + 21 services + settings + terms)
npm run seed:demo       (optional demo accounts, see section 6)
npm run create-admin    (or create your own admin account)
npm start
```
Open http://localhost:3000/api/health — you should see `"database":"connected"`.

### Step D — Flutter app
In a **second** terminal in the `SmartServe` folder:
```bat
setup.bat
```
This runs `flutter create` for your Flutter version (Android only), patches the Android project (`tool/setup_android.dart`), runs `flutter pub get` and creates `run_config.json`.

Then start an emulator (or connect a phone with USB debugging) and run:
```bat
flutter run --dart-define-from-file=run_config.json
```
(Or press **F5** in VS Code — `.vscode/launch.json` already passes the config.)

- **Emulator**: `API_BASE_URL` = `http://10.0.2.2:3000` (default).
- **Real phone** on the same Wi-Fi: run `ipconfig`, use `http://<your-PC-IPv4>:3000`, and allow Node.js through Windows Firewall.
- **Azure**: `https://<your-app>.azurewebsites.net`.

---

## 4. Running without Azure / external credentials (demo mode)
With `DEMO_MODE=true` and empty keys the whole app still works end-to-end:
| Service missing | What happens |
|---|---|
| SMTP (email) | Verification/reset codes are printed in the backend console **and** shown in a yellow DEMO box on the app screen. |
| Azure Blob Storage | Images are saved in `backend/uploads/` (still private — served only through the authenticated `/api/files` route). |
| Firebase (FCM) | Push is logged in the console; in-app notifications + live socket notifications (shown as local notifications while the app is running) still work. |
| AI API | Built-in estimator answers (clearly labelled "Demo mode"). |
| Google Maps key | Map preview is replaced by GPS coordinates; "Open Google Maps directions" still works. |
| Google Sign-In | The Google button shows "not configured"; email login works. |

You **always** need a SQL Server database (Azure SQL free offer or SQL Server Express).

---

## 5. Configuring external services
All app values go in `run_config.json`; all secrets go in `backend/.env`. **No secret is stored in the Flutter code.**

### Email verification (SMTP)
Any SMTP provider works. Gmail example: enable 2-Step Verification → create an **App Password** → in `.env`:
`SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=587`, `SMTP_USER=you@gmail.com`, `SMTP_PASS=<app password>`, `MAIL_FROM="Smart Serve <you@gmail.com>"`.
(Azure Communication Services Email or SendGrid SMTP also work.)

### Google Sign-In
1. Google Cloud Console → create a project → *OAuth consent screen* (External, add your email as test user).
2. Create credentials → **OAuth client ID → Web application** → copy the client ID.
   Put it in `run_config.json` → `GOOGLE_SERVER_CLIENT_ID` **and** in `backend/.env` → `GOOGLE_CLIENT_ID`.
3. Create another **OAuth client ID → Android**: package `com.smartserve.smart_serve`, SHA-1 from:
   `cd android` → `gradlew signingReport` (use the *debug* SHA-1).

### Google Maps
Google Cloud → enable **Maps SDK for Android** → create an API key (restrict it to Android apps, package `com.smartserve.smart_serve` + SHA-1). Put it in `android/local.properties` as `MAPS_API_KEY=...` and set `"MAPS_ENABLED": "true"` in `run_config.json`.

### Firebase Cloud Messaging
1. Firebase console → add project → add **Android app** (`com.smartserve.smart_serve`).
2. From *Project settings → General → Your apps* copy: API key, App ID, Sender ID, Project ID → `run_config.json` (`FIREBASE_*`). (These are public client identifiers; the google-services.json file is not needed.)
3. *Project settings → Service accounts → Generate new private key* → save as `backend/firebase-service-account.json` and set `FIREBASE_SERVICE_ACCOUNT_PATH=./firebase-service-account.json` in `.env` (on Azure, paste the JSON into `FIREBASE_SERVICE_ACCOUNT_JSON`).

### AI assistant
Any OpenAI-compatible chat-completions endpoint (Azure OpenAI or OpenAI) — set `AI_PROVIDER`, `AI_API_URL`, `AI_API_KEY`, `AI_MODEL` in `.env`. Paid per use.

### Payment merchant APIs
EasyPaisa / JazzCash / SadaPay / NayaPay merchant APIs need a registered business and merchant approval, so this project uses the **secure manual verification flow** (receipt + transaction ID + admin approval). Receiving accounts are managed by the admin inside the app.

---

## 6. Demo accounts (`npm run seed:demo`)
| Role | Email | Password |
|---|---|---|
| Admin | admin@smartserve.demo | Admin@12345 |
| Customer | customer@smartserve.demo | Customer123 |
| Provider (approved Electrician, PKR 1,000 wallet) | provider@smartserve.demo | Provider123 |

**Admin login:** on the Login page **long-press the Smart Serve logo** → Admin Panel (separate login, separate token, not reachable from Role Selection).
Change or delete demo accounts before real use.

---

## 7. Useful commands
```bat
REM backend
cd backend && npm test          REM moderation + commission unit tests
cd backend && npm run dev       REM auto-restart on changes

REM flutter
flutter analyze
flutter test
flutter build apk --release --dart-define-from-file=run_config.json
```

## 8. Testing status (honest)
See `docs/TESTING.md`. In short: backend unit tests (43 chat-moderation cases + commission maths) were run and pass; all backend files pass `node --check`. The Flutter code and the SQL scripts were **written and reviewed but could not be compiled/executed in the build environment** (no Flutter SDK / SQL Server / internet there). Please run `flutter analyze` after `setup.bat` and report any message — fixes are usually one line.
