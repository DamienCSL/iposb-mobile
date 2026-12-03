# IPOSB Mobile — Local testing (iposb-api)

Flutter app: `D:\Demo Projects\Smart Routing Engine`  
Backend: Laravel `D:\iposb source code\iposb-api`

## Quick start

### 1. Start database + API

```powershell
cd "D:\iposb source code\iposb-api"
.\scripts\setup-local-db.ps1
php artisan serve --host=127.0.0.1 --port=8000
```

Verify: http://127.0.0.1:8000/api/health → `"ok": true`

Optional — seed a full driver job:

```powershell
.\scripts\smoke-pilot.ps1
```

### 2. Configure Flutter

```powershell
cd "D:\Demo Projects\Smart Routing Engine"
.\scripts\setup-local.ps1
```

This sets `.env` → `DRIVER_API_URL=http://127.0.0.1:8000/api` and runs `flutter pub get`.

### 3. Run the all-in-one app (recommended for testing)

One APK / one process covers **every role** (customer, courier, dispatcher, drop point, hub, …).

```powershell
.\scripts\run-dev.ps1 -Device windows
# or phone / emulator:
.\scripts\run-dev.ps1
```

Equivalent: `flutter run --flavor dev`

On the login screen:
- Tap a **test account** → signs in immediately
- Or **Open Test Lab** → switch roles without reinstalling

Phone APK (all modules):

```powershell
.\scripts\build-dev-apk.ps1
# → dist\iposb-dev.apk
```

**Important:** After changing `.env`, stop the app and run again (hot reload does not reload `.env`).

## API URL by device

| Where you run the app | `.env` setting |
|----------------------|----------------|
| Windows / macOS desktop | `DRIVER_API_URL=http://127.0.0.1:8000/api` |
| iOS simulator | same as desktop |
| Android emulator | same — app auto-maps `127.0.0.1` → `10.0.2.2` |
| Physical phone (Wi-Fi) | `DRIVER_API_URL=http://YOUR_PC_LAN_IP:8000/api` |

For a **physical phone**:

1. Find PC IP: `ipconfig` (e.g. `192.168.1.50`)
2. In `.env`:
   ```env
   DRIVER_API_URL=http://192.168.1.50:8000/api
   ```
3. Start API listening on all interfaces:
   ```powershell
   php artisan serve --host=0.0.0.0 --port=8000
   ```
4. Allow Windows Firewall for port 8000

## Demo accounts (all in the same app)

| Role | Email / username | Password |
|------|------------------|----------|
| Customer | customer@iposb.demo | customer123 |
| Courier | driver@iposb.demo | driver123 |
| Dispatcher / station | dispatcher@iposb.demo | dispatcher123 |
| Drop point | droppoint@iposb.demo | droppoint123 |
| Hub manager | hubmgr01 | admin123 |
| Admin (any hub) | admin | admin123 |

Profile → **Switch role (Test Lab)** to hop between them mid-session.

Dispatch key (demo desk): `IPOSB_dispatch` (in `.env`)

## Test flows

### Customer
1. Login as customer
2. Create shipment
3. Track order (public tracking by CN)

### Driver
1. Login as driver
2. **Hub Tasks → Demo desk** → Create demo CN → Assign to me
3. Accept job → scan SOP chain → POD with photo

Or use a CN from `smoke-pilot.ps1` if already assigned.

### Dispatcher
Login as dispatcher — assign drivers, view jobs (dispatch screens).

## Troubleshooting

| Problem | Fix |
|---------|-----|
| Login fails / network error | Check `/api/health`; confirm `.env` URL |
| Android emulator cannot connect | Use `127.0.0.1` in `.env` (auto → `10.0.2.2`) |
| Physical phone cannot connect | Set `DRIVER_API_URL` to PC LAN IP + `serve --host=0.0.0.0` |
| HTTP blocked on Android | Debug build allows cleartext (`android/app/src/debug/`) |
| Still hits production | `.env` must not be `https://iposbdemo.online` |
| No jobs for driver | Run smoke-pilot or create+assign via Demo desk |

## Production

Before deploy, point `.env` to your live API:

```env
DRIVER_API_URL=https://your-domain.com/api
```

Use HTTPS in production (no cleartext).
