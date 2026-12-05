# CODE AUDIT REPORT — NEXUS SMART HOME AI

**Developer**: SAADI  
**Audit Scope**: Complete Source Code Review (Flutter Client, Node.js Backend, PostgreSQL Migrations, MQTT, AURA AI, Auth, Developer Mode, Dependencies)  
**Date**: 2026-12-05

---

## 1. الملفات التي تمت مراجعتها
- **Flutter (`lib/`)**: `72` ملف Dart
- **Tests (`test/`, `integration_test/`)**: `3` ملفات Dart
- **Backend (`server/src/`, `server/tests/`)**: `50` ملف JavaScript
- **SQL Migrations (`server/src/db/migrations/`)**: `3` ملفات SQL
- **Configuration**: `pubspec.yaml`, `server/package.json`, `server/.env.example`, `android/app/build.gradle`, `android/build.gradle`, `android/app/src/main/AndroidManifest.xml`.

---

## 2. المشاكل المكتشفة والإصلاحات المنفذة

| # | الخطورة | التصنيف | الموقع | المشكلة | الإصلاح المنفذ |
|---|---------|---------|--------|---------|----------------|
| 1 | **HIGH** | Security (Improper Authorization) | `server/src/routes/aiRoutes.js` | `GET /api/ai/audit` كان متاحاً بدون مصادقة أو تحقق من الدور، ما قد يكشف سجل أوامر AI. | تم تقييده بـ `requireAuth` ودور `developer` فقط (`401`/`403` لغير المطورين) + إضافة اختبار. |
| 2 | **HIGH** | Security (Path Traversal) | `server/src/routes/devRoutes.js` & `backupService.js` | `POST /api/dev/backup/restore` كان يقبل `fullPath` عشوائياً من الطلب. | تم استبداله بـ `fileName` مع التحقق الصارم عبر `resolveSafeBackupPath()` ورفض أي مسار خارج مجلد النسخ الاحتياطية (`400`) + إضافة اختبار. |
| 3 | **MEDIUM** | Logic Error | `server/src/services/deviceService.js` | `recordDeviceReading` كان يستخدم تعرفة ثابتة (`0.12`) بدل قراءة تعرفة المنزل من `energy_tariffs`. | تم التعديل لقراءة `rate_per_kwh` من جدول `energy_tariffs` للمنزل. |
| 4 | **MEDIUM** | Memory Leak | `lib/features/ai_assistant/ai_assistant_screen.dart` | `TextEditingController _ctrl` لم يُغلق في `dispose()`. | تمت إضافة `dispose()` لإغلاق `_ctrl`. |
| 5 | **MEDIUM** | Backend Sync | `lib/providers/home_provider.dart` | `toggleDevice` لم يكن يرسل أمر التبديل إلى `BackendApiService` عند تسجيل الدخول. | تم ربط `toggleDevice` بـ `sendDeviceCommand` عند المصادقة. |
| 6 | **LOW** | Deprecation Info | `lib/core/services/voice_service.dart:54` | استخدام `localeId` في `speech_to_text` يصدر ملاحظة `deprecated_member_use`. | موثق للمراجعة مع التحديث القادم لحزمة `speech_to_text` (لا يؤثر على التشغيل). |

---

## 3. فحص الاعتماديات (`Dependencies Audit`)
- **`npm audit` (Backend)**: **`0` ثغرات** (`info: 0, low: 0, moderate: 0, high: 0, critical: 0`) عبر 168 حزمة.
- **`pubspec.yaml` (Flutter)**: لا توجد حزم مكسورة أو متعارضة؛ تم تخطي الترقية القسرية للحزم الرئيسية لتفادي كسر التوافق مع Gradle/Android SDK 36.

---

## 4. نتائج الاختبارات بعد الإصلاح
- **`flutter analyze`**: `0` أخطاء، `0` تحذيرات (ملاحظة `info` واحدة فقط في `voice_service.dart`).
- **`flutter test`**: **`7 / 7` passed**.
- **`cd server; npm test`**: **`16 / 16` passed** (بما فيها اختبارات الأمان الجديدة لمنع تكرار الثغرات).

---

## 5. حدود الفحص والمشاكل التي تحتاج تدخلاً يدوياً
- **حدود الفحص**:
  1. بيئة التطوير الحالية لا تحتوي على خادم PostgreSQL مستقل أو Mosquitto Broker مشغّل، لذا اختُبرت استعلامات SQL وRestore على `pg-mem`، وMQTT عبر الناقل المحلي ومكتبة `mqtt` بدون Broker فعلي.
  2. اختبار الميكروفون الفعلي (`STT/TTS`) و`GPS` الحقيقي يتطلبان هاتف أندرويد حقيقياً في الميدان.
- **ما يحتاج تدخلاً يدوياً قبل النشر**:
  1. توفير خادم **PostgreSQL** حقيقي وتعيين `DATABASE_URL` في `server/.env`.
  2. استبدال `OPENROUTER_API_KEY` بمفتاح OpenRouter صالح (المفتاح التجريبي السابق أعاد `401 User not found`).
  3. إنشاء `Release Keystore` لتوقيع Google Play وإلغاء `usesCleartextTraffic` بعد تفعيل `HTTPS`.
