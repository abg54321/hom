# PHASE 01 REPORT — NEXUS SMART HOME AI (Core Foundation & Real Data Integration)

**Developer**: SAADI  
**Milestone**: PHASE 01 — CORE FOUNDATION  
**Date**: 2026-12-05

---

## 1. ملخص التحليل الأولي (Project Analysis)
- **المكتمل مسبقاً**: واجهات Flutter Dark Glassmorphism (عربي RTL + إنجليزي LTR)، قاعدة SQLite المحلية، محرك المحاكاة، AURA AI مع `local_mock` وOpenRouter، واختبارات الوحدة الأساسية.
- **ما تم تطويره في المرحلة الأولى**:
  - ربط Backend بـ **PostgreSQL** مع نظام Migrations كامل (10 جداول + `refresh_tokens` + `schema_migrations`) مع fallback آلي إلى `pg-mem` عند عدم تشغيل خدمة PostgreSQL محلياً.
  - إضافة نظام حسابات حقيقي (**Register, Login, Refresh Token, Logout, Profile**) مع عزل بيانات كل مستخدم (`user_id`).
  - ربط الطقس الحقيقي من **Open-Meteo** عبر Backend (`GET /api/weather/current` و`GET /api/weather/forecast`) مع **GPS** (`Geolocator`) واختيار المدينة يدوياً وCache وStale handling.
  - نظام إدارة الأجهزة مع التمييز الصريح بين **Real Device** و**Simulated Device** و**Offline Device**، وتسجيل قراءات الأجهزة.
  - تحديث **Dashboard** و**Settings** ببيانات حقيقية وحالات الاتصال وGPS ووحدة الحرارة والعملة.
  - توثيق OpenAPI 3.0 على `GET /api/docs`.

---

## 2. الجداول الجديدة في PostgreSQL (`server/src/db/migrations/001_initial_schema.sql`)
1. `users`
2. `homes`
3. `rooms`
4. `device_types` (6 تصنيفات: `light`, `ac`, `fan`, `plug`, `sensor`, `other`)
5. `devices` (مع `source_mode`: `real | simulated | offline`)
6. `device_readings` (`temperature`, `humidity`, `voltage`, `current`, `power`, `energy`)
7. `energy_consumption`
8. `energy_tariffs`
9. `user_settings`
10. `activity_logs`
11. `refresh_tokens` & `schema_migrations`

---

## 3. نقاط النهاية (API Endpoints)
- `GET /api/health` — حالة السيرفر، قاعدة البيانات، وقت التشغيل، الوقت الحالي، الإصدار.
- `GET /api/system/status` — حالة مكونات النظام (السيرفر، DB، Open-Meteo، AURA AI).
- `POST /api/auth/register` | `POST /api/auth/login` | `POST /api/auth/refresh` | `POST /api/auth/logout` | `GET /api/auth/profile`
- `GET /api/weather/current` | `GET /api/weather/forecast`
- `GET /api/devices/types` | `GET /api/devices/rooms` | `GET /api/devices` | `POST /api/devices` | `PUT /api/devices/:id` | `DELETE /api/devices/:id`
- `POST /api/devices/readings` | `GET /api/devices/:deviceId/readings`
- `GET /api/dashboard/summary`
- `GET /api/settings` | `PUT /api/settings`
- `POST /api/ai/chat` | `GET /api/ai/audit`
- `GET /api/docs` — توثيق OpenAPI 3.0 JSON

---

## 4. الملفات الجديدة والمعدلة
### Backend (`server/`):
- **جديد**: `src/db/migrations/001_initial_schema.sql`, `src/db/database.js`, `src/middleware/authMiddleware.js`, `src/middleware/requestLogger.js`, `src/middleware/rateLimiter.js`, `src/services/authService.js`, `src/controllers/authController.js`, `src/routes/authRoutes.js`, `src/services/weatherService.js`, `src/controllers/weatherController.js`, `src/routes/weatherRoutes.js`, `src/services/deviceService.js`, `src/controllers/deviceController.js`, `src/routes/deviceRoutes.js`, `src/controllers/dashboardController.js`, `src/routes/dashboardRoutes.js`, `src/controllers/settingsController.js`, `src/routes/settingsRoutes.js`, `src/docs/openapi.js`, `tests/phase01.test.js`.
- **معدل**: `package.json`, `.env.example`, `src/config/env.js`, `src/routes/healthRoutes.js`, `src/app.js`, `src/index.js`.

### Flutter (`lib/`):
- **جديد**: `lib/core/services/backend_api_service.dart`, `lib/providers/auth_provider.dart`, `lib/features/auth/auth_screen.dart`.
- **معدل**: `lib/models/app_settings_model.dart`, `lib/repositories/settings_repository.dart`, `lib/providers/app_providers.dart`, `lib/providers/home_provider.dart`, `lib/simulation/weather_engine.dart`, `lib/core/utils/formatters.dart`, `lib/models/device_model.dart`, `lib/shared/widgets/glass_device_card.dart`, `lib/features/splash/splash_screen.dart`, `lib/features/dashboard/dashboard_screen.dart`, `lib/features/devices/devices_screen.dart`, `lib/features/settings/settings_screen.dart`.

---

## 5. طريقة التشغيل
1. **تشغيل Backend**:
   ```bash
   cd server
   npm install
   npm start
   ```
   (يعمل تلقائياً مع PostgreSQL عند ضبط `DATABASE_URL` في `server/.env`، أو عبر `pg-mem` تلقائياً إذا لم تتوفر خدمة PostgreSQL محلياً).
2. **تشغيل Flutter**:
   ```bash
   flutter pub get
   flutter run
   ```

---

## 6. متطلبات تجربة الأجهزة الفعلية (Phase 02+)
- ربط بوابة IoT / MQTT / ESP32 لإرسال قراءات حقيقية إلى `POST /api/devices/readings` مع `data_source: "real"`.
- تشغيل خادم PostgreSQL فعلي أو Docker PostgreSQL وتعيين `DATABASE_URL` في `server/.env`.
- تعيين مفتاح `OPENROUTER_API_KEY` فعّال في `server/.env` لتفعيل OpenRouter السحابي.
