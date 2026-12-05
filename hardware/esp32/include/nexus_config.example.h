#pragma once

// Copy this file to include/nexus_config.h (excluded from Git).
// NEVER commit real Wi-Fi passwords, pairing tokens, or device secrets.

#define NEXUS_WIFI_SSID       "YOUR_WIFI_SSID"
#define NEXUS_WIFI_PASSWORD   "YOUR_WIFI_PASSWORD"

// Backend HTTPS base URL (no trailing slash)
#define NEXUS_BACKEND_URL     "https://your-nexus-backend.example"

// MQTT Broker (TLS port 8883 in production, or 1883 in local isolated lab)
#define NEXUS_MQTT_HOST       "your-mqtt-broker.example"
#define NEXUS_MQTT_PORT       8883
#define NEXUS_MQTT_USE_TLS    true
#define NEXUS_MQTT_USER       "esp32_salon_001"
#define NEXUS_MQTT_PASS       "REPLACE_WITH_MOSQUITTO_USER_PASSWORD"

// Device identity assigned during commissioning
#define NEXUS_HOME_ID         "home_id_from_backend"
#define NEXUS_ROOM_ID         "room_id_from_backend"
#define NEXUS_DEVICE_ID       "dev_id_from_backend"
#define NEXUS_HARDWARE_ID     "esp32_c6_salon_001"

// Optional one-time pairing token for initial provisioning (cleared after pairing)
#define NEXUS_PAIRING_TOKEN   ""

// GPIO pin for relay/actuator (safe active-low/high configuration)
#define NEXUS_RELAY_PIN       2
#define NEXUS_TELEMETRY_MS    15000
