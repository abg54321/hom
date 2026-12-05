# NEXUS Smart Home AI — ESP32 Firmware (`hardware/esp32`)

## Overview
This firmware connects an ESP32 device to the NEXUS Smart Home AI Backend and Mosquitto MQTT Broker using:
- **Trusted Pairing**: Redeems a one-time pairing token (`POST /api/hardware/pair/complete`) over HTTPS and stores the returned `deviceSecret` in ESP32 NVS (`Preferences`).
- **No Hardcoded Secrets**: `include/nexus_config.h` is excluded from Git; `deviceSecret` is never committed.
- **Authenticated MQTT + ACL**: Connects with per-device Mosquitto username/password (`esp32_*`), subscribes only to `nexus/<homeId>/<roomId>/<deviceId>/command`, and publishes authenticated `state` and `telemetry` messages containing `deviceId`, `homeId`, `hardwareId`, `deviceSecret`, `ts` (NTP UTC), and unique `nonce`.
- **Resilience**: Exponential backoff MQTT reconnect, LWT offline status, and safe handling of Wi-Fi/internet outages.

## Setup
1. Copy `include/nexus_config.example.h` to `include/nexus_config.h`.
2. Fill in Wi-Fi credentials, HTTPS Backend URL, MQTT broker details, and commissioning IDs.
3. Initiate pairing via `POST /api/hardware/pair/initiate` and set `NEXUS_PAIRING_TOKEN` for first boot (clear it after NVS saves `deviceSecret`).
4. Build & flash with PlatformIO:
   ```bash
   pio run -t upload
   pio device monitor
   ```
