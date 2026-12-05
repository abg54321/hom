# NEXUS Smart Home AI — Architecture & Database Documentation

## 1. Layered Architecture
- **Presentation (`lib/features/`, `lib/shared/widgets/`)**: Dark Glassmorphism screens and reusable widgets (`GlassCard`, `GlassButton`, `GlassNavigationBar`, `GlassDeviceCard`, `GlassSensorCard`, `GlassDialog`, `GlassBottomSheet`, `GlassChartCard`, `StatusIndicator`).
- **State Management (`lib/providers/`)**: Riverpod `AsyncNotifier` (`homeProvider`) and `StateNotifier` (`settingsProvider`, `aiChatProvider`).
- **Simulation & Engines (`lib/simulation/`)**: Independent `SimulationEngine` and `WeatherEngine` driving physics, energy calculations, automations, and schedules.
- **Data Access (`lib/repositories/`, `lib/core/database/`)**: SQLite persistence with `sqflite`, schema versioning (`v1`), foreign keys (`PRAGMA foreign_keys = ON`), transactions, and seed data.
- **AI Backend (`server/src/`)**: Node.js + Express server with OpenRouter integration, `local_mock` fallback, strict tool validation (`toolValidator.js`), input sanitization, and audit logging.

## 2. SQLite Database Schema (v1)
1. `rooms` — Room metadata, temperature, humidity, outdoor flag.
2. `devices` — Devices linked to `rooms(id)` (`ON DELETE CASCADE`), JSON state, live wattage.
3. `sensors` — Home & room sensors (`temperature`, `humidity`, `aqi`, `energy`, `motion`, `lightIntensity`).
4. `sensor_readings` — Historical time-series readings (capped at 120 per sensor).
5. `automations`, `automation_conditions`, `automation_actions` — IF-THIS-THEN-THAT rules with cooldown tracking.
6. `scenes`, `scene_actions` — 6 predefined scenes + user-created scenes.
7. `schedules` — Daily, weekly, and timer schedules.
8. `activity_logs` — Audit trail of user, AI, automation, schedule, and simulation events.
9. `energy_records` — Wattage and kWh time-series for analytics charts.
10. `ai_conversations` — Persistent AURA chat history.
11. `app_settings` — Key-value settings store.
12. `notifications` — In-app and security alert notifications.

## 3. Android Background Execution Note
Schedules and automations execute inside the active NEXUS simulation engine while the application is running. On Android, OS battery optimizations (Doze / App Standby) restrict exact background execution when an app is force-closed; this is documented transparently in the Schedules screen.
