# FINAL PROJECT AUDIT — NEXUS SMART HOME AI

**Audit Date**: 2026-12-08  
**Branch**: `recovery-repair` (branched from unmodified baseline snapshot on `main`)  
**Scope**: Full-stack audit of Flutter mobile application (`lib/`, `test/`, `integration_test/`, `android/`), Node.js + Express backend (`server/src/`, `server/tests/`), SQL migrations (`001`–`004`), AURA AI & Iraqi dialect NLP, MQTT & hardware pairing security, and ESP32 PlatformIO firmware (`hardware/esp32/`).

---

## 1. Architecture Overview (Preserved)

The existing layered NEXUS architecture was fully preserved without rebuilding or deleting modules:

| Layer | Location | Technology | Status |
|---|---|---|---|
| Mobile Client | `lib/` (72 Dart files) | Flutter 3.44.2, Dart 3.12.2, Riverpod, Dark Glassmorphism, Arabic RTL + English LTR | Audited & Repaired |
| Local Persistence | `lib/core/database/`, `lib/repositories/` | SQLite (`sqflite` v1, 15 tables, FK cascades, indexes, seed data) | Verified |
| Simulation & Weather | `lib/simulation/` | `SimulationEngine` (physics, automations, scenes, schedules) + `WeatherEngine` (Open-Meteo + GPS + manual city) | Audited & Repaired |
| Backend API | `server/src/` (50 JS files) | Node.js 22 LTS (ESM), Express 4, Helmet, CORS, Rate Limiting, OpenAPI 3.0 | Audited & Repaired |
| Backend Database | `server/src/db/` | PostgreSQL (`pg`) with 4 SQL migrations (`001`–`004`), `pg-mem` dev/test fallback | Hardened |
| AURA AI & Iraqi NLU | `server/src/ai/`, `server/src/services/openRouterService.js`, `lib/core/services/ai_client_service.dart` | OpenRouter + Iraqi dialect NLU parser (`iraqiNluParser.js`) + `aura_context_memory` + offline fallback | Audited & Repaired |
| MQTT & Hardware Security | `server/src/mqtt/mqttService.js`, `server/src/services/hardwareService.js` | `mqtt` v5 client, topic ACL validation, one-time pairing tokens, scrypt-hashed device secrets, replay/nonce protection | Audited & Hardened |
| ESP32 Firmware | `hardware/esp32/` | PlatformIO (`espressif32`, Arduino framework, `PubSubClient`, `ArduinoJson`, NVS `Preferences`) | Audited (Hardware NOT VERIFIED) |

---

## 2. Findings Identified During Audit

### Critical & High Severity Findings

| # | Severity | Area | File | Finding |
|---|---|---|---|---|
| 1 | **CRITICAL** | Flutter Build / Dependencies | `pubspec.yaml` | `intl: ^0.19.0` conflicted with Flutter 3.44.2's SDK pin (`intl 0.20.2`), causing `flutter pub get` to fail. |
| 2 | **CRITICAL** | Flutter Compilation | `pubspec.yaml` (`google_fonts 6.3.0`) | `google_fonts 6.3.0` failed to compile under Dart 3.12 (`Constant evaluation error: FontWeight does not have a primitive operator '=='`), breaking `widget_test.dart` and full app builds. |
| 3 | **CRITICAL** | Authentication / Session Persistence | `lib/providers/auth_provider.dart` | `_saveSession()` wrote `nexus_access_token` and `nexus_refresh_token` to `FlutterSecureStorage` and then immediately deleted both tokens in the next 4 lines — silently breaking login persistence across app restarts. |
| 4 | **HIGH** | Hardware Honesty / MQTT | `server/src/services/deviceService.js` & `server/src/ai/auraCoreService.js` | `sendDeviceCommand()` immediately mutated `is_on` in PostgreSQL and published a retained MQTT `state` for `real` hardware devices before any ESP32 acknowledgment existed, and AURA falsely replied that execution succeeded. |
| 5 | **HIGH** | Offline Device Enforcement | `server/src/services/deviceService.js` | Offline guard checked `dev.source_mode !== 'offline'`, which inverted the logic and allowed commands to execute on `source_mode = 'offline'` devices. |
| 6 | **HIGH** | Production Database Safety | `server/src/db/database.js` | If PostgreSQL failed to connect in `NODE_ENV=production`, `initDatabase()` caught the error and silently fell back to in-memory `pg-mem`. |
| 7 | **HIGH** | Production Secret Validation | `server/src/config/env.js` & `server/src/services/authService.js` | `validateProductionConfig()` did not reject `.env.example` placeholder secrets (`change_me_*`) or `JWT_REFRESH_SECRET`; `authService.js` also allowed the hardcoded `'SAADI_DEV_2026'` developer key in production when `DEVELOPER_KEY` was unset. |
| 8 | **HIGH** | Authorization / IDOR | `server/src/services/deviceService.js` & `server/src/services/automationService.js` | `updateDevice()` accepted any `room_id` without verifying home ownership, and `createAutomation()` accepted any `target_device_id` without verifying home ownership. |

### Medium & Low Severity Findings

| # | Severity | Area | File | Finding |
|---|---|---|---|---|
| 9 | **MEDIUM** | Flutter Client Hardware Honesty | `lib/providers/home_provider.dart` | `toggleDevice()` swallowed backend errors and optimistically flipped `isOn` locally even for `real` or `offline` devices. |
| 10 | **MEDIUM** | Flutter Runtime Crash Guard | `lib/features/{automation,devices,scenes,schedules}/*_screen.dart` | `DropdownButtonFormField` threw an assertion error when `home.devices` or `home.rooms` was empty because the default `value` did not exist in `items`. |
| 11 | **MEDIUM** | Flutter Static Analysis (13 issues) | `lib/core/services/voice_service.dart`, `automation_screen.dart`, `devices_screen.dart`, `rooms_screen.dart`, `scenes_screen.dart`, `schedules_screen.dart` | `flutter analyze` exited with code 1 due to 13 `deprecated_member_use` issues (`SpeechToText.listen(localeId:)` and 12 `DropdownButtonFormField(value:)` calls). |
| 12 | **MEDIUM** | AURA Context & Error Visibility | `lib/providers/ai_provider.dart`, `lib/features/ai_assistant/ai_assistant_screen.dart` | Sent `.take(10)` (oldest 10 messages) instead of the latest 10; `clearHistory()` could not clear analytics/action cards; `confirmPending()` lacked `try/catch`; `chat.error` was never rendered in UI. |
| 13 | **MEDIUM** | Weather Math & Offline Geocoding | `lib/simulation/weather_engine.dart` | Custom 4th-order Taylor `_cosApprox` diverged wildly at night (`hour = 0`), distorting simulated outdoor temperature; manual city mode lacked direct Open-Meteo geocoding fallback when backend was offline. |
| 14 | **MEDIUM** | Input Validation & Network Robustness | `server/src/simulation/deviceSimulator.js`, `server/src/controllers/settingsController.js`, `server/src/services/openRouterService.js`, `lib/core/services/backend_api_service.dart` | Non-numeric `brightness`/`temperature` produced `NaN`; invalid `manual_lat`/`manual_lon` were not validated; `openRouterService.js` lacked a fetch timeout; `BackendApiService` threw `FormatException` on non-JSON 502/504 bodies. |
| 15 | **MEDIUM** | UI / UX & Responsiveness | `lib/features/energy/energy_screen.dart`, `rooms_screen.dart`, `room_detail_screen.dart`, `onboarding_screen.dart`, `sensors_screen.dart`, `ai_assistant_screen.dart`, `settings_screen.dart`, `device_detail_screen.dart` | Energy screen hardcoded `$` ignoring IQD currency; Rooms ignored °F setting; Onboarding `Column + Spacer` could overflow on compact screens; Sensors speed chips & AURA confirmation row could overflow horizontally; Backend URL was not validated in Settings; slider drags logged excessive activity entries; `devices_screen.dart` mapped `fan`/`doorSensor` to `'other'`. |
| 16 | **LOW** | Database Snapshot Completeness | `server/src/db/database.js` | `pg-mem` dev snapshot missed Phase 3 & Phase 6 tables (`aura_conversations`, `aura_context_memory`, `aura_suggestions`, `aura_request_logs`, `device_pairing_tokens`). |
| 17 | **LOW** | MQTT Reliability | `server/src/mqtt/mqttService.js` | Unhandled promise rejection risk in `client.on('message')`; no helper to mark stale real devices offline after missed heartbeats. |
| 18 | **LOW** | Environment Tooling | Host machine | Node.js / npm were not installed on the machine; PostgreSQL, Mosquitto, Docker, and PlatformIO are not installed locally. |

---

## 3. Security & Privacy Verification

- **Secrets protection**: Confirmed no `.env`, `server/.env`, `android/key.properties`, keystores, or `hardware/esp32/include/nexus_config.h` exist in the repository or git history.
- **Credential hashing**: User passwords use `bcryptjs`; refresh tokens and pairing tokens use SHA-256 hashes; ESP32 device secrets use per-device salted `scrypt` (`timingSafeEqual`).
- **Log redaction**: `mqttService._redactPayload()` and `loggerService.js` redact `deviceSecret` and sensitive fields before persistence.
- **Developer isolation**: `/api/dev/*` and `/api/ai/audit` enforce `requireAuth` + `role === 'developer'` (`403` for standard users).
- **Backup safety**: `resolveSafeBackupPath()` blocks directory traversal attacks.
