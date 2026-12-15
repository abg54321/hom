# DEPENDENCIES REPORT — NEXUS SMART HOME AI

**Date**: 2026-12-08  
**Host OS**: Windows 10 Pro 64-bit (`10.0.19045.3803`)

---

## 1. Development Environment & Runtimes

| Tool / SDK | Status | Version / Location | Notes |
|---|---|---|---|
| Flutter SDK | Installed | `3.44.2` (channel stable, `D:\flutter\bin`) | Healthy per `flutter doctor` |
| Dart SDK | Installed | `3.12.2` (`windows_x64`) | Bundled with Flutter 3.44.2 |
| Android Toolchain | Installed | Android SDK `36.0.0`, JDK 21 (`C:\Users\amer\dev\jdk-21`) | Healthy per `flutter doctor` |
| Git | Installed | `2.56.1.windows.2` (`C:\Users\amer\dev\git\cmd`) | Local repo initialized (`main` + `recovery-repair`) |
| Node.js & npm | **Installed during recovery** | Node `v22.23.5` LTS / npm `10.9.9` at `C:\Users\amer\dev\node` | Was missing on host; installed portably in user dev folder without admin changes |
| PostgreSQL (`psql`) | Not installed | N/A | Backend falls back to `pg-mem` in dev/test; required for production |
| Mosquitto MQTT Broker | Not installed | N/A | Required for live ESP32 MQTT testing |
| Docker Desktop | Not installed | N/A | Optional for running `server/docker-compose.yml` |
| PlatformIO (`pio`) | Not installed | N/A | Required to compile & flash `hardware/esp32/` |
| Visual Studio C++ | Not installed | N/A | Only required for Windows desktop builds (not Android) |

---

## 2. Flutter Dependencies (`pubspec.yaml`)

Only **two minimal, targeted constraint updates** were made to resolve hard SDK 3.44.2 / Dart 3.12.2 incompatibilities. All other package constraints (`flutter_riverpod`, `sqflite`, `fl_chart`, `http`, `speech_to_text`, `flutter_tts`, `permission_handler`, `geolocator`, `flutter_secure_storage`, etc.) were preserved without blind major upgrades.

| Package | Before | After | Resolved Version | Reason |
|---|---|---|---|---|
| `intl` | `^0.19.0` | `^0.20.2` | `0.20.2` | Pinned to `0.20.2` by `flutter_localizations` in Flutter 3.44.2 (`flutter pub get` failed otherwise). |
| `google_fonts` | `^6.2.1` | `^8.0.0` | `8.2.1` | `google_fonts 6.3.0` failed to compile under Dart 3.12 due to `const` map key `FontWeight` (`operator ==` change). `8.2.1` compiles cleanly with full API compatibility. |

- Command executed: `flutter pub get` — **SUCCESS** (exit code 0).

---

## 3. Backend Dependencies (`server/package.json` & `server/package-lock.json`)

No `server/package.json` dependency constraints needed modification; all existing packages installed cleanly against Node.js `v22.23.5` LTS:

| Package | Constraint | Purpose |
|---|---|---|
| `express` | `^4.21.2` | HTTP API framework |
| `pg` | `^8.13.1` | PostgreSQL driver |
| `pg-mem` | `^3.0.3` | Embedded PostgreSQL emulator for dev/tests |
| `mqtt` | `^5.10.3` | MQTT v5/v3.1.1 broker client |
| `bcryptjs` | `^2.4.3` | Password hashing |
| `jsonwebtoken` | `^9.0.2` | JWT access token signing/verification |
| `helmet` | `^8.0.0` | HTTP security headers |
| `cors` | `^2.8.5` | Cross-origin resource sharing |
| `express-rate-limit` | `^7.5.0` | API rate limiting |
| `dotenv` | `^16.4.7` | `.env` configuration loader |

- Command executed: `npm.cmd install` in `server/` — **SUCCESS** (168 packages added).
- Security audit: `npm.cmd audit` — **0 vulnerabilities** (`info: 0, low: 0, moderate: 0, high: 0, critical: 0`).

---

## 4. ESP32 Firmware Dependencies (`hardware/esp32/platformio.ini`)

**Status**: **NOT INSTALLED / NOT VERIFIED** (PlatformIO CLI `pio` and physical ESP32 board are unavailable in this environment).

| Dependency | Version / Platform | Role |
|---|---|---|
| `espressif32` | PlatformIO platform (`board = esp32dev`, `framework = arduino`) | ESP32 toolchain, WiFi, WiFiClientSecure, HTTPClient, Preferences (NVS), NTP |
| `knolleary/PubSubClient` | `^2.8` | MQTT client over TCP/TLS |
| `bblanchon/ArduinoJson` | `^7.2.0` | JSON parsing & serialization for pairing, state, and telemetry |

To verify firmware compilation on a machine with PlatformIO installed:
```powershell
cd d:\hom-main\hardware\esp32
copy include\nexus_config.example.h include\nexus_config.h
pio run
```
