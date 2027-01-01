# Black Bambu

What your Bambu Lab 3D printer is doing, in the menu bar of your Mac.

<p>
  <img src="docs/screenshots/print.png" width="250" alt="A print at 42%: the part, the time left, the layer, the filament and the temperatures">
  <img src="docs/screenshots/idle.png" width="250" alt="The printer at rest, with its last print">
  <img src="docs/screenshots/filament-missing.png" width="250" alt="A print that will need more filament than the spool has left">
</p>

Independent app, not made or endorsed by Bambu Lab, and not affiliated with it.

## What it does
- The progress of the print in the menu bar. One click shows the time left, the end time, the layer, the temperatures and the image of the part, in the colour it is printed in.
- A notification when a print ends, fails or pauses, and when the spool will not be enough to finish.
- A library of your spools: you give a weight once, and each print the app sees is taken off it.
- The history of your prints, with their duration, their filament and their cost, and a summary of each month.
- The camera (A1, A2L and P1 series) and the light of the printer, on a click.
- Nine languages: English, French, German, Spanish, Italian, Brazilian Portuguese, Japanese, Simplified Chinese and Korean.

## Tried for real, or not
**Only the A1 mini, without an AMS, was tried on a real printer.** The 15 other models, every AMS, the machines with two nozzles and the ones that change tools were written from
the documentation and tested with invented reports. If you own one, [tell us what you see](../../issues/new/choose): it is the most useful thing you can do for this project.

## Install it
**Ready to use**: the app signed and checked by Apple, which finds its own updates, is a one-time purchase on [blackbambu.sygen.io](https://blackbambu.sygen.io). It is the same app, and it pays for the
work. You paste a license key once, on up to 2 Macs. It needs a Mac with Apple silicon and macOS 14 or later.

**Or build it yourself**, for free. You need Xcode 27.3, which asks for macOS 26.6 or later (older ones were not tried), and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
No Apple account, no certificate. The app itself runs on macOS 14 or later.

```bash
brew install xcodegen
git clone https://github.com/robinnat/black-bambu.git
cd black-bambu
xcodegen
(cd BlackBambuCore && swift test)
xcodebuild -project BlackBambu.xcodeproj -scheme BlackBambu -configuration Release -derivedDataPath build/dd build
open "build/dd/Build/Products/Release/Black Bambu.app"
```

Its icon appears in the menu bar. Click it, choose your printer, and type the access code shown on the screen of the printer, in its network settings.

What is different in the app you build:
- it has its own identifier, so it never opens the data of the app from the website, and the other way round. One of the two at a time is enough for a printer;
- it asks for no license key, and nothing is locked: it has neither the address nor the public key the app from the website uses for that;
- it does not look for updates: it has neither an address nor a key for them;
- it is signed for your Mac only. After a new build, macOS may ask you again for the keychain, the local network or the notifications. Your own Apple team avoids that: see `Config/Local.example.xcconfig`.

## What it sends, and where
- **To the printer, on your local network**: a request for its state, once every 5 minutes at most, and the light, when you click. These are the only two messages the code can write
  (`PrinterRequest.swift`), and a test checks it. It also reads the image and the weight of the current print on the printer's card. It writes and erases nothing there.
- **To us, from the app you build**: nothing. It makes no request to any website.
- **To us, from the app of the website**: two things, and never anything about your printer or your prints. Your license key and a fingerprint of the Mac, when you click
  "Activate", then never again unless you click "Remove the license from this Mac". The fingerprint is a hash made from the key and the identifier of the Mac: the identifier itself
  is not sent (`License.swift`). And a request for the list of versions, once a day, only if you said yes. No account and no statistics.
- **On your Mac**: the access code and the license in the keychain, and the rest in the folder of the app. The camera image is never saved.

## What it will not do
- **Get around the authorizations of Bambu Lab.** When a printer refuses a command, the app says so and stops there. It never asks you to turn on "LAN Only" or "Developer Mode".
- **Start, pause or stop a print, or change its speed or its temperatures.** This is done on the printer, in Bambu Studio or in Bambu Handy.
- **Ask for an account, or collect statistics.** What leaves the app is the list above, and nothing else.

## In this repository
| Folder | What is in it |
|---|---|
| `BlackBambuCore/` | the core, without an interface: reports, states, spools, history, connection. The tests are here |
| `App/` | the app: the panel, its screens, and the drawings of the printers |
| `Captures/` | the example data, and the tool that exports every screen as an image |
| `tools/` | a fake printer, the trials, the captures, the translations |
| `docs/` | the design rules, what is known of each printer, the invented reports of the tests |
| `Config/`, `Distribution/` | the settings of a build, and what an app for other Macs needs |

To change something, start with [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## License
The code is under the [MIT license](LICENSE). **The name "Black Bambu", its icon and its logo are not**: see [NAME_AND_LOGO.md](NAME_AND_LOGO.md). The work of others is listed in
[THIRD_PARTY.md](THIRD_PARTY.md). "Bambu Lab" and the names of the printers belong to their owner.
