# Azure setup for SMART SERVE

> Prices and free amounts change. Always check the Azure pricing page / cost card before creating a resource.
> Not every Azure service is free — the table below says what may cost money.

## 0. Services used
| Purpose | Azure service | Cost notes |
|---|---|---|
| REST API + real-time chat | **Azure App Service** (Linux, Node 20) | **F1 Free** tier works for a demo but has limits (shared CPU quota, max **5 WebSocket connections**, no Always On). **B1 Basic** is recommended for a smooth demo — it is paid (uses your student credit). |
| Database | **Azure SQL Database – free offer** (serverless, General Purpose) | Free monthly allowance per database: 100,000 vCore-seconds + 32 GB data + 32 GB backup. Choose *"Auto-pause the database until next month"* so you are never charged. ⚠ Microsoft states the free offer is **not compatible with "Azure for Students Starter"** — use the normal **Azure for Students** subscription. |
| Private files (CNIC, selfies, receipts, chat images) | **Azure Blob Storage** (StorageV2, LRS, private container) | Pay-as-you-go; for a student project this is usually a few cents per month (covered by credit). |
| Push notifications | Firebase Cloud Messaging (Google, not Azure) | Free. |
| Email codes | Any SMTP (Gmail App Password) or Azure Communication Services Email | Gmail: free with limits. ACS Email: paid per email. |
| AI assistant (optional) | Azure OpenAI / OpenAI | Paid per token. Without a key the built-in demo estimator is used. |

Azure for Students gives **USD 100 credit for 12 months** (no credit card) plus free amounts of selected services.

---

## 1. Resource group
Azure Portal → *Resource groups* → **Create** → name `smartserve-rg`, region close to you (e.g. *UAE North*, *Central India* or *West Europe*).

## 2. Azure SQL Database (free offer)
1. Portal → **Azure SQL** → *SQL databases* → **Create**.
2. Look for the banner **"Want to try Azure SQL Database for free?" → Apply offer**.
3. Resource group `smartserve-rg`, database name `smartserve`.
4. Server → *Create new*: name e.g. `smartserve-sql-<yourname>`, authentication **SQL authentication**, set admin login + strong password.
5. *Behavior when free limit reached* → **Auto-pause the database until next month**.
6. *Networking*: Public endpoint, **Allow Azure services and resources to access this server = Yes**, **Add current client IP address = Yes**.
7. Create. Then put these in `backend/.env`:
   ```
   DB_SERVER=smartserve-sql-<yourname>.database.windows.net
   DB_NAME=smartserve
   DB_USER=<admin login>
   DB_PASSWORD=<password>
   DB_ENCRYPT=true
   ```
8. From the `backend` folder: `npm install` → `npm run db:init` → `npm run create-admin` (or `npm run seed:demo`).

Tip: serverless databases pause when idle; the first request after a pause can take ~30–60 s. The app will show "server took too long" once — just retry.

## 3. Blob Storage (private files)
1. Portal → **Storage accounts** → Create → name `smartservefiles<random>`, *Standard*, *LRS*.
2. Advanced tab: **Allow enabling anonymous access on individual containers = Disabled**.
3. After creation: *Security + networking → Access keys* → copy **Connection string**.
4. `.env`:
   ```
   AZURE_STORAGE_CONNECTION_STRING=<connection string>
   AZURE_STORAGE_CONTAINER=smartserve-private
   ```
   The backend creates the private container on start. Files are only served through `/api/files/...` after a permission check (CNIC/selfie = admin only).

## 4. App Service (backend hosting)
1. Portal → **App Services** → Create → *Web App*.
   - Name `smartserve-api-<yourname>` → URL `https://smartserve-api-<yourname>.azurewebsites.net`
   - Publish: **Code**, Runtime: **Node 20 LTS**, OS: **Linux**, region same as DB.
   - Pricing plan: F1 (free, limited) or B1 (recommended, paid).
2. After creation → *Settings → Configuration*:
   - **General settings → Web sockets = On** (needed for live chat), **Startup command** `npm start`.
   - **Application settings**: add every key from `.env` (`DEMO_MODE=false`, `JWT_SECRET`, `ADMIN_JWT_SECRET`, `DB_*`, `AZURE_STORAGE_*`, `SMTP_*`, `GOOGLE_CLIENT_ID`, `FIREBASE_SERVICE_ACCOUNT_JSON`, `AI_*`). Do not add `PORT` (Azure sets it).
3. Deploy the `backend` folder:
   - **VS Code**: install the *Azure App Service* extension → sign in → right-click the `backend` folder → *Deploy to Web App…* → choose your app. (Accept "build on deploy" so `npm install` runs on Azure.)
   - or ZIP deploy: zip the *contents* of `backend` (without `node_modules`, `.env`, `uploads`) and use *Deployment Center*.
4. Test `https://<app>.azurewebsites.net/api/health` → `"database":"connected"`.
5. Put the URL in `run_config.json` → `API_BASE_URL` and rebuild the app.

## 5. Security checklist before a real launch
- `DEMO_MODE=false` (codes are no longer returned to the app; secrets are required).
- Long random `JWT_SECRET` and `ADMIN_JWT_SECRET` (`node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"`).
- Delete/rename demo accounts and the DEMO payment account.
- Restrict the Google Maps key to your Android package + SHA-1.
- Keep the SQL firewall limited to Azure services and your own IP.
- Use HTTPS only (App Service provides it). The `usesCleartextTraffic` flag added by `setup_android.dart` exists only for local `http://` development and can be removed for release.
