# NEXUS Smart Home AI

**NEXUS** is a full-simulation Android smart home mobile application built with **Flutter**, **Dart**, **Riverpod**, **SQLite**, and a **Node.js + Express** backend powered by **OpenRouter** (with a local mock AI fallback) for the intelligent assistant **AURA**.

## Key Features
- **100% Full Simulation**: Works completely without physical smart home hardware (ESP32, Arduino, MQTT, or real sensors).
- **Arabic RTL First + English LTR**: Dark Glassmorphism UI with Arabic default (`ar`) and English (`en`) support.
- **5 Default Rooms**: Living Room (غرفة المعيشة), Bedroom (غرفة النوم), Kitchen (المطبخ), Garage (الكراج), Terrace (الطارمة) + Add/Edit/Delete.
- **6 Device Types**: Smart Lights (RGB + brightness), Air Conditioner (Cool/Heat/Eco + fan), Smart Locks (with confirmation), Security Cameras (live sim + motion), Smart Plugs, Motion Sensors.
- **Realistic Simulation Engine**: Day/night cycles, weather (Sunny, Cloudy, Rainy, Stormy + optional Open-Meteo), temperature/humidity/AQI physics, speed controls (`x1, x2, x5, x10`).
- **Automation, Scenes & Schedules**: IF-THIS-THEN-THAT rules with anti-loop cooldown, 6 predefined scenes + custom scenes, daily/weekly/timer schedules.
- **AURA AI + Voice Control**: Natural language Arabic & English commands, Speech-to-Text, Text-to-Speech, safe tool validation, audit logging.
- **Energy Analytics & Diagnostics**: SQLite-backed `fl_chart` graphs, tariff cost estimation, developer diagnostics screen.

## Setup Instructions

### 1. Flutter App
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
APK output: `build/app/outputs/flutter-apk/app-debug.apk`

### 2. Node.js + Express AURA Backend
```bash
cd server
cp .env.example .env
# Optionally set OPENROUTER_API_KEY in .env (runs local_mock automatically if unset)
npm install
npm test
npm start
```
On the Android Emulator, the app connects to `http://10.0.2.2:3001` by default (configurable in Settings).
