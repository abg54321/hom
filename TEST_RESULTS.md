# TEST RESULTS — NEXUS SMART HOME AI

**Date**: 2026-12-08  
**Branch**: `recovery-repair`  
**Honesty Policy**: Every number below reflects real executed commands and real exit codes. Blocked / skipped / unverified items are explicitly separated.

---

## 1. Executive Summary

| Suite / Check | Command | Passed | Failed | Skipped / Blocked | Status |
|---|---|---|---|---|---|
| Dart Formatting | `dart format .` | 79 files | 0 | 0 | **PASSED** |
| Flutter Static Analysis | `flutter analyze` | 0 issues | 0 | 0 | **PASSED** |
| Flutter Unit & Widget & E2E (Mocked) Tests | `flutter test` | **24** | **0** | 0 | **PASSED** |
| Backend Node.js + Express + AI + Security + MQTT Tests | `cd server; npm.cmd test` | **29** | **0** | **2** (real Postgres/Mosquitto) | **PASSED (with 2 infra skips)** |
| Backend Security Audit | `cd server; npm.cmd audit` | 168 pkgs | 0 vulns | 0 | **PASSED** |
| Backend Live HTTP Smoke Test | `node src/index.js` -> `/api/health`, `/api/system/status`, `/api/docs` | **3** | **0** | 0 | **PASSED** |
| Android Debug APK Build | `flutter build apk --debug` | 0 | **1** (host JDK missing `jlink.exe`) | — | **BLOCKED BY HOST JDK** |
| Flutter On-Device Integration Test | `flutter test integration_test/app_test.dart` | 0 | 0 | **1** (no Android emulator/device) | **BLOCKED** |
| ESP32 Firmware Build & Flash | `pio run` | 0 | 0 | **1** (no PlatformIO / ESP32) | **NOT VERIFIED** |

---

## 2. Flutter Tests (`flutter test`) — 24 / 24 PASSED

| Test File | Passed | Details |
|---|---|---|
| `test/android_production_config_test.dart` | 3 | Release mode rejects empty/HTTP/dev hosts; accepts valid HTTPS; dev mode allows `10.0.2.2:3001`. |
| `test/database_and_simulation_test.dart` | 6 | SQLite seeding (5 rooms, 12 devices, 6 scenes, 4 automations), Room CRUD, Simulation tick & energy, Rain automation, Scene activation, AURA Arabic offline fallback. |
| `test/performance_optimization_test.dart` | 5 | Transient network GET retry (succeeds on 3rd attempt), BottomSheet controller disposal (`try/finally`). |
| `test/phase06_flutter_e2e_test.dart` | 6 | Login & token auth, Backend devices & states, Sensor readings, Control online verified device, AURA Arabic reply, Offline device `BackendApiException(409)`. |
| `test/recovery_regression_test.dart` *(new)* | 3 | 24-hour bounded `WeatherEngine.updateForHour()` cosine physics, `NexusFormatters.formatCurrency()` (USD & IQD), non-JSON 502 HTML handling in `BackendApiService`. |
| `test/widget_test.dart` | 1 | `NexusApp` renders `OnboardingScreen` in Arabic RTL by default (previously failed to compile under Dart 3.12 with `google_fonts 6.3.0`; fixed via `google_fonts 8.2.1`). |

---

## 3. Backend Tests (`cd server; npm.cmd test`) — 29 PASSED, 0 FAILED, 2 SKIPPED

| Test File | Passed | Skipped | Details |
|---|---|---|---|
| `server/tests/ai.test.js` | 6 | 0 | Tool validator allow/reject, AC temp bounds, Mock AI Arabic terrace & cinema, `/api/health` & `/api/ai/chat` unsafe input rejection. |
| `server/tests/phase01.test.js` | 3 | 0 | `/api/health` & `/api/system/status`, Auth register/login/refresh/profile/logout & user isolation, Weather validation & Open-Meteo fetch. |
| `server/tests/phase02.test.js` | 2 | 0 | All 6 simulated devices, MQTT Pub/Sub, disconnect/reconnect, simulation tick, automation scene, AURA policy, SAADI 403, server restart snapshot persistence. |
| `server/tests/phase03.test.js` | 1 | 0 | Iraqi dialect parsing, multi-turn context memory, energy analytics, proactive suggestions, safe execution, SAADI AI dev endpoints. |
| `server/tests/phase04_security_and_load.test.js` | 4 | 0 | Lockout (`423`), refresh token reuse detection, SAADI 403, log redaction, backup & restore into isolated DB, MQTT dedup, load test (10/25/50 concurrent requests: 0 failed). |
| `server/tests/phase05_aura_conversation.test.js` | 1 | 0 | Real-world Iraqi conversation, context pronouns, ambiguity clarification, security & stability. |
| `server/tests/phase06_e2e_integration.test.js` | 2 | 1 | Full 13-step E2E workflow (User -> Pairing -> ESP32 telemetry -> AURA -> MQTT command -> ESP32 state ack -> state update); concurrent commands & stability. **Skipped (1)**: Live PostgreSQL + Mosquitto E2E test (`NEXUS_REAL_INFRA_TEST !== 'true'`). |
| `server/tests/phase06_hardware_security.test.js` | 8 | 1 | Unverified REAL blocked, trusted pairing & scrypt hash, wrong secret rejected, cross-home isolation, forged MQTT rejected, replay/stale nonce rejected, secret rotation & unbind revocation, disconnect/reconnect. **Skipped (1)**: Live Mosquitto broker auth/ACL/TLS test (`NEXUS_REAL_MQTT_TEST !== 'true'`). |
| `server/tests/recovery_security_and_hardware_ack.test.js` *(new)* | 2 | 0 | Verified REAL device commands return `hardwareAcknowledged: false` / `pending_hardware_ack` and do NOT falsely flip `is_on` before ESP32 MQTT ack; stale real device offline marking; `source_mode = 'offline'` `409` enforcement; cross-home room/automation IDOR blocks (`404`); invalid numeric brightness & coordinates (`400`). |

### Load Test Metrics Measured (`phase04_security_and_load.test.js`)
- 10 concurrent requests: `totalMs: 360`, `avgMs: 229.3`, `p95Ms: 348`, `failed: 0`
- 25 concurrent requests: `totalMs: 602`, `avgMs: 417`, `p95Ms: 596`, `failed: 0`
- 50 concurrent requests: `totalMs: 1309`, `avgMs: 937.9`, `p95Ms: 1294`, `failed: 0`

---

## 4. Live Backend HTTP Verification

Started `server/src/index.js` on `http://127.0.0.1:3099` (`MQTT_ENABLED=false`) and verified:
- `GET /api/health` -> `200 OK` (`status: "ok"`, `version: "4.0.0"`, `database: { connected: true, mode: "pg-mem" }`, `aiProvider: "local_mock"`)
- `GET /api/system/status` -> `200 OK` (`server: "online"`, `weatherService: "open-meteo"`)
- `GET /api/docs` -> `200 OK` (`OpenAPI 3.0.3 — NEXUS Smart Home AI — Phase 01 API v2.0.0`)

---

## 5. Android Build & Blocked Tests Details

1. **`flutter build apk --debug`**:
   - **Initial failure**: Android Gradle Plugin `8.4.0` was below Flutter 3.44.2's minimum (`8.6.0`). **Fixed** by upgrading `com.android.application` in `android/settings.gradle` to `8.6.1`.
   - **Second build run**: Downloaded & installed Gradle `8.7`, Android NDK `28.2.13676358`, Android SDK Build-Tools `34.0.0`, and Android SDK Platform `34`.
   - **Blocking host-JDK failure**: Failed at `:flutter_secure_storage:compileDebugJavaWithJavac` (`JdkImageTransform`) with:
     `jlink executable C:\Users\amer\dev\jdk-21\bin\jlink.exe does not exist.`
   - **Root cause**: The host's `C:\Users\amer\dev\jdk-21` installation is missing `bin\jlink.exe` (required by AGP 8.x `JdkImageTransform` for Android SDK 36). Pointing `JAVA_HOME` (or `flutter config --jdk-dir`) to a full JDK 21 installation containing `jlink.exe` unblocks `flutter build apk --debug`.
2. **`integration_test/app_test.dart`**: Blocked — `flutter emulators` reported `No emulators available` and no physical Android device was attached via ADB.
3. **Real PostgreSQL / Mosquitto / OpenRouter / ESP32 tests**: Blocked / NOT VERIFIED due to missing local services, API key, PlatformIO, and physical hardware (see `REMAINING_ISSUES.md`).
