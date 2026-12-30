# Third-party work

The code of Black Bambu is under the MIT license (`LICENSE`). It is an independent project, not affiliated with Bambu Lab, and neither made nor endorsed by it. "Bambu Lab" and the names of
the printers belong to their owner, and only say which printers the app reads. The app contains no logo, image or 3D model of Bambu Lab: the
printers and the toolheads are drawn in code.

## Shipped with the app
| What | License | Where |
|---|---|---|
| [bambu-swift](https://github.com/troglodisme/bambu-swift) by Giulio Ammendola: the local connection to the printer. Pinned to commit `18ddc9e`, unmodified. It has no dependency of its own. | MIT | `BlackBambuCore/Package.swift`, text in `Licenses/bambu-swift-MIT.txt` |
| [Figtree](https://github.com/erikdkennedy/figtree) by The Figtree Project Authors: the font of the app, unmodified. | SIL Open Font License 1.1 | `App/Resources/Fonts`, text in `Licenses/Figtree-OFL.txt` |
| [Sparkle](https://github.com/sparkle-project/Sparkle) 2.11.1: the updates, unmodified. Only in the `BlackBambuDistribution` target: the app one builds from `BlackBambu` does not contain it. | MIT, and the licenses of what it includes | `project.yml`, text in `Licenses/Sparkle-MIT.txt` |

These texts are copied into the app that ships the work they cover.

`PrinterLink.swift`, `ReportAccumulator.swift` and the small helpers at the end of `PrinterReport.swift` were written with `BambuPrinter` and `BambuReport` of bambu-swift as a
starting point, and keep some of their shape. The same license and the same text apply.

## Read, not copied
How the printers talk was learned from the projects below. What this repository shares with them is what the printers themselves say: the names of
their fields, their codes and the paths of their files. The reports used by the tests are invented.

- [ha-bambulab](https://github.com/greghesp/ha-bambulab) (MIT): what the stages and the error codes mean, the fields of the AMS and of its trays, reading the
  print file over FTPS, how a print name becomes a file name on the card, the format of the camera stream.
- [OpenBambuAPI](https://github.com/Doridian/OpenBambuAPI) (GNU FDL 1.3): the fields of the reports, the camera stream, the command of the light.
- [Bambu Studio](https://github.com/bambulab/BambuStudio) (GNU AGPL 3.0): facts about the models, such as their codes, their number of nozzles and which
  fields they fill in. They are listed with their sources in `docs/printers/MODELS.md`. The app also calls things by the names people already read on their printer.

## Drawn for this project
The icons (`docs/design/icons`), the icon of the app, the menu bar leaf, the toolheads, the printers, the example parts and the example camera image. No image
comes from a real print or a real camera.
