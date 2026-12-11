# Open work

Set up from Mr.Larmer's and CFou's v1.6 slave (the import builds byte-identically to it).
Vroom's fixes for CPU caches and fast CPUs are in (`docs/internals.md`, "Fixes" and
"Self-modifying code"), with the original Vroom slave's blitter waits; the v1.6 slave
crashes in the first demo race on the a1200-040 and a1200-060 with `CACHE`, the new one runs
there, on the a500 and the a1200, and under SNOOP. v1 only: v2 (NTSC) is not among the inputs.
With Enhanced framerate (`CUSTOM1=1`, 68020 and up) the race runs on a fixed 16.7 Hz tick
(`internals.md`, "Enhanced framerate"): Vroom's phase C, and the blitter starts the game
waits after itself no longer wait, AGA fetches the screens 64 bits wide, the CPU fills the
ground while the blitter draws the sky, frames are drawn between the ticks as fast as they go
(Vroom's phase D), and with fast memory the stack and the race block run there (phase E:
`bench 300` two views 46.88 fps on the a1200-040 and 48.54 on the a1200-030, one view 50.25
on both, against 16.5-16.7; the stock a1200 14.63 and 20.75).

## Next

1. Untested: link play, the highscore save; v2.
2. The crash's flying wheel in the frames between ticks is reviewed, not yet seen: a test
   needs a hard crash (`tools/vmp.py drive` does not get the car going: full throttle from the
   grid crashes it at once, in the original loop too).
3. The stock a1200 with two views draws 14.63 fps, a little under the 15.37 of the removed
   second mode. What is left in its profile: the frames' own walks (about 20%), the scaler
   ($1998A, $1AC96, 12%), the snapshots' copies (4.7%), the waits for the blitter and for the
   VBL to take the last frame (6%), the blitter queue's interrupts.
4. The release 2.0b4. The release 2.0b (03.12.2026) is packaged (`make dist`: `release/ReadMe`, and
   `release/Install`, which sets `CUSTOM1=1` and `CACHE` in the installed icon as Vroom's
   does; the script itself has not been run under the Installer) and published
   (`VroomMultiplayerEnhanced-2.0b-20261203`, replacing the 27.11.2026 build, whose race after
   RACING's qualifying ran one lap).
