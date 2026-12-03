# Design library

One source for every Audiobookify design screen (iPhone + Mac, current app and reading tracker).
Change a component here, rebuild and sync: every screen that uses it changes, in place, in Stitch.

## Where things live

| Change… | Edit | Affects |
|---|---|---|
| A colour, type style, radius, size, shadow | `tokens.py` | every screen + DESIGN.md |
| How a component looks | `css/ios.css`, `css/mac.css` (`css/*-reading.css` for reading-tracker components) | every screen using it |
| What a component contains | `ios.py`, `mac.py` (`*_reading.py`) | every screen using it |
| One screen's layout or text | `screens/*.py` | that screen |

Rules (`build.py` enforces the first two and fails the build):
- Screens hold layout and content only: no colour, font, radius, shadow, background, border or inline `<style>`.
- Component CSS takes every colour, font size and weight from a token (`var(--…)`); only rgba() in shadows/glass stays literal.
- One function per component; a variant is a parameter (e.g. `book_tile(key, form, progress)`), not a copy.
- Components carry `data-component="<SwiftUI view>"`, so a design maps to its view.
- Values are measured from the real app (screenshots / prototype captures), never invented.
- Content colours (covers, author avatars, shelf glass tints) are book data in `core.py`, not styles.
- SF Symbols that exist in several weights must be named with the weight (`chevron.down-semibold`).
- Serif text uses New York from `/System/Library/Fonts`, so serif screens render true only on a Mac.

## Commands

```bash
python build.py [ids…]               # render out/<id>.png, compare: real | built (out/<id>-cmp.jpg) + diff numbers
python sync.py [ids…]                # upload what build.py rendered, only screens that changed, same Stitch ids
python sync.py --design-system       # also publish DESIGN.md from tokens.py as the Stitch design system
```

Use the venv with Pillow; Chrome renders the HTML. The Stitch key is read from `~/.claude.json`, never stored here.

## Screens

| Ids | What | Stitch project |
|---|---|---|
| C01–C19 | current iPhone app | ios-current |
| MC01–MC05 | current Mac app | mac-current |
| N01–N17 | iPhone reading tracker | ios-new |
| MN01–MN05 | Mac reading tracker | mac-new |
| L01, L02 | component gallery (iPhone, Mac) | component library |

## Assets (not committed)

`.assets/`: `sym/` (SF Symbols rendered by `sym.swift`), `cover.jpg`, `appicon.png`, `shots/` and `macshots/`
(real screenshots), `proto/` (prototype captures), `baseline/` (earlier renders, for regression checks).
Symbols: `swiftc -O sym.swift -o .assets/symtool && cd .assets && ./symtool sym $(cat ../symbols.txt)`
(`name-weight` in the list → `name:weight` on the command line).
