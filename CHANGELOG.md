# What's new

What changes in the app, version by version. 1.0.0 is the first public version; the 0.x versions came before it.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.0.1] - 2026-12-31

### Added

- The app from the website asks for your license key once, on up to 3 Macs, then works without the internet. "Activate" and "Remove" send our site the key and a fingerprint of the Mac, nothing about your printer.
- The app can look for its new versions once a day. It asks you first, and nothing installs without your click.
- Right-click the menu bar icon to check right away. You can change the setting whenever you like.

### Changed

- The speed shows in the app. You change it on the printer, in Bambu Studio or in Bambu Handy.
- "Type its address" now says where to find the address and the serial number in words that hold for every model.

## [1.0.0] - 2026-12-29

First public version. For the AMS and for models other than the A1 mini: based on the documentation, never tried on a real one.

### What the app does

- Your print's progress shows in the Mac menu bar. One click opens the details: time left, end time, layer, temperatures.
- A notification tells you when a print finishes, fails or pauses.
- Enter the weight of your spool: the app subtracts what each print uses, and warns you if there isn't enough to finish.
- The history keeps the prints the app has seen, with their duration and filament. Enter the price of your spool to see their cost too.
- The camera opens in the panel, in one click, for the A1 and P1 series.
- The printer's light turns on and off from the panel.
- No account: the app talks to your printer over your local network and sends us nothing about it. Your spools and your history stay on your Mac.
- The app is available in nine languages.
- You need a Mac with Apple silicon (M1 or later) and macOS 14 or later.

## [0.9.2] - 2026-12-27

### Fixed

- When a print starts while the panel is open, the background of the preview shows in full. Before, it could stay cut off on one side and at the bottom.

## [0.9.1] - 2026-12-27

### Changed

- The "Speed" card now shows the percentage too: Standard is 100%. During a print, a small arrow tells you it can be clicked.
- The speed choices now open inside the panel, right above the card, with the percentage for each level.
- After you choose, an icon spins until the printer answers.

### Fixed

- Prints not counted: the end of the line is no longer cut off when the date is long.
- English now uses American spelling throughout.

## [0.9.0] - 2026-12-27

For the H2C, H3C and P3C: based on the documentation, not tested on these machines yet.

### Added

- H2C: the Filament page shows the rack, with the diameter and material of each nozzle, and the one on the toolhead.
- H3C and P3C: the Filament page shows every PrintTool, with its filament and temperature. The active one is connected to the toolhead.
- H3C and P3C: save the external spool of a PrintTool. The app counts what each print uses, and tells you if there isn't enough left.

## [0.8.0] - 2026-12-27

For the AMS: based on the documentation, never tested with a real AMS. The rest has been tested on an A1 mini.

### Added

- Save the spools in your AMS: the weight left shows under each one.
- When a print ends, the app subtracts from each spool what it used. If your printer doesn't say which spool is used for what (A1 and P1, for example), only single-filament prints are counted. The others go to "Prints not counted".
- A spool you've already saved is recognized when you load it into the AMS. If two look alike, the app asks which one it is.
- If a spool won't be enough, the app tells you which one, and how much you're short.
- The app also tells you when preparation isn't counted, or when the file isn't on the printer.
- At the bottom of the settings, a reminder: the app is independent, not made or endorsed by Bambu Lab.

### Fixed

- A print name with "/", ":" or "?" no longer hides its image and weight. Based on the documentation.
- Removing a printer also erases its last state and its certificate fingerprint, even when another one is shown.

## [0.7.1] - 2026-12-27

### Changed

- The app is now called Black Bambu.

## [0.7.0] - 2026-12-27

For dual-nozzle machines and the AMS: based on the documentation, never tested on real ones. The rest has been tested on an A1 mini.

### Added

- Two-nozzle printers: the temperature and filament of each nozzle, left on the left and right on the right. The active one is highlighted.
- Filament page: the nozzle's diameter and material, when you have an AMS or two nozzles.
- The humidity of your AMS, and the time left while it dries your spools.
- All your AMS units on the Filament page, four spools at a time. The spool in use always stays visible.

### Changed

- AMS units and their slots have the names shown on the printer's screen, for example "B2" or "HT-A".

## [0.6.5] - 2026-12-27

### Changed

- The print head drawn in the app now has the shape and colors of the one on your printer.

## [0.6.4] - 2026-12-27

### Added

- During a print, click "Speed" to choose Silent, Standard, Sport or Ludicrous. This is a trial: the printer may refuse, and the app tells you so.

## [0.6.3] - 2026-12-27

### Changed

- A light grid, like the one on the app icon, now sits behind the drawing of your printer.

## [0.6.2] - 2026-12-27

For the other machines and the AMS: based on the documentation, never tested on real ones. The rest has been tested on an A1 mini.

### Added

- Every printer has its own drawing: 16 models, in their real colors.
- On the home page, your AMS is drawn with the printer, with the color of each spool. An empty slot stays empty.
- Preparation tells you more precisely what the printer is doing, for example "Calibrating nozzle offset" or "Preparing the AMS".
- Camera: the A2L too.

### Changed

- The A1 mini and the A1 are redrawn, closer to the real ones.
- The example in "Price paid" follows your Mac's currency.

### Fixed

- H3C and P3C: the app no longer takes grams off a spool. It can't yet tell for sure which one is in use.
- Two nozzles: the temperature shown no longer jumps from one nozzle to the other during a change.
- A spool or an AMS that you remove disappears right away, even on an AMS HT or an A2L.
- A regular AMS is no longer shown as an AMS lite.
- Preparation is no longer shown as printing.
- Fan: the same percentage as in Bambu Studio on recent machines.

## [0.6.1] - 2026-12-26

### Changed

- The printer now sits on a plain gray background, with a dark shadow on the ground. The white light underneath is gone.

## [0.6.0] - 2026-12-26

### Added

- The app speaks nine languages: English, French, German, Spanish, Italian, Brazilian Portuguese, Japanese, Simplified Chinese and Korean. It follows your Mac's language.
- In the menu bar, a leaf fills up as the print moves along. It's full at the end.
- Six more models are recognized by name: A2L, P3C, X2D, H2D Pro, H2C and H3C. Based on the documentation, never tested on these models.

### Changed

- The app has a new name and a new icon. Your spools, history and settings stay the same.
- The P1P is drawn without panels, like the real one.

## [0.5.3] - 2026-12-26

### Added

- Light button: turn the printer's light on or off from the panel. It's the only command the app sends.

## [0.5.2] - 2026-12-26

### Added

- A history for each spool: open a spool in My spools to see what each print took from it, and what you entered yourself.
- Your next entries are kept one by one: spool saved, weight corrected, grams added by hand. Entries from before this version aren't itemized.

### Changed

- To correct a spool from My spools, click "Edit" at the top of its history.

## [0.5.1] - 2026-12-26

### Added

- Your spools are one click away: a button at the top of the panel, next to the settings.

### Changed

- Print page: the printer's name is at the top, and the part's name sits on its picture. If it's cut off, hover over it to read it in full.
- The app is numbered 0.x until its public release.

## [0.5.0] - 2026-12-26

### Added

- Filament used without the app: enter the grams on your spool's page, for example 15+30, and the app subtracts them from what's left.
- Prints not counted: the app lists the ones it hasn't subtracted from any spool. You check the right ones, and each one counts only once.
- What will be left on the spool is shown before you save.

### Changed

- A print's weight now includes the filament pushed out before the first layer, when the file gives it.

### Fixed

- A print that ends while you're editing your spool is properly subtracted from its weight.

## [0.4.0] - 2026-12-26

### Added

- Spool library, for an external spool without an AMS: save it once with its weight, name and price. Material and color come from the printer.
- When you change filament on the printer, the app picks up the spool it knows. If several match, it asks which one is loaded.
- Your part is shown in the color it's printed in, during the print and in the history.
- The history shows the colors of each print, next to the material.
- Fan speed as a percentage, if the printer reports it.

### Changed

- Print page: one card for the print, another for the printer, and a plate that fills the whole preview.
- Filament page: the toolhead, seen from the front, replaces the nozzle drawing.

### Fixed

- You can give an empty spool a price without changing its weight.

## [0.3.0] - 2026-12-26

### Added

- Alert when a print pauses, with the cause if the printer gives it. Nothing if you paused it yourself.
- Camera: a button shows your printer's camera image in the panel. For the A1 and P1 series, tested on an A1 mini.
- Filament left: enter the weight of your external spool, and the app subtracts what each print uses and warns you if there isn't enough to finish.
- Filament weight and cost for each print, in the history.
- Monthly summary: prints, successful prints, hours, filament and cost.

### Changed

- Temperatures: the number is orange while heating, blue while cooling.
- Ten minutes after a print ends, the panel shows the printer again.

### Fixed

- Each print now has a single line in the history and a single notification when it ends.

## [0.2.0] - 2026-12-25

### Added

- The image of the file being printed, read from the printer.
- History of the prints the app has seen: image, date, duration, result and material.
- Filament page: the AMS slots or the external spool, with the material, the color and the filament in use.
- Strength of the printer's Wi-Fi signal.

### Changed

- New panel, in neutral grays and green: one page for the current print, and a home page with the last print when the printer is idle.

### Fixed

- The cause of a pause is the right one: by hand, or set in the file.

## [0.1.0] - 2026-12-25

First version.

### Added

- Print progress in the Mac menu bar, with the details in a panel, one click away.
- Time left, end time, layer, nozzle and bed temperatures, speed and filament.
- A 3D drawing of the printer, where the part grows as the print moves forward.
- Notification when a print finishes or fails.
- Finds the printer on your local network, or lets you type its address.
- Read-only: the app never sends the printer a command. Its access code stays in the Mac's keychain.
- Opens when the Mac starts, if you want.
- In English and French, for macOS 14 or later.
