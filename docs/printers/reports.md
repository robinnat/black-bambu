# Trial reports

Written for the tests and `tools/fake_printer.py`. **Everything is invented**: no real serial number, no real name, no real chip. The shape comes from the sources named under each report (abbreviations and commits: `MODELS.md`), the values are ours.

`InventedReports.swift` reads the reports here: changing a report or a title changes the tests.

## How to use them

- Each block is the content of the `print` object. Add the common fields below to it, except in partial messages (`"msg": 1`), which are sent as they are after the full report they name.
- In the fake printer: `FULL.update(common)` then `FULL.update(block)`, after emptying the fields of another model (`device`, `vir_slot`, `vt_tray`, `ams`, `cfg`, `fun`, `aux`, `stat`).
- Made-up serial number: the start of the model, then `00A000000001`. Example: `22E00A000000001`.
- How numbers are written: `MODELS.md`, section 3 (double integer, place).

### Common fields

```json
{
 "command": "push_status",
 "msg": 0,
 "print_error": 0,
 "hms": [],
 "spd_lvl": 2,
 "wifi_signal": "-50dBm",
 "gcode_state": "RUNNING",
 "stg_cur": 0,
 "mc_percent": 30,
 "mc_remaining_time": 60,
 "layer_num": 40,
 "total_layer_num": 200,
 "subtask_name": "Trial",
 "gcode_file": "",
 "task_id": "0"
}
```

Source: public report of an A1 (ha), and the fields a real A1 mini sends.

## `a1-ams-lite`: A1 and A1 mini, AMS lite, old firmware

Announced code `N2S`, serial number `03900A000000001`.

```json
{
 "nozzle_temper": 219.6,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "chamber_temper": 5,
 "cooling_fan_speed": "15",
 "nozzle_diameter": "0.4",
 "nozzle_type": "stainless_steel",
 "home_flag": 128,
 "ams": {
  "ams": [
   {
    "id": "0",
    "humidity": "5",
    "temp": "0.0",
    "tray": [
     {"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"},
     {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "000000FF"},
     {"id": "2", "state": 11, "tray_type": "PETG", "tray_color": "C8102EFF"},
     {"id": "3", "state": 10}
    ]
   }
  ],
  "ams_exist_bits": "1",
  "tray_exist_bits": "7",
  "tray_now": "2"
 },
 "vt_tray": {"id": "254", "tray_type": "", "tray_color": "00000000"}
}
```

**What the app must read in it**
- AMS lite; slot 3 active, PETG C8102E; slot 4 empty; no humidity, no chamber.
- Nozzle 219.6 / 220; bed 60 / 60; fan 100%; nozzle 0.4 mm, stainless steel.

**Sources**: Same fields as a public report of an A1 (ha). Type: BS `DevFilaSystem.cpp` l.1472-1476.

## `p1s-old-ams`: P1P and P1S, ordinary AMS, old firmware

Announced code `C12`, serial number `01P00A000000001`.

```json
{
 "nozzle_temper": 219.8,
 "nozzle_target_temper": 220,
 "bed_temper": 55.2,
 "bed_target_temper": 55,
 "chamber_temper": 5,
 "cooling_fan_speed": "15",
 "big_fan1_speed": "5",
 "big_fan2_speed": "0",
 "nozzle_diameter": "0.4",
 "nozzle_type": "hardened_steel",
 "home_flag": 128,
 "ams": {
  "ams": [
   {
    "id": "0",
    "humidity": "3",
    "temp": "0.0",
    "tray": [
     {"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"},
     {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "1F4E9EFF"},
     {"id": "2", "state": 10},
     {"id": "3", "state": 11, "tray_type": "PETG", "tray_color": "000000FF"}
    ]
   }
  ],
  "ams_exist_bits": "1",
  "tray_exist_bits": "b",
  "tray_now": "1"
 },
 "vt_tray": {"id": "254", "tray_type": "", "tray_color": "00000000"}
}
```

**What the app must read in it**
- **AMS**, not AMS lite; humidity level 3; slot 2 active, PLA 1F4E9E; no chamber (the 5 is not a measure).

**Sources**: Shape of the AMS without `info`, `temp` at 0.0 and a level only: public report of a P1P (ha). Rule: BS `DevFilaSystem.cpp` l.1472-1476.

## `x1c-three-ams`: recent X1 Carbon, three kinds of AMS

Announced code `BL-P001`, serial number `00M00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "0",
 "aux": "0",
 "stat": "0",
 "home_flag": 8388736,
 "nozzle_temper": 250.0,
 "nozzle_target_temper": 250,
 "bed_temper": 80.0,
 "bed_target_temper": 80,
 "cooling_fan_speed": "6",
 "big_fan1_speed": "0",
 "big_fan2_speed": "3",
 "fan_gear": 3342438,
 "nozzle_diameter": "0.4",
 "nozzle_type": "hardened_steel",
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1001",
    "humidity": "4",
    "humidity_raw": "22",
    "temp": "24.5",
    "dry_time": 0,
    "tray": [
     {"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"},
     {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "000000FF"},
     {"id": "2", "state": 10},
     {"id": "3", "state": 11, "tray_type": "PLA", "tray_color": "E8743BFF"}
    ]
   },
   {
    "id": "1",
    "info": "1023",
    "humidity": "4",
    "humidity_raw": "15",
    "temp": "55.0",
    "dry_time": 310,
    "dry_setting": {"dry_filament": "PETG", "dry_temperature": 55, "dry_duration": 8},
    "tray": [{"id": "0", "state": 11, "tray_type": "PETG", "tray_color": "1F4E9EFF"}, {"id": "1", "state": 11, "tray_type": "PETG", "tray_color": "2E7D32FF"}, {"id": "2", "state": 10}, {"id": "3", "state": 10}]
   },
   {"id": "128", "info": "1004", "humidity": "0", "humidity_raw": "12", "temp": "26.0", "dry_time": 0, "tray": [{"id": "0", "state": 11, "tray_type": "PC", "tray_color": "C0C0C0FF"}]}
  ],
  "ams_exist_bits": "13",
  "tray_exist_bits": "1003b",
  "tray_now": "128"
 },
 "vir_slot": [{"id": "255", "tray_type": "", "tray_color": "00000000"}],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 5242960}, "state": 2},
  "ctc": {"info": {"temp": 41}, "state": 0},
  "extruder": {"state": 1, "info": [{"id": 0, "info": 78, "temp": 16384250, "snow": 32768, "star": 32768, "spre": 32768, "hnow": 0, "stat": 0}]},
  "nozzle": {"exist": 1, "state": 0, "info": [{"id": 0, "diameter": 0.4, "type": "HX01", "wear": 0, "tm": 0}]}
 }
}
```

**What the app must read in it**
- Modules A (AMS, level 4), B (AMS 2 Pro, 15%, **drying PETG at 55 °C, 5 h 10 left**), HT-A (12%) which feeds the nozzle: PC C0C0C0.
- Door open (`home_flag` bit 23); chamber 41 °C; fans: part 40%, chamber 20%.

**Sources**: `info`, `dry_time`, `dry_setting`: BS `DevFilaSystem.cpp` l.1441-1610. `home_flag`: ha `pybambu/models.py` l.4186-4204. `fan_gear`: BS `DevFan.cpp` l.128-134.

## `p2s`: P2S, air duct

Announced code `N7`, serial number `22E00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "800000",
 "home_flag": 128,
 "nozzle_temper": 220.0,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "10",
 "big_fan1_speed": "0",
 "big_fan2_speed": "0",
 "fan_gear": 142,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HH01",
 "mapping": [1],
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1003",
    "humidity": "5",
    "humidity_raw": "16",
    "temp": "31.4",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"}, {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "C8102EFF"}, {"id": "2", "state": 10}, {"id": "3", "state": 10}]
   }
  ],
  "ams_exist_bits": "1",
  "tray_exist_bits": "3",
  "tray_now": "1"
 },
 "vir_slot": [{"id": "255", "tray_type": "PLA", "tray_color": "000000FF"}],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "ctc": {"info": {"temp": 38}, "state": 0},
  "airduct": {
   "modeCur": 0,
   "subMode": 0,
   "modeList": [{"modeId": 0, "ctrl": [16, 32, 160], "off": []}, {"modeId": 1, "ctrl": [16, 32], "off": [160]}],
   "parts": [{"id": 16, "func": 0, "state": 90, "range": 6553600}, {"id": 32, "func": 6, "state": 0, "range": 6553600}, {"id": 160, "func": 5, "state": 40, "range": 6553600}]
  },
  "extruder": {"state": 1, "info": [{"id": 0, "info": 78, "temp": 14418140, "snow": 1, "star": 1, "spre": 1, "hnow": 0, "stat": 0}]},
  "nozzle": {"exist": 1, "state": 0, "info": [{"id": 0, "diameter": 0.4, "type": "HH01", "wear": 0, "tm": 0}]}
 }
}
```

**What the app must read in it**
- Part fan **90%** (air duct), second auxiliary fan 40%; door open (`stat` bit 23); chamber 38 °C.
- Nozzle 0.4 mm, hardened steel, high flow (`HH01`); AMS 2 Pro, slot 2 active, PLA C8102E.

**Sources**: `airduct`: BS `DevFan.cpp` l.178-232, names in `N7.json`. `stat`: BS `DeviceManager.cpp` l.4947-4950. `type`: BS `DevNozzleSystem.cpp` l.853-868.

## `a2l`: A2L, AMS and AMS lite together

Announced code `N9`, serial number `26A00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "0",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 219.7,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "chamber_temper": 5,
 "cooling_fan_speed": "15",
 "fan_gear": 255,
 "nozzle_diameter": "0.4",
 "nozzle_type": "stainless_steel",
 "mapping": [4098],
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1001",
    "humidity": "4",
    "humidity_raw": "24",
    "temp": "23.9",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"}, {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "000000FF"}, {"id": "2", "state": 10}, {"id": "3", "state": 10}]
   },
   {
    "id": "16",
    "info": "30001005",
    "humidity": "5",
    "humidity_raw": "0",
    "temp": "0.0",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 10}, {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "E8743BFF"}, {"id": "2", "state": 11, "tray_type": "PLA", "tray_color": "1F4E9EFF"}, {"id": "3", "state": 10}]
   }
  ],
  "ams_exist_bits": "1001",
  "tray_exist_bits": "6000003",
  "tray_now": "255"
 },
 "vir_slot": [{"id": "255", "tray_type": "", "tray_color": "00000000"}],
 "ipcam": {"ipcam_dev": "1"},
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "airduct": {"parts": [{"id": 16, "func": 0, "state": 100, "range": 6553600}]},
  "extruder": {"state": 1, "info": [{"id": 0, "info": 14, "temp": 14418140, "snow": 4098, "star": 4098, "spre": 4098, "hnow": 0, "stat": 0}]},
  "nozzle": {"exist": 1, "state": 0, "info": [{"id": 0, "diameter": 0.4, "type": "HA00", "wear": 0, "tm": 0}]}
 }
}
```

**What the app must read in it**
- Name A2L, drawing of an open frame machine, JPEG camera allowed. AMS (A) and AMS lite (B, module 16); slot B3 active, PLA 1F4E9E.
- No humidity for the AMS lite; no chamber.

**Sources**: Type 5 and bits 12 and 24: BS `DevFilaSystem.cpp` l.358-375 and l.661. Module 16: public report of an A2L (ha).

## `a2l-lite-unplugged`: Partial message, to send after `a2l`

```json
{"command": "push_status", "msg": 1, "ams": {"ams_exist_bits": "1", "tray_exist_bits": "3"}}
```

**What the app must read in it**
- The AMS lite disappears, the AMS stays with its two spools.

**Sources**: Bits: BS `DevFilaSystem.cpp` l.645-675. That the A2L sends this message alone is an assumption.

## `x2d`: X2D, two nozzles of different diameters

Announced code `N6`, serial number `20P00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 220.0,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "10",
 "big_fan1_speed": "1",
 "big_fan2_speed": "11",
 "fan_gear": 12460475,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HS01",
 "mapping": [1, 65280],
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1103",
    "humidity": "5",
    "humidity_raw": "14",
    "temp": "29.0",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"}, {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "C8102EFF"}, {"id": "2", "state": 10}, {"id": "3", "state": 10}]
   }
  ],
  "ams_exist_bits": "1",
  "tray_exist_bits": "3",
  "tray_now": "1"
 },
 "vir_slot": [{"id": "255", "tray_type": "PVA", "tray_color": "F5F5DCFF"}, {"id": "254", "tray_type": "", "tray_color": "00000000"}],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "ctc": {"info": {"temp": 3276844}, "state": 0},
  "extruder": {
   "state": 274,
   "info": [{"id": 0, "info": 1102, "temp": 11141271, "snow": 65280, "star": 65280, "spre": 65280, "hnow": 0, "stat": 0}, {"id": 1, "info": 1102, "temp": 14418140, "snow": 1, "star": 1, "spre": 1, "hnow": 1, "stat": 0}]
  },
  "nozzle": {"exist": 3, "state": 0, "info": [{"id": 0, "diameter": 0.6, "type": "HS00", "wear": 0, "tm": 0}, {"id": 1, "diameter": 0.4, "type": "HS01", "wear": 0, "tm": 0}]}
 }
}
```

**What the app must read in it**
- Left (`id` 1): 220 / 220, working, AMS slot 2, PLA C8102E, 0.4 mm hardened steel.
- Right (`id` 0): **151 / 170**, external spool PVA F5F5DC, 0.6 mm stainless steel.
- AMS linked to the left nozzle; chamber 44 / 50 °C.

**Sources**: BS `DevExtruderSystem.cpp` l.408-501, `DevNozzleSystem.cpp` l.1109-1303, `N6.json`. Link between module and nozzle: BS `DevFilaSystem.cpp` l.1441-1467.

## `h2d`: H2D and H2D Pro, two nozzles

Announced code `O1D`, serial number `09400A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 180.0,
 "nozzle_target_temper": 180,
 "bed_temper": 70.0,
 "bed_target_temper": 70,
 "cooling_fan_speed": "14",
 "fan_gear": 240,
 "nozzle_diameter": "0.4",
 "nozzle_type": "stainless_steel",
 "mapping": [2, 32768],
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1003",
    "humidity": "5",
    "humidity_raw": "18",
    "temp": "28.0",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 10}, {"id": "1", "state": 10}, {"id": "2", "state": 11, "tray_type": "PETG", "tray_color": "000000FF"}, {"id": "3", "state": 10}]
   },
   {"id": "128", "info": "1104", "humidity": "0", "humidity_raw": "9", "temp": "30.0", "dry_time": 0, "tray": [{"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"}]}
  ],
  "ams_exist_bits": "11",
  "tray_exist_bits": "10004",
  "tray_now": "2"
 },
 "vir_slot": [{"id": "255", "tray_type": "TPU", "tray_color": "9B9EA0FF"}, {"id": "254", "tray_type": "", "tray_color": "00000000"}],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 4587590}, "state": 2},
  "ctc": {"info": {"temp": 36}, "state": 0},
  "airduct": {"modeCur": 0, "parts": [{"id": 16, "func": 0, "state": 100, "range": 6553600}, {"id": 32, "func": 1, "state": 0, "range": 6553600}, {"id": 48, "func": 2, "state": 30, "range": 6553600}]},
  "extruder": {"state": 2, "info": [{"id": 0, "info": 78, "temp": 16711935, "snow": 2, "star": 2, "spre": 2, "hnow": 0, "stat": 0}, {"id": 1, "info": 78, "temp": 11796660, "snow": 32768, "star": 32768, "spre": 32768, "hnow": 1, "stat": 0}]},
  "nozzle": {"exist": 3, "state": 0, "info": [{"id": 0, "diameter": 0.4, "type": "HS01", "wear": 0, "tm": 0}, {"id": 1, "diameter": 0.4, "type": "HH01", "wear": 0, "tm": 0}]}
 }
}
```

**What the app must read in it**
- Right: 255 / 255, working, AMS 2 Pro slot 3, PETG 000000. Left: 180 / 180, AMS HT, PLA FFFFFF, high flow.
- Filament 1 of the file = module 0 place 2; filament 2 = AMS HT (`mapping`). Right external spool: TPU, not in use.
- Here `nozzle_temper` gives the LEFT nozzle, as in a public report of an H2D: do not use it.
- Same report with O1E and 239 for the H2D Pro.

**Sources**: As for the X2D. `mapping`: BS `DeviceManager.cpp` l.4922-4930.

## `h2d-nozzle-change`: Partial message, to send after `h2d`

```json
{"command": "push_status", "msg": 1, "stg_cur": 4, "device": {"extruder": {"state": 498}}}
```

**What the app must read in it**
- "Changing nozzle"; BOTH temperatures stay as they are: 255 / 255 on the right, 180 / 180 on the left. Last known nozzle: the right one.

**Sources**: Bits 4-7 at 15 and 8-11 = next nozzle: BS `DevExtruderSystem.cpp` l.420-430. `nozzle_temper` equal to the other nozzle: seen in two public reports, H2D and X2D (ha).

## `h2c`: H2C, rack of 6 toolheads

Announced code `O1C`, serial number `31B00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000000000001000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 220.0,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "15",
 "fan_gear": 255,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HS01-0.4",
 "mapping": [0, 1, 65024],
 "ams": {
  "ams": [
   {
    "id": "0",
    "info": "1003",
    "humidity": "4",
    "humidity_raw": "21",
    "temp": "27.0",
    "dry_time": 0,
    "tray": [{"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "C8102EFF"}, {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"}, {"id": "2", "state": 10}, {"id": "3", "state": 10}]
   }
  ],
  "ams_exist_bits": "1",
  "tray_exist_bits": "3",
  "tray_now": "0"
 },
 "vir_slot": [{"id": "255", "tray_type": "", "tray_color": "00000000"}, {"id": "254", "tray_type": "PETG", "tray_color": "000000FF"}],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "ctc": {"info": {"temp": 35}, "state": 0},
  "holder": {"info": 1, "info2": 1, "job": 0, "pos": 3, "stat": 0, "step": [0]},
  "extruder": {"state": 2, "info": [{"id": 0, "info": 78, "temp": 14418140, "snow": 0, "star": 0, "spre": 0, "hnow": 0, "stat": 0}, {"id": 1, "info": 78, "temp": 40, "snow": 65024, "star": 65024, "spre": 65024, "hnow": 1, "stat": 0}]},
  "nozzle": {
   "exist": 3080195,
   "state": 0,
   "src_id": 20,
   "tar_id": 20,
   "info": [
    {"id": 0, "diameter": 0.4, "type": "HS01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "GFA00", "color_m": "C8102EFF"},
    {"id": 1, "diameter": 0.4, "type": "HS01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "", "color_m": "00000000"},
    {"id": 16, "diameter": 0.4, "type": "HS01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "GFA00", "color_m": "FFFFFFFF"},
    {"id": 17, "diameter": 0.4, "type": "HH01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "", "color_m": "00000000"},
    {"id": 18, "diameter": 0.6, "type": "HS01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "", "color_m": "00000000"},
    {"id": 19, "diameter": 0.2, "type": "HS00", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "", "color_m": "00000000"},
    {"id": 21, "diameter": 0.8, "type": "HS01", "wear": 0.0, "tm": 350, "stat": 0, "fila_id": "", "color_m": "00000000"}
   ]
  }
 }
}
```

**What the app must read in it**
- Right: 220 / 220, working, AMS 2 Pro slot 1, PLA C8102E. Left: 40 °C, no target, external spool PETG 000000.
- Rack: place 1 = 0.4 mm (white PLA), 2 = 0.4 high flow, 3 = 0.6, 4 = 0.2 stainless steel, **5 = empty, its toolhead is mounted on the right**, 6 = 0.8.

**Sources**: `holder`, `id` 16 to 21 and `exist`: BS `DevNozzleRack.cpp` l.195-221, `DevNozzleSystem.cpp` l.1109-1303. `src_id` and `tar_id`: shape of a public report of an H2C (ha).

## `h3c`: H3C, tool holder 2 on its external spool

Announced code `N10`, serial number `32X00A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 221.0,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "15",
 "fan_gear": 255,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HS01-0.4",
 "mapping": [8192, 65024, 8194],
 "ams": {
  "ams": [
   {
    "id": "32",
    "info": "6",
    "zone_info": [
     {"zone_id": 0, "zone_slots": [5, 7], "info": "26", "humidity": "5", "humidity_raw": "12", "temp": "65.0", "dry_time": 95, "dry_setting": {"dry_filament": "TPU", "dry_temperature": 65, "dry_duration": 8}},
     {"zone_id": 1, "zone_slots": [0, 1, 2, 3, 4, 6, 8], "info": "6", "humidity": "3", "humidity_raw": "35", "temp": "24.0", "dry_time": 0}
    ],
    "tray": [
     {"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"},
     {"id": "1", "state": 10},
     {"id": "2", "state": 11, "tray_type": "PLA", "tray_color": "1F4E9EFF"},
     {"id": "3", "state": 10},
     {"id": "4", "state": 10},
     {"id": "5", "state": 10},
     {"id": "6", "state": 10},
     {"id": "7", "state": 10},
     {"id": "8", "state": 10}
    ]
   }
  ],
  "ams_exist_bits": "2000",
  "tray_exist_bits": "50000000",
  "tray_now": "255"
 },
 "vir_slot": [
  {"id": "255", "tray_type": "PETG", "tray_color": "2E7D32FF"},
  {"id": "254", "tray_type": "PLA", "tray_color": "E8743BFF"},
  {"id": "253", "tray_type": "", "tray_color": "00000000"},
  {"id": "252", "tray_type": "", "tray_color": "00000000"},
  {"id": "251", "tray_type": "", "tray_color": "00000000"},
  {"id": "250", "tray_type": "", "tray_color": "00000000"},
  {"id": "249", "tray_type": "", "tray_color": "00000000"},
  {"id": "248", "tray_type": "TPU", "tray_color": "9B9EA0FF", "tray_diameter": "2.85"},
  {"id": "247", "tray_type": "", "tray_color": "00000000"}
 ],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "ctc": {"info": {"temp": 33}, "state": 0},
  "holder": {"info": 1, "info2": 16355, "job": 0, "pos": 2, "stat": 0, "step": [0]},
  "extruder": {"state": 1, "info": [{"id": 0, "info": 1547, "temp": 14418141, "snow": 65024, "star": 65024, "spre": 65024, "hnow": 0, "stat": 0}]},
  "nozzle": {
   "exist": 33357825,
   "hc": 511,
   "state": 0,
   "src_id": 17,
   "tar_id": 17,
   "info": [
    {"id": 16, "addr_id": 0, "diameter": 0.4, "type": "HS01", "temp": 28, "snow": 8192, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "FFFFFFFF", "fila_id": "GFA00", "p_t": 0, "c_t": 0},
    {"id": 0, "addr_id": 1, "diameter": 0.4, "type": "HS01", "temp": 14418141, "snow": 65024, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "E8743BFF", "fila_id": "GFA00", "p_t": 0, "c_t": 0},
    {"id": 18, "addr_id": 2, "diameter": 0.4, "type": "HS01", "temp": 9830550, "snow": 8194, "stat": 176, "wear": 0.0, "tm": 350, "color_m": "1F4E9EFF", "fila_id": "GFA00", "p_t": 0, "c_t": 0},
    {"id": 19, "addr_id": 3, "diameter": 0.6, "type": "HH01", "temp": 27, "snow": 65023, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 20, "addr_id": 4, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 64511, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 21, "addr_id": 5, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 64255, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 22, "addr_id": 6, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 63999, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 23, "addr_id": 7, "diameter": 0.4, "type": "HT01", "temp": 26, "snow": 63488, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "9B9EA0FF", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 24, "addr_id": 8, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 63487, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0}
   ]
  }
 }
}
```

**What the app must read in it**
- **Tool holder 2** taken, 221 / 220, its external spool: **PLA E8743B**. Not the PETG 2E7D32, which is the one of tool holder 1.
- Tool holder 3 put away and kept at 150 / 150; number 8 is the 2.85 mm one, TPU. 9 external spools, from 255 to 247.
- AMS 3H: places 1 and 3 full; air of the module 35%; places 6 and 8 drying at 65 °C, 1 h 35 left.
- Grams: filament 1 = place 1 of the module, 2 = external spool of tool holder 2, 3 = place 3.

**Sources**: Shape of a public report of an H3C (ha), values changed. Number 255 - n: BS `DevFilaSystem.cpp` l.194-216. `stat`, `temp`, `snow`: BS `DevNozzleSystem.cpp` l.1195-1257.

## `p3c-composed`: P3C, AMS 3P and optional dryer (composed, never seen for real)

Announced code `N11`, serial number `33100A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 220.0,
 "nozzle_target_temper": 220,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "15",
 "fan_gear": 255,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HS01-0.4",
 "mapping": [8451],
 "ams": {
  "ams": [
   {
    "id": "33",
    "info": "7",
    "humidity": "4",
    "humidity_raw": "28",
    "temp": "25.0",
    "dry_time": 0,
    "tray": [
     {"id": "0", "state": 11, "tray_type": "PLA", "tray_color": "FFFFFFFF"},
     {"id": "1", "state": 11, "tray_type": "PLA", "tray_color": "000000FF"},
     {"id": "2", "state": 11, "tray_type": "PLA", "tray_color": "C8102EFF"},
     {"id": "3", "state": 11, "tray_type": "PLA", "tray_color": "1F4E9EFF"},
     {"id": "4", "state": 10},
     {"id": "5", "state": 10},
     {"id": "6", "state": 10}
    ]
   }
  ],
  "ams_exist_bits": "4000",
  "tray_exist_bits": "1e000000000",
  "tray_now": "255"
 },
 "vir_slot": [
  {"id": "255", "tray_type": "", "tray_color": "00000000"},
  {"id": "254", "tray_type": "", "tray_color": "00000000"},
  {"id": "253", "tray_type": "", "tray_color": "00000000"},
  {"id": "252", "tray_type": "", "tray_color": "00000000"},
  {"id": "251", "tray_type": "", "tray_color": "00000000"},
  {"id": "250", "tray_type": "", "tray_color": "00000000"},
  {"id": "249", "tray_type": "", "tray_color": "00000000"}
 ],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "holder": {"info": 1, "info2": 4069, "job": 0, "pos": 2, "stat": 0, "step": [0]},
  "ht": {"temp_cur": 55, "temp_tar": 55, "humidity_level": 4, "humidity_raw": 19, "total_time": 480, "remain_time": 200, "state": 137, "filament": "PETG"},
  "extruder": {"state": 1, "info": [{"id": 0, "info": 1547, "temp": 14418140, "snow": 8451, "star": 8451, "spre": 8451, "hnow": 0, "stat": 0}]},
  "nozzle": {
   "exist": 1507329,
   "hc": 31,
   "state": 0,
   "src_id": 19,
   "tar_id": 19,
   "info": [
    {"id": 16, "addr_id": 0, "diameter": 0.4, "type": "HS01", "temp": 26, "snow": 8448, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 17, "addr_id": 1, "diameter": 0.4, "type": "HS01", "temp": 26, "snow": 8449, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 18, "addr_id": 2, "diameter": 0.4, "type": "HS01", "temp": 26, "snow": 8450, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 0, "addr_id": 3, "diameter": 0.4, "type": "HS01", "temp": 14418140, "snow": 8451, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 20, "addr_id": 4, "diameter": 0.4, "type": "HS01", "temp": 26, "snow": 8452, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0}
   ]
  }
 }
}
```

**What the app must read in it**
- Tool holder 4 taken, 220 / 220, place 4 of the AMS 3P, PLA 1F4E9E. 5 tool holders fitted out of 7 (`hc` = 31).
- AMS 3P 28%; dryer at 55 °C, 3 h 20 left.

**Sources**: Official code only: BS `DevFilaSystem.cpp` (type 7, bits 14 and 37), `DevDryer.cpp` l.75-99, `DevNozzleRack.cpp`. Module 33: given by ha, which has no real report either.

## `p3c-no-ams-composed`: P3C without a module, tool holder 3 (composed, never seen for real)

Announced code `N11`, serial number `33100A000000001`.

```json
{
 "cfg": "20000",
 "fun": "1000",
 "aux": "0",
 "stat": "0",
 "home_flag": 128,
 "nozzle_temper": 240.0,
 "nozzle_target_temper": 240,
 "bed_temper": 60.0,
 "bed_target_temper": 60,
 "cooling_fan_speed": "15",
 "fan_gear": 255,
 "nozzle_diameter": "0.4",
 "nozzle_type": "HS01-0.4",
 "mapping": [64768],
 "ams": {"ams": [], "ams_exist_bits": "0", "tray_exist_bits": "0", "tray_now": "255"},
 "vir_slot": [
  {"id": "255", "tray_type": "PETG", "tray_color": "2E7D32FF"},
  {"id": "254", "tray_type": "PLA", "tray_color": "E8743BFF"},
  {"id": "253", "tray_type": "ABS", "tray_color": "C8102EFF"},
  {"id": "252", "tray_type": "", "tray_color": "00000000"},
  {"id": "251", "tray_type": "", "tray_color": "00000000"},
  {"id": "250", "tray_type": "", "tray_color": "00000000"},
  {"id": "249", "tray_type": "", "tray_color": "00000000"},
  {"id": "248", "tray_type": "TPU", "tray_color": "9B9EA0FF", "tray_diameter": "2.85"},
  {"id": "247", "tray_type": "", "tray_color": "00000000"}
 ],
 "device": {
  "type": 1,
  "bed": {"info": {"temp": 3932220}, "state": 2},
  "ctc": {"info": {"temp": 33}, "state": 0},
  "holder": {"info": 1, "info2": 4069, "job": 0, "pos": 2, "stat": 0, "step": [0]},
  "extruder": {"state": 1, "info": [{"id": 0, "info": 1547, "temp": 15728880, "snow": 64768, "star": 64768, "spre": 64768, "hnow": 0, "stat": 0}]},
  "nozzle": {
   "exist": 8060929,
   "hc": 127,
   "state": 0,
   "src_id": 18,
   "tar_id": 18,
   "info": [
    {"id": 16, "addr_id": 0, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 65535, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 17, "addr_id": 1, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 65279, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 0, "addr_id": 2, "diameter": 0.4, "type": "HS01", "temp": 15728880, "snow": 64768, "stat": 160, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 19, "addr_id": 3, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 64767, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 20, "addr_id": 4, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 64511, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 21, "addr_id": 5, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 64255, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0},
    {"id": 22, "addr_id": 6, "diameter": 0.4, "type": "HS01", "temp": 27, "snow": 63999, "stat": 0, "wear": 0.0, "tm": 350, "color_m": "00000000", "fila_id": "", "p_t": 0, "c_t": 0}
   ]
  }
 }
}
```

**What the app must read in it**
- Tool holder 3 taken, 240 / 240, its external spool (253): **ABS C8102E**.
- **No gram withdrawn** from a PETG 2E7D32 spool of the library: that is the one of tool holder 1.

**Sources**: Same fields as `h3c`. That a P3C may announce no module is not confirmed.

## `p1s-ht`: recent P1S, AMS and AMS HT, preparation

Announced code `C12`, serial number `01P00A000000001`.

```json
{
 "stg_cur": 39,
 "layer_num": 0,
 "mc_percent": 0,
 "nozzle_temper": 150,
 "nozzle_target_temper": 150,
 "bed_temper": 60,
 "bed_target_temper": 60,
 "home_flag": 128,
 "ams": {
  "ams": [
   {"id": "0", "info": "1001", "humidity": "4", "humidity_raw": "24", "temp": "24.0", "tray": [{"id": "0", "tray_type": "PLA", "tray_color": "FFFFFFFF"}, {"id": "1"}, {"id": "2"}, {"id": "3"}]},
   {"id": "128", "info": "1004", "humidity": "0", "humidity_raw": "10", "temp": "25.0", "tray": [{"id": "0", "tray_type": "PETG", "tray_color": "000000FF"}]}
  ],
  "ams_exist_bits": "11",
  "tray_exist_bits": "10001",
  "tray_now": "255"
 }
}
```

**What the app must read in it**
- **Preparation** (stage 39, nozzle offset calibration), not "Printing". AMS (24%) and AMS HT (10%, PETG 000000).

**Sources**: Stages: BS `DeviceManager.cpp` l.134-297. Stage 39 is mostly used by machines with two nozzles: here, it stands for a stage the app does not know.

## `p1s-ht-removed`: Partial message, to send after `p1s-ht`

```json
{"command": "push_status", "msg": 1, "stg_cur": 50, "ams": {"tray_exist_bits": "1"}}
```

**What the app must read in it**
- Slot of the AMS HT **empty**. Stage 50: "Bed temperature", not "Cooling".

**Sources**: Bit 16: BS `DevFilaSystem.cpp` l.358-375. That the message arrives alone is an assumption.

## Names to try without a report

| Announced code | Serial number | Expected name | Shape | JPEG camera |
|---|---|---|---|---|
| N9 | 26A | A2L | open frame | yes |
| N6-V2 | 20P | X2D | enclosed | no |
| O1C2 | 31B | H2C | enclosed | no |
| O1E | 239 | H2D Pro | enclosed | no |
| N10 | 32X | H3C | enclosed | no |
| N11 | 331 | P3C | enclosed | no |
| (nothing) | 093 | H2S | enclosed | no |
| C11 | 01S | P1P | open enclosure | yes |
| N8 | 35F | N8, as it is | no printer drawing | no |

Source: BS `resources/printers/*.json`.

## Where each field comes from

| Field | Source |
|---|---|
| `nozzle_temper`, `bed_temper`, `chamber_temper`, `ctt` | BS `DeviceManager.cpp`, `DevChamber.cpp` l.30-31 |
| `cooling_fan_speed`, `big_fan1_speed`, `big_fan2_speed`, `fan_gear` | BS `DevFan.cpp` l.128-160 |
| `cfg`, `fun`, `aux`, `stat`, `mapping` | BS `DeviceManager.cpp` l.4772-4780, l.4865-4950 |
| `home_flag` | BS `DeviceManager.cpp`; bit 23: ha `pybambu/models.py` l.4186-4204 |
| `ams.ams[]`, `ams_exist_bits`, `tray_exist_bits`, `zone_info` | BS `DevFilaSystem.cpp` l.358-375, l.645-675, l.1418-1610 |
| `ams.ams[].tray[]` (`state`, `tray_type`, `tray_color`) | BS `DevFilaSystem.cpp` l.1662-1788 |
| `stg_cur` | BS `DeviceManager.cpp` l.134-300 |
| `ipcam.rtsp_url` | ha `pybambu/models.py` |
| `device.fila_switch` | BS `DevFilaSwitch.cpp` |
| `dry_time`, `dry_setting` | BS `DevDryer.cpp` |
| `ams.tray_now` | BS `DevExtruderSystem.cpp` l.366-395 |
| `vir_slot`, `vt_tray` | BS `DevFilaSystem.cpp` l.1296-1321 |
| `device.extruder` | BS `DevExtruderSystem.cpp` l.408-501 |
| `device.nozzle`, `nozzle_type`, `nozzle_diameter` | BS `DevNozzleSystem.cpp` l.853-868, l.1109-1303 |
| `device.holder` | BS `DevNozzleRack.cpp` l.195-221 |
| `device.airduct` | BS `DevFan.cpp` l.178-232 |
| `device.bed`, `device.ctc` | BS `DevBed.cpp`, `DevChamber.cpp` l.34-46 |
| `device.ht` | BS `DevDryer.cpp` l.75-99 |
| `wear`, `tm`, `fila_id`, `color_m`, `job`, `pos`, `step`, `func`, `range`, `ipcam_dev` | present in the public reports (ha); not needed by the tests |
