# Contributing

Thank you. The most useful thing is often a report: a printer that works, one that does not, a screen that says something wrong. Use the
[issue forms](../../issues/new/choose).

For a change, open an issue first unless it is small: it avoids work on something the app has chosen not to do.

## What is not accepted
- **Anything that gets around the authorizations of Bambu Lab**: signing commands with someone else's key, passing for one of their apps, asking people to turn on "LAN Only" or "Developer Mode".
- **A new command to the printer.** The app reads. The light is the only exception, on a click. `PrinterRequest` is a closed type for that reason.
- **An account, statistics, or a request to the internet.** The app sold on the website makes two, and no other: its license key, on a click, and its updates, after a yes. An app
  built from this repository makes none.
- **Real data**: an access code, a serial number, an address, a print name, a camera image, or a report with any of them in it. Invent the values.
- **Code, texts or images whose license does not allow it.** Bambu Studio is under the AGPL: a fact read there is fine, with its source, its code and its sentences are not. No logo, no image and no 3D model of Bambu Lab.
- **An invented value on the screen.** What is not known is written "-".

## Build and test
The steps are in the [README](README.md#install-it). For work on the code, use a Debug build, which has its own data and the trials:

```bash
xcodegen                                 # after a change in project.yml, or a new file
(cd BlackBambuCore && swift test)        # or Command-U in Xcode
xcodebuild -project BlackBambu.xcodeproj -scheme BlackBambu -derivedDataPath build/dd build
"build/dd/Build/Products/Debug/Black Bambu.app/Contents/MacOS/Black Bambu" --demo print   # one screen, with example data
```

The other names for `--demo` are in `Captures/DemoStates.swift`.

**Without a printer**, `tools/` has what is needed. All of it stays on your Mac, and none of it opens the data of an installed app.

| Command | What it does |
|---|---|
| `tools/run_trials.sh` | runs the app against a fake printer: the end of a print, the spools, the AMS, the light, the camera, the files. About eight minutes |
| `tools/fake_printer.py` | the fake printer alone. Its options are at the top of the file |
| `tools/captures.sh build/captures fr` | every screen as an image. Compare before and after your change |
| `tools/captures.sh --printers` | the 16 printers, all at the same scale |
| `tools/check_translations.py` | after a Debug build: every text has its translations |
| `tools/check_changelog.py` | the two changelogs say the same thing |

## Before a pull request
- One subject at a time, with a test for anything that can be computed.
- The tests pass, and so do the two `check_` tools.
- A change people can see has a line in `CHANGELOG.md` and in `CHANGELOG.fr.md`. If you do not write French, say so: we will.
- No em dash, in the texts as in the code.
- By sending it, you agree that your work is under the MIT license, like the rest. The app sold on the website is made from this code, so it will contain it.

## Add a printer
A printer the app does not know already works in part: it shows its code as its name, with the drawing of the P1S. Here is how to do better.

**1. The facts.** Add the model to `docs/printers/MODELS.md`: code, first three characters of the serial number, shape, nozzles, spools, camera. Give the source of each one, and "?" when you do
not know.

**2. Its name.** In `BlackBambuCore/Sources/BlackBambuCore/PrinterModel.swift`:
- `codes`: the code it announces on the network;
- `serialPrefixes`: the start of its serial number;
- `family`: open frame, open enclosure or enclosed. It decides the default drawing;
- `hasJPEGCamera`: true only if it sends JPEG images on port 6000. Never open this port on a model that does not have it;
- `startup`: what its start program writes of the filament it pushes. `nil` when you do not know, and nothing is counted.

**3. A report.** Add one to `docs/printers/reports.md`, with invented values and its real shape, then a test in `InventedReports.swift` that says what the app must read in it. If you own the printer, any MQTT client can listen to
`device/<serial number>/report` on its port 8883 (user `bblp`, password: the access code). Only listen: send nothing. Remove the serial numbers, the addresses, the names and the identifiers before you share anything.

**4. Its drawing**, if you want to. In `docs/design/printers/machines.js`, with the parts and the paints that exist, then `node docs/design/printers/build.mjs`. Add its name to `Machine`, in `MachineParts.swift`. Draw it yourself, from
what you see: no manufacturer's model, no traced photo. The toolhead is chosen in `App/Views/PrintHead.swift`.

**5. Check.** `swift test`, then `tools/captures.sh --printers`. The tests refuse a drawing with a part the app cannot read, or without a gantry, a toolhead or a bed.

**6. Say how far it was tried.** In the changelog and in the README, a model nobody has tried is "based on the documentation, never tried on a real one". Only its owner can change that.

## Add or change a text
The French sentence is written in the code, and it is the key of the catalogue. English is written in `App/Resources/Localizable.xcstrings`, the seven other languages in `tools/languages/<code>.json`.
`tools/store_translations.py` puts them in the catalogue, and refuses one with a missing variable. The words to use are in `tools/languages/glossary.md`. If you do not speak one of them, leave it out, run
the tool with `--partial`, and say so in the pull request.

## Names that stay in French
The code, its comments and its tools are in English. A few names are not, and must not change.

**What is written on the Mac of someone who uses the app.** The app was first called "Bobine" (French for spool), and wrote its files under French names.
Renaming one makes a person lose their printer, their access code, their spools or their history at the next update. The Swift name can change, the
written value cannot. They are gathered in `BlackBambuCore/Sources/BlackBambuCore/SavedData.swift`:

| Where | Frozen values |
|---|---|
| Folder, in the sandbox of the app | `Application Support/Bobine` |
| Files | `historique.json`, `bobines.json`, `images/`, `ouverte.verrou`, `etat-<fingerprint>.json` |
| Copies made before a new format, or of a file that cannot be read | `….avant-2.1.json`, `….avant-2.2.json`, `….avant-0.5.2.json`, `….illisible.json` |
| Keychain | service `<identifier of the app>.code-acces`, account = serial number. Service `<identifier of the app>.licence`, account `licence`, fields `cle` and `licence` |
| Settings (`UserDefaults`) | `imprimantes`, `choisie`, `prixAuKilo`, `certificats`, `notifications`, `pushall.<fingerprint>` |
| Alerts macOS may still be showing | `pause`, `manque` |

The same goes for names that already look English:
- the fields of every `Codable` type that ends up in these files: `SavedPrinter`, `ReportState`, `JobRecord`, `SpoolShelf` and the types they contain.
  Renaming a property renames its field. Give it a `CodingKeys` that keeps the old one, or leave it;
- the raw values of the enumerations written there, such as `JobRecord.Result`, `SpoolNote.Kind` or `PrinterFamily`;
- the identifier of an app that is already on someone's Mac, and the names Sparkle derives from it.

`SavedDataTests` reads a complete set of data in the exact format of version 1.0.1 (invented data, in `Tests/BlackBambuCoreTests/Saved-1.0.1`). If it fails, the change would
lose someone's data. Do not adapt the data to the code. A new field is optional, or has a default value, so that older files can still be read.

**The keys of the text catalogue.** `Localizable.xcstrings` uses the French sentence as its key. Correcting a French sentence therefore means renaming its key in the
eight other languages too.
