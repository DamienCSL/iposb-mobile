# Mobile E2E — Customer order to delivery

Uses Flutter app in `D:\Demo Projects\Smart Routing Engine` against **Laravel** `D:\iposb source code\iposb-api`.

> See **LOCAL_SETUP.md** for the full local guide. This file is the short E2E checklist.

## Prerequisites

1. MySQL/MariaDB + iposb schema:
   ```powershell
   cd "D:\iposb source code\iposb-api"
   .\scripts\setup-local-db.ps1
   ```

2. Laravel API:
   ```powershell
   php artisan serve --host=127.0.0.1 --port=8000
   ```
   Confirm: http://127.0.0.1:8000/api/health

3. Flutter `.env` (run `.\scripts\setup-local.ps1` or set manually):
   ```env
   USE_DRIVER_API=true
   DRIVER_API_URL=http://127.0.0.1:8000/api
   DEMO_DRIVER_UID=demo-driver-kk
   DISPATCH_API_KEY=IPOSB_dispatch
   USE_FIREBASE=false
   ```

   Android emulator: keep `127.0.0.1` — app maps to `10.0.2.2` automatically.

## Demo accounts

| Role | Email | Password |
|------|-------|----------|
| Customer | customer@iposb.demo | customer123 |
| Driver | driver@iposb.demo | driver123 |
| Dispatcher | dispatcher@iposb.demo | dispatcher123 |

## Run the app

```powershell
cd "D:\Demo Projects\Smart Routing Engine"
flutter pub get
flutter run -d windows
```

## Flows

### A) Customer app path

1. Login as `customer@iposb.demo` / `customer123`
2. Create shipment
3. Track on My Shipments / public track by CN

### B) Ops / driver path (Demo desk)

1. Login as `driver@iposb.demo` / `driver123`
2. **Hub Tasks → Demo desk**
3. **Create demo CN** → **Assign to me**
4. Accept → scan until **POD** (photo required)
5. Customer track shows Delivered

### C) Automated seed

```powershell
cd "D:\iposb source code\iposb-api"
.\scripts\smoke-pilot.ps1
```

Then driver logs in and completes any assigned job.

## API surface (Laravel `/api`)

- Auth: `POST /auth/register|login`, `GET /auth/me`
- Customer: `POST|GET /customer/orders`, cancel preview/cancel
- Driver: jobs, accept/reject/scan/POD
- Dispatch: assign/unassign (header `X-Dispatch-Key`)
- Utils: `/branches`, `/status-map`, `/tracking/{cn}`
