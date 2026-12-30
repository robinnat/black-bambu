# How Black Bambu looks and behaves

The rules behind the screens, for anyone who adds one. The exact positions are in the views themselves (`App/Views`), in points, from the top left
corner of the panel. The measures, colours and text styles are in `App/Views/Theme.swift`. When this text and a screenshot differ, this text is right.

## The idea
A small dark panel under the menu bar icon. Neutral greys, flat cards, one thin progress bar, a label on the left and its value on the right. It is
read in one second. It orders nothing: the only command the app can send is the light, and only on a click.

- Always dark, even when the Mac is in light mode.
- During a print, one sees the printed file on a grey plate. The rest of the time, one sees the printer.
- The part, the toolhead and the printer look like objects in a catalogue, not like a game: soft light from the top left, gradients, no glow, no hard edge.
- One effect only: the light. An unreachable printer is the same drawing with the light off.
- **A missing value is written "-".** Nothing is ever invented, and nothing that is guessed looks exact: an estimate says "about".
- Colour is never the only information: VoiceOver says the same thing in words.

## Colours
| Name in `Theme` | Value | Used for |
|---|---|---|
| `background` | `#141414` | the panel, the round icons, the fields |
| `card` | `#242424` | every card |
| `raised` | `#333333` | a row one can choose, a disabled button |
| `line` | `#3A3A3A` | thin lines |
| `track` | `#404040` | the empty part of the progress bar |
| `pill`, outlined with `off` | `#1C1C1C`, `#4A4A4A` | what lies on a drawing, a preview or the video |
| `text` | `#F4F4F4` | values, titles, the dot that asks for an answer |
| `secondary` | `#A6A6A6` | labels, units, targets, icons |
| `detail` | `#BDBDBD` | sentences that explain |
| `disabled` | `#7C7C7C` | anything that is off |
| `green` | `#A5F960` | all is well: the bar, "Finished", the chosen row, the main button |
| `amber` | `#FFC24B` | someone is needed: a pause, not enough filament. Nothing else is amber |
| `red` | `#FF6259` | a failure, a refused code, a value that cannot be read |
| `heating`, `cooling` | `#FF8F3F`, `#6DB8FF` | only the number of a temperature on its way to its target, or coming back down |

- The colour of a filament, as the printer announces it, is used for the filament only: its tag, its wire, its spool, the part.
- A dark filament (0.299 R + 0.587 G + 0.114 B under 45, out of 255) gets a grey outline. Without it, a black spool disappears.
- A temperature is "heating" more than 5 °C under its target, "cooling" more than 5 °C above, stable within 2 °C. In between, it keeps the state it had.
  Without a target, it is cooling above 40 °C.

## Text
Figtree (SIL Open Font License), in ten styles or so: `TextStyle`. The file is a variable font whose **default weight is Light**: always ask for a weight.
A number and its unit are separated by a non-breaking space. Weights left and missing are rounded to 10 g (a shortage upwards), to the gram under 10 g.

French is the language of the source texts, and their key in the catalogue. A whole sentence is one text: never glue pieces together, the order of the
words changes from one language to another. The vocabulary is in `tools/languages/glossary.md`.

## The panel
- 375 wide. **Two heights only**: 544 for a print, 488 for everything else. A banner, the video or a shortage do not change the height.
- A secondary page keeps the height of the page it was opened from: nothing jumps.
- Margins of 14, 8 between two cards, corners of 14 (panel), 8 (cards) and 7 (fields and rows).
- The title is the name of the printer. On a secondary page, the arrow and the title are one single back button, and Escape does the same.
- A chevron opens a page. A row without a chevron chooses at once.
- A clickable area is at least 28 x 28, even when its icon is smaller.
- A long list scrolls, and stops just under a name: the half-shown row says that there is more.

## Pages
| Page | View | What it answers |
|---|---|---|
| Print | `MainScreen` (`PrintPage`) | How far, how long, is something wrong? |
| Home | `MainScreen` | Is the printer there, what did it print last, what is loaded? |
| Filament | `FilamentScreen`, `SlotsPage`, `HeadPages` | What is loaded, and where does it go? |
| My spools, a spool, its history | `SpoolScreens`, `SpoolHistoryScreen` | What is left on each spool? |
| Which one is loaded? | `SpoolScreens`, `PlaceScreen` | Several spools look the same to the printer: which one is it? |
| Prints not counted | `UncountedScreen` | Which finished prints has no spool paid for? |
| History, month summary | `HistoryScreen`, `SummaryScreen` | What was printed, with how much filament, at what cost? |
| Settings, add a printer | `SetupScreens` | |
| License key, license | `LicenseScreen` | Only in the app sold on the website: is it activated on this Mac? |

**A print that ends** keeps its page for 10 minutes, then the panel goes back home. A failure waits until it has been seen. The page never changes while
someone is looking at it.

**The progress is not drawn on the part.** Cutting or greying the image would be an approximation that looks exact. The bar and the layer already say it.

**A pause or a failure** shows a banner: what happened, and what to do on the printer. The cause is written only when the code is known for certain.

**The spools.** The printer does not see a spool on a holder: it repeats what was set on its screen. So the material and the colour always come from the
printer, there is no colour to choose anywhere, and the weight is given once. One saved spool matches the announcement: it is put in place alone. Several
do: the app asks. None does: it offers to save it. A white dot next to "Filament" says that an answer is awaited. It is not amber: nothing is wrong.

**The weight left is the only truth.** The history of a spool lists what was withdrawn from it, and never recomputes the total.

**The camera.** Its image is shown and forgotten: never on the disk, never in a log. While it connects, the image of the file stays.

**The light.** The button shows what the printer reports, not what was asked. When the printer refuses or stays silent, the app says so and stops there.

## The plate and the place of the part
Code: `Plate.swift`, `PiecePlacement.swift`.

- The plate fills the preview, with a grid of 15 columns. It is a background, not a scale: it says nothing about the real size of the part.
- Its grey was chosen so that black, white and coloured parts all stand out. A mid grey blends into it: behind such a part only, the plate is darker
  (`PieceColor.needsDarkPlate`).
- The part is cropped to what is visible, made as large as possible (24 free on each side, 14 at the top and bottom), and centred.
- It stays at least 8 away from its name and from the round buttons. The silhouette counts, not its frame: a wide part with an empty corner goes under the name.
- A long name makes it slide to the right, by 40 at most. Its size does not change: the end of the name is cut, and the whole name is in the tooltip.
- Only if that is not enough to leave 120 to the name does the part shrink, by steps of 1 %.
- No image (no card, no file, not read yet): our drawing of the printer takes its place. No error message.

## The part in its real colour
Code: `PieceColor.swift`, where each constant says what it is for.

The image of the file shows the colours chosen in the slicer. The app shows the part in the colour it is really printed in: the one the printer announces.
The shape, the shadows and the transparency are kept.

1. **The shadow of each pixel** is its brightness, compared with the light side of its colour in the file. With several colours, each pixel goes to the
   closest one, leaving the shadow aside.
2. **Its range** is stretched or held back, so that a flat image keeps some relief and a harsh one is softened.
3. **The transitions** are softened inside the part only: the void around it does not bleed onto the edge.
4. **The printed colour in full light**: a black is lifted and a white held back, otherwise neither has any relief.
5. That shadow is laid on that colour, under one soft light that comes from above and fades towards the bottom.

The image is left as it is when the printed colour is not known for certain, when the filament is transparent, when several colours are printed, or when
the image has no transparency.

## Drawings
Everything is drawn for this project, in code or as SVG. No photo, no logo, no image and no 3D model of a manufacturer.

- **Icons**: `docs/design/icons`, on a grid of 24, a stroke of 1.8 with round ends, a single colour. The catalogue holds copies, as templates. Do not mix
  them with SF Symbols in the panel.
- **Toolheads**: `PrintHead.swift`, one per family of printers, plus a neutral one for an unknown model. The fan does not turn: it would look like the real one.
- **Printers**: `docs/design/printers/machines.js` describes each machine with simple solids. `node docs/design/printers/build.mjs` writes `parts.json`,
  which the app reads and turns into a 3D scene. An unknown model gets the drawing of the P1S, the most neutral one, and its code as it is.
- **The menu bar**: a leaf that fills up from its stem to its tip during a print (`MenuBarLeaf.swift`).

## Checking a change
`tools/captures.sh` writes every screen, with invented data, without opening the panel. Look at them in French, in English, and in German: its words are the
longest.
