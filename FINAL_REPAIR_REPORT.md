# FINAL REPAIR REPORT — NEXUS SMART HOME AI

**Date**: 2026-12-08  
**Git Branch**: `recovery-repair` (baseline snapshot preserved on `main`; not pushed)

---

## 1. Summary of Repairs

Every identified dependency conflict, compilation error, static analyzer warning, security gap, hardware-confirmation flaw, session persistence bug, and UI responsiveness issue was repaired while preserving the full NEXUS architecture, Dark Glassmorphism design, Arabic RTL support, and all existing working features.

---

## 2. Flutter Client Repairs

### Dependency & SDK Compatibility (`pubspec.yaml`, `pubspec.lock`, `android/settings.gradle`)
- Updated `intl: ^0.19.0` -> `^0.20.2` to satisfy Flutter 3.44.2's `flutter_localizations` SDK pin.
- Updated `google_fonts: ^6.2.1` -> `^8.0.0` (resolved `8.2.1`) to fix the Dart 3.12 compilation crash (`Constant evaluation error: FontWeight does not have a primitive operator '=='`).
- Updated Android Gradle Plugin `com.android.application` in `android/settings.gradle` from `8.4.0` to `8.6.1` to meet Flutter 3.44.2's minimum AGP requirement (`8.6.0`) while remaining compatible with Gradle `8.7`.

### Critical Bug & State Management Fixes
- **`lib/providers/auth_provider.dart`**: Removed the erroneous `_secureStorage.delete(...)` calls immediately following `_secureStorage.write(...)` in `_saveSession()`, restoring encrypted token persistence across app restarts.
- **`lib/providers/home_provider.dart`**:
  - Hardened `toggleDevice()` so `offline` devices cannot be toggled locally, and `real` hardware devices are never optimistically flipped in SQLite when unauthenticated, rejected by the backend, or awaiting hardware confirmation (`hardwareAcknowledged == false`).
  - Added optional `{bool logActivity = true}` to `updateDevice()` so live slider drags do not spam dozens of database activity log entries.
- **`lib/providers/ai_provider.dart`**:
  - Fixed conversation history slicing to send the **last 10** messages instead of `.take(10)` (the oldest 10).
  - Added `clearCards` flag to `AiChatState.copyWith()` so `clearHistory()` actually clears analytics/action cards and suggestions (and calls `DELETE /api/aura/history` when authenticated).
  - Wrapped `confirmPending()` in `try/catch` and persisted confirmation responses to SQLite.
- **`lib/core/services/backend_api_service.dart`**:
  - Added safe `try/catch` around `jsonDecode(resp.body)` so non-JSON gateway responses (e.g., 502/504 HTML) raise a clean `BackendApiException` instead of an unhandled `FormatException`.
  - Added `clearAuraHistory()` (`DELETE /api/aura/history`).
- **`lib/simulation/weather_engine.dart`**:
  - Replaced the diverging 4th-order Taylor polynomial `_cosApprox()` with `dart:math`'s `cos()`, fixing unrealistic night-time outdoor temperatures.
  - Added a direct Open-Meteo geocoding fallback for `manualCity` mode when the NEXUS backend is unreachable.

### Static Analysis (`flutter analyze` -> 0 Issues) & UI/UX Improvements
- **`lib/core/services/voice_service.dart`**: Moved `localeId` into `SpeechListenOptions(listenMode: ListenMode.confirmation, localeId: localeId)` to eliminate `deprecated_member_use`.
- **`lib/features/automation/automation_screen.dart`**:
  - Migrated 3 `DropdownButtonFormField.value` calls to `initialValue`.
  - Guarded against empty `home.devices` before opening the rule builder.
  - Replaced `TextFormField(initialValue:)` with a properly disposed `TextEditingController` so switching condition types updates the displayed default value cleanly.
- **`lib/features/devices/devices_screen.dart`**:
  - Migrated 3 `DropdownButtonFormField.value` calls to `initialValue` and guarded against empty `home.rooms`.
  - Added `NexusEmptyState` when a device type filter has zero matches.
  - Fixed backend type mapping so `DeviceType.fan` -> `'fan'` and `DeviceType.doorSensor` -> `'door_sensor'` (previously mapped to `'other'`).
- **`lib/features/rooms/rooms_screen.dart`** & **`lib/features/rooms/room_detail_screen.dart`**:
  - Migrated `DropdownButtonFormField.value` to `initialValue`.
  - Respected `settings.temperatureUnit` (`°C` / `°F`) when displaying room temperatures.
- **`lib/features/scenes/scenes_screen.dart`** & **`lib/features/schedules/schedules_screen.dart`**:
  - Migrated 5 `DropdownButtonFormField.value` calls to `initialValue` and guarded against empty `home.devices`.
- **`lib/core/utils/formatters.dart`** & **`lib/features/energy/energy_screen.dart`**:
  - Added `NexusFormatters.formatCurrency()` and updated `EnergyScreen` to format daily costs in the user's selected currency (`USD` or `IQD`) instead of hardcoded `$`.
- **`lib/features/ai_assistant/ai_assistant_screen.dart`**:
  - Rendered `chat.error` in a styled glass error banner when present.
  - Prevented horizontal overflow on narrow screens in the confirmation card (`Column` + `Wrap`) and analytics card (`Expanded`).
- **`lib/features/onboarding/onboarding_screen.dart`**:
  - Wrapped layout in `LayoutBuilder` + `SingleChildScrollView` + `ConstrainedBox` so small screens and large accessibility text scales never overflow.
- **`lib/features/sensors/sensors_screen.dart`**:
  - Wrapped simulation speed `ChoiceChip`s in a horizontal `SingleChildScrollView` to prevent narrow-screen overflow.
- **`lib/features/settings/settings_screen.dart`**:
  - Validated Backend URL edits via `AppConstants.validateBackendUrl()` before saving, showing a SnackBar on invalid input; cleaned up footer version label.
- **`lib/features/devices/device_detail_screen.dart`**:
  - Passed `logActivity: false` during slider drag (`onChanged`) and logged once on `onChangeEnd`.
- Formatted all 79 Dart files cleanly via `dart format .`.

---

## 3. Backend, Database, AURA AI & MQTT Repairs

- **`server/src/services/deviceService.js`**:
  - Fixed `sendDeviceCommand()` for verified `real` hardware devices: dispatches the MQTT `command` without optimistically mutating `is_on` / `state_json` in PostgreSQL or publishing a fake retained `state` before ESP32 acknowledgment; returns `hardwareAcknowledged: false` and explicit `deliveryStatus` (`dispatched_awaiting_ack` or `queued_broker_offline`).
  - Fixed inverted offline guard so `source_mode === 'offline'` devices always return `409 Conflict`.
  - Added room-ownership validation in `updateDevice()` to prevent linking a device to another user's room (IDOR fix).
- **`server/src/ai/auraCoreService.js`**:
  - Updated AURA's response for verified `real` devices to return `executionStatus: 'pending_hardware_ack'` and state honestly that the command was dispatched via MQTT and is awaiting hardware confirmation.
  - Added a 5-minute TTL expiration for `aura_context_memory.pending_intent` so stale clarifications do not hijack later messages.
  - Added an empty-reply guard on OpenRouter completions and included proactive suggestions in OpenRouter responses.
- **`server/src/db/database.js`**:
  - Hardened `initDatabase()` to throw in `NODE_ENV=production` if PostgreSQL is unreachable instead of silently falling back to `pg-mem`.
  - Added Phase 3 & Phase 6 tables (`aura_conversations`, `aura_context_memory`, `aura_suggestions`, `aura_request_logs`, `device_pairing_tokens`) to `PERSISTED_TABLES` for dev snapshots.
- **`server/src/config/env.js`**:
  - Strengthened `validateProductionConfig()` to reject weak or `.env.example` placeholder values (`change_me_*`, `< 24` chars) for both `JWT_SECRET` and `JWT_REFRESH_SECRET`.
- **`server/src/services/authService.js`**:
  - Disabled the hardcoded `'SAADI_DEV_2026'` developer key fallback in `NODE_ENV=production` (requires explicit `DEVELOPER_KEY`).
- **`server/src/services/automationService.js`**:
  - Validated `target_device_id` ownership in `createAutomation()` (IDOR fix).
- **`server/src/services/openRouterService.js`**:
  - Added `signal: AbortSignal.timeout(10000)` to prevent indefinite hangs on `/api/ai/chat`.
- **`server/src/simulation/deviceSimulator.js`**:
  - Validated `Number.isFinite(...)` for `brightness` and `temperature` commands (rejects non-numeric strings with `400` instead of storing `NaN`).
- **`server/src/controllers/settingsController.js`**:
  - Validated finite latitude (`[-90, 90]`) and longitude (`[-180, 180]`) bounds in `PUT /api/settings`.
- **`server/src/mqtt/mqttService.js`**:
  - Added outer `try/catch` in the MQTT `message` listener to prevent unhandled promise rejections.
  - Added `markStaleRealDevicesOffline(maxAgeMs = 90000)` to detect and mark silent hardware devices offline.

---

## 4. Regression Tests Added (Existing Tests Untouched)

- **`server/tests/recovery_security_and_hardware_ack.test.js`**: Verifies honest real-hardware acknowledgment flow (API + AURA + ESP32 MQTT state ack + stale offline timeout), offline mode command rejection (`409`), cross-home IDOR blocks (`404`), and invalid numeric/coordinate input rejection (`400`).
- **`test/recovery_regression_test.dart`**: Verifies 24-hour bounded `WeatherEngine.updateForHour()` math, `NexusFormatters.formatCurrency()` for USD/IQD, and non-JSON 502 HTML handling in `BackendApiService`.

---

## 5. Exact Commands to Run the Project

### Backend (`server/`)
```powershell
$env:Path = "C:\Users\amer\dev\node;" + $env:Path
cd d:\hom-main\server
# Optional: copy .env.example to .env and configure DATABASE_URL / OPENROUTER_API_KEY
npm.cmd install
npm.cmd test
npm.cmd start
```

### Flutter App (`d:\hom-main`)
```powershell
cd d:\hom-main
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# With an Android emulator or device connected:
flutter run
```
