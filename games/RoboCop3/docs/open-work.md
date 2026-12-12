# Open work

No slave changes yet. `src/RoboCop3.s` is a byte-identical reconstruction of Mr.Larmer's 1.3;
the game directory only sets it up on the repository layout: it unpacks, builds the shipped
slave, and boots both variants to the title on the custom A500+ and the PAL release on the
a1200.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 1.3 has none) and a ReadMe entry above Mr.Larmer's text.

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
