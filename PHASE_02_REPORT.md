# PHASE 02 REPORT — SMART HOME SIMULATION & MQTT ARCHITECTURE

**Developer**: SAADI  
**Milestone**: PHASE 02 — SMART HOME SIMULATION & MQTT  
**Date**: 2026-12-05

---

## 1. الميزات المنفذة
- **Smart Device Simulator (`server/src/simulation/deviceSimulator.js`)**: محاكاة واقعية للقدرة (`Watts`)، الجهد (`220V`)، التيار (`Amps`)، الطاقة (`kWh`)، والحرارة/الرطوبة.
- **Independent Simulation Engine (`server/src/simulation/simulationEngine.js`)**: تشغيل وإيقاف (`start/stop/tick`)، دعم منازل وغرف متعددة، حفظ القراءات في `device_readings` و`energy_consumption` (`data_source = 'simulated'`)، وسجلات المحاكاة `simulation_logs`.
- **MQTT Architecture (`server/src/mqtt/mqttService.js`)**: اتصال غير معطّل (`non-blocking`) بـ Mosquitto أو أي MQTT Broker، مع **QoS** (`1` للأوامر والحالات، `0` للـ telemetry)، **Last Will & Testament** (`nexus/system/status`)، إعادة الاتصال التلقائي، و**Message Validation**.
- **Device Source Management**: فصل كامل بين `SIMULATED` و`REAL` و`OFFLINE` مع إمكانية التحويل من الواجهة أو عبر API (`POST /api/devices/:id/source`).
- **Backend Automation & AURA Security**: تنفيذ مشاهد `sleep`, `away`, `energy_saving` عبر Backend (`POST /api/automations/scene`)، وتقييد `POST /api/ai/execute` للعمل على الأجهزة المحاكية فقط (`source_mode === 'simulated'`).
- **Developer Mode — SAADI**: مسارات محمية `/api/dev/*` + واجهة مراقبة MQTT وتشغيل/إيقاف المحاكي في [diagnostics_screen.dart](file:///e:/h/lib/features/settings/diagnostics_screen.dart).

---

## 2. الأجهزة التي تمت محاكاتها
1. **Smart Lighting (`light`)**: ON/OFF، السطوع `0–100%`، حساب الطاقة (`4–24W`).
2. **Smart Air Conditioner (`ac`)**: ON/OFF، الحرارة `16–30°C`، الأوضاع (`cool`, `heat`, `auto`)، سرعة المروحة.
3. **Smart Fan (`fan`)**: ON/OFF، السرعات (`low`, `medium`, `high`) مع قدرة متغيرة (`25W/45W/70W`).
4. **Smart Plug (`plug`)**: ON/OFF، مراقبة القدرة، الجهد (`220V`)، التيار، واستهلاك الطاقة.
5. **Temperature Sensor (`sensor`)**: تحديث تدريجي ومنطقي للحرارة والرطوبة متأثراً بمكيفات الغرفة.
6. **Door Sensor (`door_sensor`)**: `OPEN` / `CLOSED` مع تسجيل وقت التغيير وإطلاق تنبيه أمني في `activity_logs`.

---

## 3. بنية MQTT وTopics المستخدمة
- `nexus/{homeId}/{roomId}/{deviceId}/state` (QoS 1, Retain)
- `nexus/{homeId}/{roomId}/{deviceId}/command` (QoS 1)
- `nexus/{homeId}/{roomId}/{deviceId}/telemetry` (QoS 0)
- `nexus/{homeId}/status` & `nexus/system/status` (Last Will & Testament)

---

## 4. API الجديدة وتعديلات قاعدة البيانات
- **Migration 002 (`server/src/db/migrations/002_phase02_simulation_mqtt.sql`)**:
  - إضافة نوع `door_sensor` إلى `device_types`.
  - جداول جديدة: `automation_rules`, `simulation_logs`, `mqtt_messages`.
- **API Endpoints الجديدة**:
  - `POST /api/devices/:id/command`
  - `POST /api/devices/:id/source`
  - `GET /api/automations` | `POST /api/automations` | `POST /api/automations/scene`
  - `POST /api/ai/execute`
  - `GET /api/dev/status` | `POST /api/dev/simulation/start` | `POST /api/dev/simulation/stop` | `POST /api/dev/simulation/tick` | `GET /api/dev/mqtt/messages` | `GET /api/dev/simulation/logs` | `GET /api/dev/devices/:id/events`

---

## 5. طريقة تشغيل المحاكاة وMQTT Broker والانتقال إلى ESP32
1. **تشغيل Mosquitto MQTT Broker (اختياري في التطوير)**:
   ```bash
   mosquitto -v -p 1883
   ```
   (إذا لم يكن Mosquitto مشغلاً، يكمل السيرفر والتطبيق العمل بدون أي توقف).
2. **تشغيل السيرفر**: `cd server; npm start`
3. **الانتقال مستقبلاً إلى ESP32**:
   - يبرمج جهاز ESP32 على الاشتراك في `nexus/{homeId}/{roomId}/{deviceId}/command` ونشر الحالات على `.../state` والقراءات على `.../telemetry`.
   - من التطبيق أو `POST /api/devices/:id/source` يتم تغيير مصدر الجهاز من `simulated` إلى `real`، فيتوقف المحاكي عنه تلقائياً ويستقبل بياناته الحقيقية عبر MQTT.
