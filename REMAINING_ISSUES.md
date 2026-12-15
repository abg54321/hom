# REMAINING ISSUES & MANUAL ACTION ITEMS — NEXUS SMART HOME AI

**Date**: 2026-12-08  
**Branch**: `recovery-repair`

This report honestly lists every item that could not be executed, verified, or resolved autonomously because it requires external infrastructure, API credentials, signing keys, or physical hardware.

---

## 1. Blocked External Services & Infrastructure (NOT VERIFIED)

1. **Real PostgreSQL Server**:
   - PostgreSQL (`psql`) and Docker are not installed on this machine.
   - All SQL migrations (`001`–`004`), queries, and backup/restore tests passed against `pg-mem`, and `initDatabase()` now strictly refuses `pg-mem` fallback in `NODE_ENV=production`.
   - **Action needed**: Provision a real PostgreSQL instance (local or Docker via `server/docker-compose.yml`), set `DATABASE_URL` in `server/.env`, and run `NEXUS_REAL_INFRA_TEST=true npm test` to verify live PostgreSQL migrations and `pg_dump`/`pg_restore`.

2. **Real Mosquitto MQTT Broker**:
   - Mosquitto is not installed locally and port `1883`/`8883` is closed.
   - MQTT topic validation, ACL enforcement, replay/nonce defense, secret redaction, deduplication, and command dispatch were verified via isolated unit/integration tests.
   - **Action needed**: Run Mosquitto (`server/infra/mosquitto/mosquitto.conf` or `docker-compose.yml`), generate `server/infra/mosquitto/passwd`, and test live broker pub/sub & TLS (`NEXUS_REAL_MQTT_TEST=true`).

3. **Physical ESP32 Hardware & Firmware Build (`hardware/esp32/`)**:
   - PlatformIO (`pio`) and physical ESP32 hardware are unavailable.
   - **Action needed**:
     - Install PlatformIO and compile/flash `hardware/esp32/`.
     - In `hardware/esp32/src/main.cpp`, load your real Root CA certificate via `httpsClient.setCACert(ROOT_CA_PEM)` and `secureClient.setCACert(ROOT_CA_PEM)` before production deployment.
     - Replace placeholder sensor reads in `publishAuthenticatedTelemetry()` (lines 157–159) with actual sensor driver calls (e.g., DHT22 / PZEM-004T).
     - Note on ESP32 LWT: `main.cpp` publishes an unauthenticated `{"isOnline":false}` LWT on disconnect; the backend correctly rejects unauthenticated MQTT `state` updates to prevent spoofing and now provides `mqttService.markStaleRealDevicesOffline()` to mark silent hardware offline by heartbeat timeout. Consider scheduling `markStaleRealDevicesOffline()` periodically in production.

---

## 2. Credentials & Production Secrets Needed

4. **OpenRouter API Key (`server/.env`)**:
   - `server/.env` does not currently exist in this workspace (only `.env.example`).
   - AURA AI currently runs safely using the Iraqi dialect NLU parser (`iraqi_nlu`) and local fallback (`local_mock`) without crashing.
   - **Action needed**: Copy `server/.env.example` to `server/.env` and set a valid `OPENROUTER_API_KEY` to verify live OpenRouter cloud completions.

5. **Production JWT & Developer Keys**:
   - Before deploying with `NODE_ENV=production`, generate strong random secrets (`>= 24` characters) for `JWT_SECRET`, `JWT_REFRESH_SECRET`, and `DEVELOPER_KEY`, and restrict `ALLOWED_ORIGIN`.

6. **Android Release Keystore & Production Backend URL**:
   - `android/key.properties` and the release `.jks` keystore do not exist (by design — excluded from Git). `android/app/build.gradle` strictly blocks release builds using the debug keystore.
   - **Action needed**: Follow `android/KEYSTORE_SETUP.md`, configure `android/key.properties`, and build release APKs/AABs with `--dart-define=BACKEND_URL=https://your-production-domain`.

---

## 3. Host Toolchain & Device / Emulator Items Requiring Attention

7. **Host JDK Missing `jlink.exe` (Blocks `flutter build apk --debug`)**:
   - `flutter build apk --debug` progressed past Gradle 8.7, AGP 8.6.1, NDK 28.2.13676358, and Android SDK 34 setup, then failed at `:flutter_secure_storage:compileDebugJavaWithJavac` with:
     `jlink executable C:\Users\amer\dev\jdk-21\bin\jlink.exe does not exist.`
   - **Action needed**: Install a full JDK 21 (e.g., run `D:\jdk-21_windows-x64_bin.exe` already present on `D:\` or install Eclipse Temurin JDK 21), verify `jlink.exe` exists in `<JDK>\bin`, and configure `JAVA_HOME` / `flutter config --jdk-dir "<JDK_PATH>"`, then re-run `flutter build apk --debug`.
   - *Note*: Flutter 3.44.2 also logged deprecation warnings advising future upgrades to Gradle `8.14+`, AGP `8.11.1+`, and Built-in Kotlin once `flutter_tts`, `shared_preferences_android`, and `speech_to_text` support it.

8. **Android Emulator / Physical Device Runtime (`integration_test/app_test.dart`)**:
   - `flutter emulators` reported `No emulators available`, and no physical Android phone was connected via ADB.
   - Real microphone STT/TTS (`VoiceService`) and live device GPS (`Geolocator`) cannot be verified without a physical Android device or booted emulator.
   - **Action needed**: Create/boot an Android emulator (`flutter emulators --create`) or connect an Android phone, then run `flutter test integration_test/app_test.dart`.

9. **Node.js System PATH**:
   - Portable Node.js `v22.23.5` LTS was installed at `C:\Users\amer\dev\node` (matching `C:\Users\amer\dev\git` and `C:\Users\amer\dev\jdk-21`).
   - Add `C:\Users\amer\dev\node` to your Windows User `PATH` environment variable so `node` and `npm.cmd` work directly in any new terminal.

10. **Git Remote**:
    - Local Git repository was initialized with baseline commit on `main` and all recovery fixes on branch `recovery-repair`. Nothing was pushed to GitHub per your instructions.
