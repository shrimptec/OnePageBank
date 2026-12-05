# OnePageBank

WoW Forever addon. The default bank splits into pages of 88 slots once you add bank bags. With this addon the whole bank shows on one page in the normal Blizzard bank window.

- A **One page** tick box sits on the bank window, under the portrait. Untick it to get Blizzard's pages back. The setting is saved.
- Up to 88 slots, the window looks exactly like Blizzard's. Past that it gets wider (more columns) instead of taller. It is never taller than one full Blizzard page.
- `/onepagebank on | off | toggle | status` (or `/opb`).

It does nothing every frame. It only works when the bank redraws its slots.

## Development

- `luajit t/harness.lua` runs the tests against a mock of Blizzard's bank panel (it uses the same paging maths as the 1.60.1 client).
- `python3 t/probe_mutations.py` breaks the addon on purpose and checks that the tests notice.
- `./install.sh` copies the addon into the game's AddOns folder.
- `./release.sh patch|minor|major "notes"` publishes a GitHub release for wowupd.
