# Open work

The 1.4b slave fixes fast-CPU failures in Gyropack Trials, Mediabreak and
Police Strike. Hardware gameplay remains pending.

## Candidates

Not started and not measured; each needs its own investigation first.

1. **Game time and frame rate.** A filled-polygon 3D game: find its frame loop, what paces
   it, and what an A500 and faster machines reach. The playbooks' fixed-time and
   simulation/presentation docs apply.
2. **The slave's age.** A `ws_Version` 10 slave: no keyboard patch (the quit key is left to
   WHDLoad's own handling), the high scores saved only for registered users, no
   `ws_config`. A rewrite on a current slave header would come before features.
3. **Memory.** The boot needs 1 MB of fast memory beside the 1 MB chip on this setup, more
   than the ReadMe states ([development.md](development.md)); find out whether that is
   WHDLoad 20's own need or something the game or slave asks for.
