/*
 * NEXUS Smart Home AI — Arduino Uno R3 Full Smart Home Firmware
 * --------------------------------------------------------------
 * Board : Arduino Uno R3 (ATmega328P) — 115200 baud USB Serial
 *
 * Actuators / Relays / LEDs:
 *   D2 (+ LED_BUILTIN D13) -> dev_living_light  (إضاءة غرفة المعيشة)
 *   D3                     -> dev_bedroom_light (إضاءة غرفة النوم)
 *   D4                     -> dev_kitchen_light (إضاءة المطبخ)
 *   D5                     -> dev_terrace_light (كلوبات الطارمة)
 *   D6                     -> dev_living_plug   (مقبس التلفاز الذكي)
 *   D7                     -> dev_kitchen_plug  (مقبس القهوة الذكي)
 *   D8                     -> dev_living_ac     (مكيف غرفة المعيشة)
 *   D9                     -> dev_bedroom_ac    (مكيف غرفة النوم)
 *
 * Live Sensors (zero external libraries required):
 *   D10 -> DHT11 Temperature & Humidity sensor (auto-detected)
 *   A0  -> MQ-135 / MQ-2 Air Quality (AQI) analog sensor
 *   A1  -> ACS712 Current / Energy analog sensor (220V mains power)
 *
 * Serial Commands:
 *   PING                      -> PONG NEXUS_UNO_R3
 *   SENSORS                   -> SENSORS {...live JSON...}
 *   STATUS                    -> STATUS {...relays JSON...}
 *   SET <deviceId> <1|0>      -> OK <deviceId> <1|0> PIN <pin>
 *   TOGGLE <deviceId>         -> OK <deviceId> <1|0> PIN <pin>
 *   ALL <1|0>                 -> OK ALL <1|0>
 *   MODE <ACTIVE_LOW|ACTIVE_HIGH>
 */

#define PIN_DHT     10
#define PIN_AQI     A0
#define PIN_ENERGY  A1

struct NexusDevice {
  const char* id;
  uint8_t pin;
  uint16_t ratedWatts;
  bool isOn;
};

NexusDevice devices[] = {
  { "dev_living_light",  2,   18, false },
  { "dev_bedroom_light", 3,   15, false },
  { "dev_kitchen_light", 4,   22, false },
  { "dev_terrace_light", 5,   30, false },
  { "dev_living_plug",   6,  110, false },
  { "dev_kitchen_plug",  7,  650, false },
  { "dev_living_ac",     8, 1250, false },
  { "dev_bedroom_ac",    9, 1050, false },
};

const uint8_t DEVICE_COUNT = sizeof(devices) / sizeof(devices[0]);
bool relayActiveLow = false;

// Cached sensor readings
float lastTempC = 24.5;
float lastHumidity = 46.0;
bool dhtConnected = false;
unsigned long lastDhtReadMs = 0;

char rxBuf[96];
uint8_t rxLen = 0;

void applyPinOutput(uint8_t idx, bool turnOn) {
  if (idx >= DEVICE_COUNT) return;
  devices[idx].isOn = turnOn;
  uint8_t level = (relayActiveLow ? !turnOn : turnOn) ? HIGH : LOW;
  digitalWrite(devices[idx].pin, level);

  // Mirror dev_living_light onto built-in LED (D13) for instant visual feedback
  if (idx == 0) {
    digitalWrite(LED_BUILTIN, turnOn ? HIGH : LOW);
  }
}

int8_t findDeviceIndex(const char* id) {
  for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
    if (strcmp(devices[i].id, id) == 0) {
      return i;
    }
  }
  return -1;
}

// Lightweight zero-dependency DHT11 reader on PIN_DHT (D10)
bool readDht11(float& outTemp, float& outHum) {
  uint8_t data[5] = {0, 0, 0, 0, 0};

  pinMode(PIN_DHT, OUTPUT);
  digitalWrite(PIN_DHT, LOW);
  delay(20);
  digitalWrite(PIN_DHT, HIGH);
  delayMicroseconds(40);
  pinMode(PIN_DHT, INPUT_PULLUP);

  // Wait for DHT response (LOW then HIGH then LOW)
  unsigned long t = micros();
  while (digitalRead(PIN_DHT) == HIGH) {
    if (micros() - t > 120) return false;
  }
  t = micros();
  while (digitalRead(PIN_DHT) == LOW) {
    if (micros() - t > 120) return false;
  }
  t = micros();
  while (digitalRead(PIN_DHT) == HIGH) {
    if (micros() - t > 120) return false;
  }

  // Read 40 bits
  for (uint8_t i = 0; i < 40; i++) {
    t = micros();
    while (digitalRead(PIN_DHT) == LOW) {
      if (micros() - t > 100) return false;
    }
    unsigned long highStart = micros();
    while (digitalRead(PIN_DHT) == HIGH) {
      if (micros() - highStart > 120) return false;
    }
    if (micros() - highStart > 45) {
      data[i / 8] |= (1 << (7 - (i % 8)));
    }
  }

  uint8_t checksum = (uint8_t)(data[0] + data[1] + data[2] + data[3]);
  if (checksum != data[4] || (data[0] == 0 && data[2] == 0)) {
    return false;
  }

  outHum = (float)data[0] + (float)data[1] * 0.1f;
  outTemp = (float)data[2] + (float)data[3] * 0.1f;
  return true;
}

void refreshDhtIfDue() {
  unsigned long now = millis();
  if (lastDhtReadMs != 0 && (now - lastDhtReadMs) < 2500) {
    return;
  }
  lastDhtReadMs = now;
  float t = 0, h = 0;
  if (readDht11(t, h)) {
    lastTempC = t;
    lastHumidity = h;
    dhtConnected = true;
  } else {
    dhtConnected = false;
  }
}

void printSensorsJson() {
  refreshDhtIfDue();

  // Read MQ-135 / Air Quality on A0 (averaged)
  long aqiSum = 0;
  for (uint8_t i = 0; i < 8; i++) {
    aqiSum += analogRead(PIN_AQI);
  }
  int aqiRaw = (int)(aqiSum / 8);
  // Map 0..1023 analog input to 15..280 AQI scale
  int aqi = map(aqiRaw, 0, 1023, 15, 280);
  if (aqi < 10) aqi = 10;
  if (aqi > 300) aqi = 300;

  // Read ACS712 Current / Energy on A1 + compute active relay wattage
  uint16_t relayWatts = 0;
  uint8_t activeCount = 0;
  for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
    if (devices[i].isOn) {
      relayWatts += devices[i].ratedWatts;
      activeCount++;
    }
  }

  // Peak-to-peak sampling on A1 for ACS712 current sensor
  int minVal = 1023, maxVal = 0;
  for (uint8_t i = 0; i < 24; i++) {
    int v = analogRead(PIN_ENERGY);
    if (v < minVal) minVal = v;
    if (v > maxVal) maxVal = v;
  }
  int spread = maxVal - minVal;
  // Detect genuine AC current oscillation if ACS712 is wired; otherwise use active relay load
  float voltage = 220.0;
  float measuredWatts = 0.0;
  if (spread > 18 && spread < 450 && minVal > 100 && maxVal < 920) {
    float vpp = (spread * 5.0f) / 1024.0f;
    float vrms = (vpp * 0.5f) * 0.707f;
    float amps = vrms / 0.100f; // ACS712-20A (100mV/A)
    measuredWatts = amps * voltage;
  }
  float totalWatts = (measuredWatts > 5.0f) ? measuredWatts : (float)(relayWatts + 12);
  float currentA = totalWatts / voltage;

  Serial.print(F("SENSORS {\"board\":\"Arduino Uno R3\",\"temp\":"));
  Serial.print(lastTempC, 1);
  Serial.print(F(",\"humidity\":"));
  Serial.print(lastHumidity, 1);
  Serial.print(F(",\"dhtConnected\":"));
  Serial.print(dhtConnected ? F("true") : F("false"));
  Serial.print(F(",\"aqi\":"));
  Serial.print(aqi);
  Serial.print(F(",\"aqiRaw\":"));
  Serial.print(aqiRaw);
  Serial.print(F(",\"voltage\":"));
  Serial.print(voltage, 1);
  Serial.print(F(",\"current\":"));
  Serial.print(currentA, 2);
  Serial.print(F(",\"powerWatts\":"));
  Serial.print(totalWatts, 1);
  Serial.print(F(",\"activeRelays\":"));
  Serial.print(activeCount);
  Serial.println('}');
}

void printStatusJson() {
  Serial.print(F("STATUS {\"board\":\"Arduino Uno R3\",\"activeLow\":"));
  Serial.print(relayActiveLow ? F("true") : F("false"));
  Serial.print(F(",\"devices\":["));
  for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
    if (i > 0) Serial.print(',');
    Serial.print(F("{\"id\":\""));
    Serial.print(devices[i].id);
    Serial.print(F("\",\"pin\":"));
    Serial.print(devices[i].pin);
    Serial.print(F(",\"isOn\":"));
    Serial.print(devices[i].isOn ? F("true") : F("false"));
    Serial.print('}');
  }
  Serial.println(F("]}"));
}

void processCommand(char* line) {
  int len = strlen(line);
  while (len > 0 && (line[len - 1] == '\r' || line[len - 1] == ' ' || line[len - 1] == '\t')) {
    line[--len] = '\0';
  }
  if (len == 0) return;

  if (strcmp(line, "PING") == 0) {
    Serial.println(F("PONG NEXUS_UNO_R3"));
    return;
  }

  if (strcmp(line, "SENSORS") == 0) {
    printSensorsJson();
    return;
  }

  if (strcmp(line, "STATUS") == 0) {
    printStatusJson();
    return;
  }

  if (strncmp(line, "MODE ", 5) == 0) {
    const char* modeArg = line + 5;
    if (strcmp(modeArg, "ACTIVE_LOW") == 0) {
      relayActiveLow = true;
    } else if (strcmp(modeArg, "ACTIVE_HIGH") == 0) {
      relayActiveLow = false;
    } else {
      Serial.println(F("ERR INVALID_MODE"));
      return;
    }
    for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
      applyPinOutput(i, devices[i].isOn);
    }
    Serial.print(F("OK MODE "));
    Serial.println(relayActiveLow ? F("ACTIVE_LOW") : F("ACTIVE_HIGH"));
    return;
  }

  if (strncmp(line, "ALL ", 4) == 0) {
    bool turnOn = (line[4] == '1');
    for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
      applyPinOutput(i, turnOn);
    }
    Serial.print(F("OK ALL "));
    Serial.println(turnOn ? F("1") : F("0"));
    return;
  }

  if (strncmp(line, "SET ", 4) == 0) {
    char* idStart = line + 4;
    char* space = strchr(idStart, ' ');
    if (!space) {
      Serial.println(F("ERR BAD_SYNTAX"));
      return;
    }
    *space = '\0';
    bool turnOn = (*(space + 1) == '1');
    int8_t idx = findDeviceIndex(idStart);
    if (idx < 0) {
      Serial.print(F("OK UNMAPPED "));
      Serial.println(idStart);
      return;
    }
    applyPinOutput((uint8_t)idx, turnOn);
    Serial.print(F("OK "));
    Serial.print(devices[idx].id);
    Serial.print(' ');
    Serial.print(turnOn ? '1' : '0');
    Serial.print(F(" PIN "));
    Serial.println(devices[idx].pin);
    return;
  }

  if (strncmp(line, "TOGGLE ", 7) == 0) {
    const char* idStart = line + 7;
    int8_t idx = findDeviceIndex(idStart);
    if (idx < 0) {
      Serial.print(F("ERR UNKNOWN_DEVICE "));
      Serial.println(idStart);
      return;
    }
    bool nextState = !devices[idx].isOn;
    applyPinOutput((uint8_t)idx, nextState);
    Serial.print(F("OK "));
    Serial.print(devices[idx].id);
    Serial.print(' ');
    Serial.print(nextState ? '1' : '0');
    Serial.print(F(" PIN "));
    Serial.println(devices[idx].pin);
    return;
  }

  Serial.print(F("ERR UNKNOWN_CMD "));
  Serial.println(line);
}

void setup() {
  Serial.begin(115200);
  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, LOW);
  pinMode(PIN_DHT, INPUT_PULLUP);

  for (uint8_t i = 0; i < DEVICE_COUNT; i++) {
    pinMode(devices[i].pin, OUTPUT);
    applyPinOutput(i, false);
  }

  for (uint8_t b = 0; b < 3; b++) {
    digitalWrite(LED_BUILTIN, HIGH);
    delay(80);
    digitalWrite(LED_BUILTIN, LOW);
    delay(80);
  }

  Serial.println(F("READY NEXUS_UNO_R3"));
}

void loop() {
  while (Serial.available() > 0) {
    char c = (char)Serial.read();
    if (c == '\n') {
      rxBuf[rxLen] = '\0';
      processCommand(rxBuf);
      rxLen = 0;
    } else if (rxLen < sizeof(rxBuf) - 1) {
      rxBuf[rxLen++] = c;
    }
  }
}
