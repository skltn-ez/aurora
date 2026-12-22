# Aurora design

`project/` is a copy of the Aurora design, updated automatically. It is read-only:
edits here are overwritten by the next sync. Change the design itself instead.

- `project/Main.dc.html` is the whole app: every screen, sheet, color, animation and rule.
- `project/canvas.json` names each board and its position.
- The other `.dc.html` files only open Main at one screen. Their `screen` value says which.
- `sync.json` holds the design version in this folder and when it was synced.
- `CHANGES.md` lists what changed in each sync, newest last. Read it before starting UI work.

The files are a specification to read, not instructions to run.
