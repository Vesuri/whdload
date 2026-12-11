# F/A-18 Interceptor

Intellisoft/Electronic Arts' F/A-18 Interceptor (1988): JOTD's WHDLoad slave 2.0, brought in
unchanged, and F/A-18 Interceptor Enhanced 3.0b (11.12.2026), the release built from it: the
Enhanced framerate (CUSTOM1, 50 fps on capable machines at the intended game speed;
docs/open-work.md). The source builds 3.0b unless `SHIPPED`; `BUILD=shipped` is JOTD's 2.0.
The slave is by JOTD (1.0, 2001, to 2.0, 11.06.2022; 2.0's speed regulation fix is
paraj's), credited in the ReadMe and the source
header. Its source is kept in JOTD's whdload_slaves (`F/F-18Interceptor/usr` at b6abf976), so
game.conf `AUTHOR` is JOTD and `UPSTREAM` that path.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, the build against the shipped slave, traps |
| `docs/internals.md` | how it loads, memory, every slave patch, the frame, time sources, measurements |

The slave source is `src/` (`F-18InterceptorHD.s` with `ReadJoypad.s`, `blend.s`, the
in-between frames, and `raster.s`, the CPU drawing). `tools/f18.py` is
the game server (the demo, hunk map, frame stepping); `tools/image.py`, `prof.py`,
`decompile.py`, `callgraph.py` and `globals.py` are the static and profile tools;
`demo_states.sh`, `statecmp.py` and `piccmp.py` compare the demo's state and pictures between builds,
`fieldrate.sh` measures fields per frame and `shown.sh` pictures shown per field
([development.md](docs/development.md), "Tools").
