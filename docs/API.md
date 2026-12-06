# Smart Serve REST API (summary)

Base URL: `http(s)://<host>/api`. JSON bodies. Auth: `Authorization: Bearer <token>`.
User tokens and admin tokens are signed with **different secrets** and audiences; permissions are always checked on the server.
Sensitive admin actions also need header `X-Admin-Password`.

## Auth (`/auth`)
| Method | Path | Notes |
|---|---|---|
| POST | /register | fullName, email, phone, password, acceptTerms → token + sends email code |
| POST | /login | email, password → token (re-sends code if not verified) |
| POST | /google | idToken (Google) → token; links to existing email account (no duplicates) |
| POST | /send-code | resend verification code (60 s cooldown) |
| POST | /verify-email | code (6 digits, 10 min expiry, 5 attempts) |
| POST | /forgot-password, /reset-password | email code flow |
| GET | /me | profile + provider status + terms flags |
| POST | /accept-terms | audience customer/provider (stores version + time) |
| POST | /device-token, /logout | FCM token management |
| POST | /admin/login | separate admin login (rate limited, audited) |

## App
| Path | Purpose |
|---|---|
| GET /categories | active services + free-mode flag |
| GET /providers?categoryId&q&location&experience&minRating&available&sort&lat&lng | search (only eligible providers) |
| GET /providers/:id | public profile, services, reviews |
| POST /providers/register (multipart) | CNIC, docs, selfie, details |
| GET/PUT /providers/me | dashboard data / availability, location |
| POST /providers/me/activate-service | pay category top-up price from wallet (skipped in free mode) |
| GET/POST/PUT/DELETE /providers/me/services | provider's own prices |
| POST /orders (multipart) · GET /orders?role · GET /orders/:id | booking |
| POST /orders/:id/accept · reject · start · complete · cancel | status transitions (race-safe) |
| GET /chats · GET/POST /chats/:orderId/messages · POST /chats/:orderId/read | chat with moderation |
| POST /reviews · POST /complaints · GET /complaints/mine | feedback |
| GET /notifications · POST /notifications/:id/read · /read-all | notification centre |
| POST /ai/chat | AI assistant proxy (rate limited) |
| GET /wallet · GET /wallet/payment-accounts · POST /wallet/topups | wallet + live receiving accounts |
| GET /terms/:audience | current terms |
| GET /files/:folder/:name | private files with per-file permission checks |

## Admin (`/admin`, admin token)
stats · providers (list, detail with documents, status, delete*) · users (list, detail, status, review-report) ·
categories (CRUD incl. providerTopUpPrice) · settings (commission*, free-mode*, general) ·
payment-accounts (CRUD*, active*, default*, history) · topups (list, approve*, reject*) ·
complaints · orders · audit-logs · moderation-logs · terms

`*` = requires `X-Admin-Password`.

## Socket.IO (`/socket.io`, auth `{ token }`)
Client → `join_chat {orderId}`, `leave_chat`, `typing`, `delivered`.
Server → `message`, `status` (Delivered/Read ids), `typing`, `notification`.
Messages are always sent through REST so moderation can never be skipped.
