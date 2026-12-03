# Editable designs of the current apps

Real HTML/CSS rebuilds of the current-app screenshots, so Stitch holds editable designs
(text, rows, buttons as elements; only the book cover and the Mac app icon are images).
Each was rendered in headless Chrome at device size and checked side by side against
its screenshot (≤2pt offsets).

- `kit.py`: iOS 26 kit (status bar, large title, search, glass tab bar, mini player,
  covers, grouped lists, menus). SF Symbols are the real macOS glyphs, used as CSS masks.
- `screens_*.py`: one file per group; `SCREENS = [(id, title, html)]`. Mac CSS is in `screens_mac.py`.
- `render.py`: Chrome render + side-by-side pair. `upload_editable.py`: uploads as `<id>e` screens
  next to the screenshots in the "current" Stitch projects.

Rebuild: `swiftc -O sym.swift -o symtool && ./symtool sym $(cat symbols.txt | tr '\n' ' ')`
(names with `-weight` → `name:weight`), put the screenshots in `../shots/`, `../macshots/`,
crop `appicon.png` from the Mac capture, then run each `screens_*.py`.
