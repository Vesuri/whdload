# Open work

`src/` is DJ Mike's 2.0 source as 3.0b: a real-time speed option, `CUSTOM1`, in place of
its frame delay ([internals.md](internals.md), "Enhanced framerate" and "Real-time speed on
a 68000"); without it the slave runs the game as 2.0 does. Every variant boots to the
pilot enrolment screen on the a500, and the later PAL release on the a1200.

The 3.0b build dated 16.12.2026 uses DJ Mike's installer. The installed icon enables
the option with `Custom1=4` and the instruction cache with `CACHE`.

## Candidates

1. **Terrain flicker in other views.** The sector 4E river case is fixed by using the
   whole polygon's winding ([internals.md](internals.md#terrain-polygon-winding)). On the
   later PAL release, take the default aircraft into the American desert's Zulu Alert
   (Return, 1, 6 from enrolment) and let it fly straight. The unpatched river loses a strip
   around 11,450 ft at heading 179 and 250 kt. Three reported frames also show a river
   section disappear and return in sector 4D, around heading 216, 360 kt, and 10,172 ft.
   The pitch label `04` crosses the sector readout in the same frame: the font masks
   for `4D` and `04` combine into `88`. Verify that view against the winding fix.
2. **Fast-memory relocation (frame cost).** Stopped at 25 fps in flight on a 68040
   ([internals.md](internals.md), "Enhanced frames on a 68040"): a frame's drawing takes
   about 19.7 ms and the instruments 3.6 ms against the 20 ms 50 fps needs. Tried and
   dropped: the instruments only once a buffer per step (0.6 draws a frame, still 2 fields
   every frame, at the cost of a 16 Hz radar sweep), and caching Chip data (blitter
   coherence untestable on real 68040s and 68060s; cache settings belong in the icon). What
   is left is Chip-bound CPU work: it needs the game's code and tables in Fast memory, and
   so a relocated game, with no relocation table to start from.
