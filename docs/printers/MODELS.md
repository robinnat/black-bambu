# Bambu Lab printers, as the app sees them

Reports used by the tests: `reports.md`.

Facts only, in our own words, each with its source. No code was taken from there. "?" means not confirmed. Only the A1 mini was tried for real.

| Short name | Source, from the most to the least trusted |
|---|---|
| **BS** | the files of [Bambu Studio](https://github.com/bambulab/BambuStudio), commit `9d78c04` (21 December 2026). `Dev….cpp` files are in `src/slic3r/GUI/DeviceCore`, `DeviceManager.cpp` in `src/slic3r/GUI`, `<code>.json` in `resources/printers` |
| **web** | the [wiki](https://wiki.bambulab.com) and the product pages of Bambu Lab, read in the extracts of a search engine: open the page itself before relying on one |
| **ha** | [ha-bambulab](https://github.com/greghesp/ha-bambulab), commit `1d8cfb9` (MIT) |

## 1. The 16 models

| Model | Code | Serial number | Shape | Volume (mm) | Nozzles | Max nozzle / bed | External spools |
|---|---|---|---|---|---|---|---|
| A1 mini | N1 | 030 | open frame | 180 x 180 x 180 | 1 | 300 / 80 | 1 |
| A1 | N2S | 039 | open frame | 256 x 256 x 256 | 1 | 300 / 100 | 1 |
| A2L | N9 | 26A | **open frame** | 330 x 320 x 325 | 1 | 300 / 80 | 1 |
| P1P | C11 | 01S | **open** enclosure | 256 x 256 x 250 | 1 | 300 / 100 | 1 |
| P1S | C12 | 01P | enclosed | 256 x 256 x 250 | 1 | 300 / 100 | 1 |
| P2S | N7 | 22E | enclosed | 256 x 256 x 256 | 1 | 300 / 110 | 1 |
| P3C | N11 | 331 | enclosed | 256 x 256 x 260 | 7 tool holders (5 supplied) | 300 / 110 | 7, one per tool |
| X1 | BL-P002, 3DPrinter-X1 | 00W | enclosed | 256 x 256 x 250 | 1 | 300 / 110 or 120 | 1 |
| X1 Carbon | BL-P001, 3DPrinter-X1-Carbon | 00M | enclosed | 256 x 256 x 250 | 1 | 300 / 110 or 120 | 1 |
| X1E | C13 | 03W | enclosed | 256 x 256 x 250 | 1 | 320 / 110 | 1 |
| X2D | N6 | 20P | enclosed | 256 x 256 x 261 | 2, left and right | 300 / 120 | 2 |
| H2S | O1S | 093 | enclosed | 340 x 320 x 340 | 1 | 350 / 120 | 1 |
| H2D | O1D | 094 | enclosed | 350 x 320 x 325 | 2 | 350 / 120 | 2 |
| H2D Pro | O1E | 239 | enclosed | 350 x 320 x 325 | 2 | 350 / 120 | 2 |
| H2C | O1C, O1C2 | 31B | enclosed | 330 x 320 x 325 | 2, plus a rack of 6 toolheads on the right | 350 / 120 | 2 |
| H3C | N10 | 32X | enclosed | 330 x 320 x 325 | 9 tool holders | 350 / 120 | 9, one per tool |

Sources:
- name, code, serial number, shape, highest nozzle temperature: BS `<code>.json` (`display_name`, `model_id`, `printer_type`, `sn_prefix`, `printer_arch`, `printer_is_enclosed`, `nozzle_temp_range`);
- bed: the same file (`bed_temp_range` or `bed_temperature_limit`). X1 and X1 Carbon: BS `DeviceManager.cpp` and web (`bambulab.com/en/x1`), depending on the mains voltage;
- volume: BS `resources/profiles/BBL/machine` (`printable_area`, `printable_height`);
- nozzles: BS `DevExtruderSystem.cpp` l.408-418, `<code>.json` (`default_nozzle_count`). Rack of the H2C and tools supplied with the P3C: web (`en/h2c/manual`, `en/p3c/manual/faq`);
- external spools: BS `DevFilaSystem.cpp` l.194-216, l.312-326.

Two more facts:
- The code may end with "-V2" (N6, N7, N8, N10, N11, O1C2, O1D, O1E, O1S): same machine, remove the ending before looking up the name. Bambu Studio reads it in the list of the account; that the printer also announces it on the local network is an assumption. Source: BS `<code>.json` (`subseries`), `DevManager.cpp`.
- **N8** (serial number 35F): the official file only gives "Bambu Lab N8", the laser mode and a 1080p camera. No 3D printing, no nozzle, no AMS. Bambu Studio leaves it out of its list. It is very probably the **R1**, the laser machine of Bambu Lab: in a public report of an R1 (ha, `tests/pybambu/R1.json`), the mat and the base of the machine are called `N8-AF` and `N8-HI`. No source says it in so many words. The app must not draw it as a 3D printer.

## 2. AMS, air, camera, files

| Model | Possible AMS units | Chamber read / heated | Door | Filter | Local camera | Print to internal storage |
|---|---|---|---|---|---|---|
| A1 mini | 1 AMS lite; the others: ? | no / no | none | none | JPEG 6000 | no |
| A1 | 4 (AMS, 2 Pro, HT) **or** 1 lite | no / no | none | none | JPEG 6000 | no |
| A2L | 4 (AMS, 2 Pro, HT) **and** 1 lite, 19 colours | no / no | none | none | JPEG 6000 | no |
| P1P | 4 in all (AMS, 2 Pro, HT) | no / no | none | none | JPEG 6000 | no |
| P1S | 4 in all | ? / no | no sensor | carbon | JPEG 6000 | no |
| X1, X1 Carbon | 4 in all | yes / no | sensor | carbon | RTSPS 322 | no |
| X1E | 4 AMS; 2 Pro and HT: ? | yes / 0 to 60 °C | sensor | G3, HEPA H12, carbon | RTSPS 322 | no |
| P2S | 4 AMS 2 Pro + 4 HT, 20 places | yes / no | sensor | carbon | RTSPS 322 | possible |
| H2S | 4 AMS 2 Pro + 8 HT, 24 places | yes / 0 to 65 °C | door and lid | G3, HEPA H12, carbon | RTSPS 322 | possible |
| X2D, H2D, H2D Pro, H2C | 4 AMS 2 Pro + 8 HT, 25 colours | yes / 0 to 65 °C | door (and lid on H2) | G3, HEPA H12, carbon | RTSPS 322 | possible |
| H3C | 1 AMS 3H (9 places) + 4 others, 24 colours | yes / 0 to 65 °C | sensor | HEPA H11, carbon | RTSPS 322 | possible |
| P3C | 1 AMS 3P (7 places) + 4 others, 22 colours | yes / ? | sensor | HEPA H11, carbon | RTSPS 322 | possible |

Sources:
- possible AMS units: web (`en/ams/manual/multi-model-ams-compatibility-guide`, and the AMS pages of the A1 mini, A1, A2L, P3C and H3C; X1E: its product page). A2L: BS `N9.json` (`support_ams_list`);
- chamber: BS `<code>.json` (`support_chamber`, `support_chamber_temp_edit`, `support_chamber_temp_edit_range`);
- door and lid: ha `pybambu/models.py`, BS `DeviceManager.cpp`;
- filter: web (product pages);
- camera: BS `<code>.json` (`ipcam`), `MediaPlayCtrl.cpp`; ha `pybambu/models.py`;
- storage and files: BS `<code>.json` (`ipcam.file`); ha `pybambu/media_sources.py`.

Three more facts:
- Lasers of 10 and 40 W, and cutting: H2D, H2D Pro, H2C. H2S: 10 W according to the shop, 40 W too according to BS (they disagree). A2L and H3C: cutting. P2S, X2D, P3C: ? Source: BS `<code>.json` (`printer_modes`), web (`en/h2/manual/laser-setup`, `en/a2l/manual/a2l-faq`).
- Files: FTPS, port 990, `/cache/` then `/`, on all models.
- RTSPS: `ipcam.rtsp_url` is `disable` as long as the live view is not turned on, on the screen of the printer. It is H.264 video, not JPEG images.

### The 7 kinds of AMS

| Type (`info` bits 0-3) | Name | Module number | Places | Humidity | Drying | Bit of the module in `ams_exist_bits` | Bit of the place in `tray_exist_bits` | Official name of the place |
|---|---|---|---|---|---|---|---|---|
| 1 | AMS | 0 to 3 | 4 | level 1 to 5 | no | n | n x 4 + place | A1, B3 |
| 2 | AMS lite (A1, A1 mini) | 0 | 4 | no sensor | no | n | n x 4 + place | A1 |
| 3 | AMS 2 Pro | 0 to 3 | 4 | % | 45 to 65 °C | n | n x 4 + place | A1, B3 |
| 4 | AMS HT | 128 to 135 | 1 | % | 45 to 85 °C | 4 + (n - 128) | 16 + (n - 128) | HT-A, HT-B |
| 5 | AMS lite of the A2L | 16 | 4 | no sensor | no | 12 | 24 + place | letter by rank |
| 6 | AMS 3H (H3C) | 32 | 9 | %, by zone | places 6 and 8, 45 to 85 °C | 13 | 28 + place | 1 to 9 |
| 7 | AMS 3P (P3C) | 33 (according to ha, never seen) | 7 | % | option, places 2 and 4, 45 to 75 °C | 14 | 37 + place | 1 to 7 |

Source: BS `DevFilaSystem.cpp` l.274-330, 358-375, 645-675, 1441-1477; `DevDryer.cpp` l.17-31. The bit depends on the **type**, not on the number.

**Without the `info` field** (old firmware): it is an ordinary AMS, and an AMS lite only on the A1 and the A1 mini (BS l.1472-1476).

## 3. The fields to read

Two generations of reports. **Recent**: `cfg`, `fun`, `aux` and `stat` are all there, and `device` describes the nozzles. **Old**: no `device`. Trust the presence of the fields, not the model: an X1 or a P1 goes from one to the other with an update. Everything is in the `print` object. The source of each field is at the end of `reports.md`.

**Double integer**: a temperature is often a single number. Bits 0-15 = measure, bits 16-31 = target. Example: 14418140 = 220 x 65536 + 220, so 220 / 220.

**Place**: `snow`, `mapping`... bits 0-7 = place, bits 8-15 = module. Examples: 258 = module 1, place 2; 32768 = AMS HT 128; 65280 = module 255, the external spool; place 255 = nothing.

### Nozzles

| Information | Field | Format | Models |
|---|---|---|---|
| Temperature, one nozzle | `nozzle_temper`, `nozzle_target_temper` | degrees | all; with two nozzles it gives now one, now the other (seen in two public reports): do not use it |
| Temperature of BOTH nozzles | `device.extruder.info[]`, `id` 0 = right, 1 = left, `temp` | double integer | X2D, H2D, H2D Pro, H2C |
| Working nozzle | `device.extruder.state` bits 4-7; **15 = change in progress**; bits 8-11 = the next one | 0, 1 or 15 | the same |
| Spool of each nozzle | `device.extruder.info[].snow` | place | the same, and recent machines with one nozzle |
| Diameter, material, flow of each nozzle | `device.nozzle.info[]`, `id` = 0 or 1, `diameter`, `type` | see below | recent generation |
| The same, one nozzle, old generation | `nozzle_diameter`, `nozzle_type` | "0.4", "hardened_steel" | A1, P1, X1 |
| Rack of the H2C | `device.nozzle.info[]` with `id` 16 to 21; `exist` bit = `id`; `tar_id` / `src_id` = place of the mounted toolhead | list **replaced as a whole**; 255 = no place | H2C |
| Tool holders | `device.nozzle.info[]`: `addr_id` + 1 = number; `id` 0 = taken, 16 + n = put away; `temp`, `snow`, `stat`; `hc` bit n = present; `tar_id` 255 = none taken | list to **merge** by `addr_id`: a partial message may give only one | H3C, P3C |
| Kind of rack | `device.holder.info2` bits 1-4: 0 = H2C, 1 = H3C, 2 = P3C | integer | H2C, H3C, P3C |

`type`: `H`, then the flow (`S`, `A`, `X` standard; `H`, `E` high flow; `U` TPU high flow; `T` TPU 2.85 mm; `B` E3D high flow), then the material (`00` stainless steel, `01` hardened steel, `05` tungsten carbide), then sometimes `-0.4`. Example: `HH01` = high flow, hardened steel. Another letter: a dash. Source: BS `DevNozzleSystem.cpp` l.853-868 and l.1109-1303.

### Spools

| Information | Field | Format | Models |
|---|---|---|---|
| Active slot, old generation | `ams.tray_now` | 255 nothing, 254 external, 128 to 135 HT, otherwise n / 4 and remainder | A1, P1, X1 |
| External spools | `vir_slot[]`, otherwise `vt_tray` | `id` 255, 254... | recent, otherwise old |
| External spool of a tool holder | tool holder n = `vir_slot` with `id` **256 - n** | 255 = number 1, 254 = number 2, 253 = number 3 | H3C, P3C |
| Nozzle a module feeds | `ams.ams[].info` (hexadecimal) bits 8-11 | 0 right, 1 left, 14 = see the Track Switch | X2D, H2D, H2D Pro, H2C |
| Module linked to a tool holder | `device.nozzle.info[].bind_ams` | list of numbers | H3C, P3C |
| Track Switch fitted | `aux` (hexadecimal) bit 29; `device.fila_switch` | entry in `info` bits 24-27 | X2D, H2D, H2C |
| Humidity | `humidity_raw` in %, `humidity` from 0 to 5 (**higher = drier**); `zone_info[]` on the AMS 3H: take the zone that is not drying for the air of the module | text | depends on the type, see section 2 |
| Drying | `info` bits 4-7: 0 stopped, 1 checking, 2 drying, 3 cooling, 4 stopping, 5 error; `dry_time` = minutes left; `dry_setting` | | AMS 2 Pro, HT, 3H |
| Dryer of the P3C | `device.ht`: `temp_cur`, `temp_tar`, `humidity_raw`, `remain_time`; `state` bits 2-5 | numbers | P3C with the option |
| Spool of each filament of the file | `mapping[]`: rank = number of the filament - 1; 65535 = not used; set back to 65535 or empty at rest | place | recent (missing on a real A1 mini); the old ones only say it once, at the start |

### The rest

| Information | Field | Format | Models |
|---|---|---|---|
| Bed | `device.bed.info.temp`, otherwise `bed_temper`, `bed_target_temper` | double integer | all |
| Chamber and its target | `device.ctc.info.temp`, otherwise `chamber_temper` and `ctt` | double integer | X1, P2S, X2D, H2, H3C, P3C. **5 on A1, A2L and P1 is not a measure** |
| Fans, recent machines with an air duct | `device.airduct.parts[]`: `id` >> 4 = 1 part, 2 auxiliary, 3 chamber, 10 second auxiliary, 15 chamber of the AMS 3H; an `id` whose bits 0-3 are 1 is a flap, not a fan; `state` bits 0-7 = %; `modeCur` | numbers | P2S, X2D, H2, H3C, P3C |
| Fans, the others | `fan_gear`: bits 0-7 part, 8-15 auxiliary, 16-23 chamber, out of 255; or `cooling_fan_speed`, `big_fan1_speed`, `big_fan2_speed` from 0 to 15 | | A1, P1, X1 |
| Door | X1, X1 Carbon, X1E: `home_flag` bit 23. The others: `stat` (hexadecimal) bit 23 | 1 = open | see section 2 |
| Lid | `stat` bit 24 | 1 = open | H2 |
| Current stage | `stg_cur` | 0 to 77, list in BS `DeviceManager.cpp` l.134-300 | all |
| Camera | `ipcam.rtsp_url`: missing, `disable` or an address | text | RTSPS |

A bit field in hexadecimal (`stat`, `fun`, `info`) sometimes goes beyond 32 bits: read it in 64 bits.
