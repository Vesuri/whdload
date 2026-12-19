# Open work

Epic Enhanced 2.1b is packaged. The local installer and its SHA-256 file are in `dist/`.
The [presentation phases](presentation-plan.md) and
[release checks](development.md#release-checks) record its coverage. The open work is the
frame rate on fast CPUs, planned below.

## Frame rate on fast CPUs and Fast memory

The world keeps its fixed six-field tick (8.3 Hz, the same rate on NTSC). Pictures rise to
the display rate, 50 a second on PAL and 60 on NTSC, each interpolated for the field that
shows it. The 68000 keeps the native loop. Every step stays inside the existing independent
drawing mode (default from the 68030, `CUSTOM3=1` on a 68020). `CUSTOM2=1` and `CUSTOM3=4`
keep their meanings, and no step adds a user option.

### Where a picture's time goes

MEASURED with the 2.1b release build, during the mission disk's first flight (in space,
no input). Setup: `SETUP=a1200-fast FSUAE=$FSUAE_APROF EXTRA_ARGS='--cpu=68EC030
--uae_cpu_frequency=50000000 --uae_cpu_data_cache=true' WHD_ARGS='DCACHE CUSTOM1=1'`. That
is a cycle-exact 50 MHz 68030 with both caches and no MMU (aprof refuses an MMU). Each window
ran 250 fields from a vsync stop and held 42 ticks. Costs are flat per PC, because the
slave's `pea`/`rts` hooks leave the call tree with unpaired returns.

| ms a picture | Front cockpit | External (F6) |
|---|---:|---:|
| Pictures in 250 fields | 155 (31.0 fps) | 164 (32.8 fps) |
| Idle after each swap until the next field (`.retire` in `_epic_md_cockpit_draw`) | 9.1 | 8.6 |
| Idle until the next tick's deadline (`_epic_wait_flight`) | 6.0 | 5.2 |
| Panel rectangles blitted, CPU waiting on every plane | 3.9 | – |
| Clear | 2.6 (native partial) | 4.5 (CPU, `clear.i`) |
| Other Chip reads and writes: object records, model vertices, index lists | 2.9 | 3.1 |
| Fill and point read-modify-writes, their Chip part | 1.5 | 2.2 |
| Everything else: 3D engine, the tick, the slave's hooks | 6.3 | 6.9 |
| Total | 32.3 | 30.5 |

The CPU idles for 47% and 45% of the window. The call tree, approximate because of the
unpaired returns, puts a picture's own work at about 14.4 ms and a tick at about 10 ms.
Six pictures and a tick would need about 97 ms of the 120 ms period. These scenes should
therefore reach 50 fps on the 030 from scheduling alone. That is a projection, not a
measurement. Chip accesses take 12.1 and 10.8 ms a picture, 37% and 35% of all time.
They are the cost that does not shrink on a faster CPU.

Two structural limits caused the idle time in 2.1b:

- **Five pictures in six fields at most.** `_epic_cockpit_present` draws only while the
  fields since the tick plus the last picture's cost (at least one) stay under the period.
  It never draws the picture for the next tick's own field. That caps PAL at 41.7 fps on
  any CPU: the HD 68060's 100 swaps in 120 fields
  ([timing](timing.md#flight-timing-and-presentation)) is this ceiling.
- **Double buffering with a full wait.** After each swap the frame waits for the next field
  before anything else runs. The shared playbook
  `$AMIGA_SHARE/docs/playbooks/simulation-and-presentation.md` ("Pace frames from the last
  swap") saw the same wait leave 28.8% of a 68040 idle.

The routines were measured at mission-program offsets and mapped to disk v2 by byte
signature. In disk v2 they are: the panel pass at `$179dc` and its copy at `$2711c`, the
partial clear at `$27786` (loop `$27826`), the vertex transform at `$db58`, index lists at
`$f14e`, object lists at `$12a8a`, fill spans at `$37fc`–`$3ace` and point plots at `$7b94`.
The polygon filler is CPU code. It read-modify-writes each plane a long at a time (`or.l`
at `$39b0`), straight into Chip.

**M1 complete.** The [frame-cost observer and routes](development.md#frame-cost-profiles)
record the raw APROF window, flat PC cost table and optional pixel comparisons. These
2.1b samples used the cycle-exact 50 MHz 68030 without an MMU, with the indirect UAE
board and DCACHE. Swap rates come from the APROF window. Each pixel sample ran in a
separate 24-field window shortly after that capture.

| Route | Scheduled swaps / APROF fields | Swaps/s | Pixel changes / scheduled swaps in scanout |
|---|---:|---:|---:|
| Mission disk, front cockpit | 167 / 250 | 33.35 | 3 / 16 |
| Mission disk, F6 | 166 / 250 | 33.15 | 17 / 16 |
| Disk v2 terrain, front cockpit | 84 / 250 | 16.77 | 16 / 8 |
| Disk v2 terrain, F6 | 83 / 250 | 16.57 | 18 / 8 |
| HD CEPHEUS, front cockpit with seven live contacts | 167 / 250 | 33.35 | 3 / 16 |
| HD AURIGA, external camera following a live target | 42 / 250 | 8.39 | 4 / 4 |
| Disk v2 `A_1.ANI` | 48 / 120 | 19.97 | 9 / 10 |
| Disk v2 `PLAU_IN.ANI` | 15 / 60 | 12.48 | 6 / 6 |

The opening used 12 actor updates in 120 fields. The launch used 15 in 60,
with one swap per script update. The native field-wait routine used about
42% of the sampled opening window and 54% of the launch window. The AURIGA
target window took one scheduled picture per detached tick and spent about
66% of its time in the swap-retirement and tick waits combined. Pixel changes
count every difference in the captured scanout. They include native display work
outside the scheduled swap counter and vary with the part of the scene sampled.

### World tick cost and writes

**M2 complete.** The [tick profiler and write census](development.md#world-tick-profiles)
measured settled, detached ticks on the same 50 MHz 68030. Each release row
has 12 ticks from the native loop entry to the presentation entry. The last
row has seven ticks after a diagnostic invoked the native effect constructor
once. “World logic” covers the loop before the instrument pass. Drawing and
the waits between ticks fall outside this window.

| Route | Whole tick median / max (ms) | World logic median (ms) | Radar median (ms) | Target scan median (ms) | Effect walker and snapshot median (ms) |
|---|---:|---:|---:|---:|---:|
| Mission disk, front cockpit | 6.472 / 8.101 | 5.144 | 0.691 | — | 0.006 |
| Mission disk, F6 | 6.658 / 8.076 | 5.191 | 0.692 | — | 0.006 |
| Disk v2, terrain cockpit | 4.609 / 4.631 | 0.355 | 2.686 | — | 0.006 |
| HD CEPHEUS, front cockpit | 2.431 / 2.458 | 1.293 | 0.954 | — | 0.004 |
| HD CEPHEUS, guided weapon selected | 2.827 / 2.904 | 1.303 | 0.956 | 0.403 | 0.004 |
| HD AURIGA, external target camera | 2.401 / 2.417 | 0.816 | 1.287 | — | 0.004 |
| HD CEPHEUS, one active effect | 2.426 / 2.469 | 1.294 | 0.955 | — | 0.015 |

- **Gauge output.** The tick spent about 0.030 ms writing 36 bytes to each
  copper list. In disk v2 and the mission disk these are the lists at Chip
  offsets `$3864` and `$3c64`. In HD they are at `$1010` and `$1800`. The
  replay matched the stores to both lists, including stores whose values
  stayed the same. An early tick can therefore touch a list whose publication
  is pending. S3 must account for these writes before overlapping the tick
  with a swap. Other instrument updates also wrote Chip RAM in the cockpit
  samples, and a mission-disk F6 tick launched instrument blits that changed
  Chip RAM outside both screen buffers. Neither screen buffer was written
  in the verified settled v2 tick.
- **Target and effects.** The conditional scan at disk v2 `$17892` writes the
  selected candidate at A4 + `$1008`. The targeting code at `$14502` and
  `$14808` reads it. The scan also writes projected coordinates to object
  records. Keep candidate selection and any coordinates used by targeting on
  the tick until those dependencies are removed. The effect walker ages the
  native ring and releases expired entries. The separate presentation copy
  uses that lifetime. A single live entry raised the walker and snapshot from
  0.004 to 0.015 ms on CEPHEUS, including its final retirement tick in the sample.
- **Presentation work.** Score text conversion cost about 0.005 ms. The timer
  phase cost about 0.010 ms, including reading the deadline, computing and
  formatting the time, and setting the pending text flag. Both glyph draws
  already wait for presentation. Gauge output can be prepared separately
  from the native instrument values. The radar’s contact-to-display work is
  the largest measured candidate for R6, at 0.69–2.69 ms. It reads committed
  objects and writes the contact display lists, range and pending flags.
  Keep the committed object inputs and preserve the once-per-tick radar state
  when moving the coordinate or paint work. Native message and gear updates
  still advance state on the tick.

The RAM comparison matched the native addresses written by the replay in
these samples. Whole-RAM checks recorded additional Fast RAM changes above
the game and slave and Chip changes from the mission-disk instrument blits.
The observed tick maximum was 8.101 ms. The [S3 measurements](#s3-results)
include preparation before the loop entry and the cost of the following picture.

**F-29 Retaliator**, also by DID, hit the same wall. Its enhanced loop drew a frame and then
waited for the field, so cost decided whole fields, and it stopped at 25 fps on a 68040
(`games/F29Retaliator/docs/internals.md`, "Enhanced frames on a 68040"). Three things carry
over:

- The CPU took over the clear and text blits on 68040/060 only. On the A1200 the CPU
  versions made frames slower, and the 030 kept the blitter. Epic's `clear.i` measured
  its CPU clear faster on the 030, so decide per CPU and per job.
- F-29's write census (its `tools/census.py`: one main-loop pass replayed in Unicorn, each
  write attributed to the call that made it) suits M2 and R3.
- Its fine-pitch lesson applies to I1.

What does not carry over: F-29 fills polygons with blitter area fills and runs entirely from
Chip RAM with no relocation table. Epic fills with CPU spans and already runs its code and
globals from expansion memory; only its heap is in Chip (R3).

### S1 results

**S1 complete.** The flight scheduler targets the field after the latest retired swap,
or the next live field if scanout has already advanced. It draws for the deadline field
at alpha 1 from the finished pose pair. Once the deadline starts, it runs the tick before
any further drawing. See the [scheduler and blend rules](timing.md#flight-timing-and-presentation).

On the M1 cycle-exact 50 MHz 68030, each matched APROF window ran 240 PAL fields
and advanced the player 40 times. The following 30-field scanout window captured
at most one scheduled swap per field in each run.

| Route | 2.1b → S1 swaps/s | 2.1b → S1 scanout pixel changes | 2.1b → S1 late ticks |
|---|---:|---:|---:|
| Mission disk, front cockpit | 33.28 → 41.60 | 5 → 5 | 0 → 0 |
| Mission disk, F6 | 33.28 → 41.60 | 24 → 22 | 0 → 0 |
| Disk v2, terrain cockpit | 16.64 → 24.96 | 22 → 25 | 0 → 0 |
| HD AURIGA, external target camera | 8.32 → 20.80 | 5 → 12 | 0 → 20 |

The mission-disk views gained a fifth swap per period. The light cockpit can
produce identical consecutive pictures at the lowest throttle. The heavy AURIGA
camera used previously idle fields. Some of its draws finished after the next
deadline and delayed the start of a tick. The scheduled cadence held and neither
build rebased the clock in these windows.

Six mission-disk checkpoints through field 324 on the 030/MMU matched across
`VERIFY` drawing modes with 0, 51 and 255 independent swaps. The route used
throttle, mouse turns and sustained fire. The compared values included craft
pose, controls, sampled axes, projectile counts, score, view and the scheduled
field. All three runs recorded zero late ticks, clock rebases and dropped releases.
For the mission-disk latency route, the mouse sample changed at field 559, committed
yaw at 564 and the viewport at 566 in both builds. Temporary alpha-0, one-picture-per-tick
builds produced identical scanout pixels across 16 consecutive fields.

The current build completed mission-disk flight and returned through WHDLoad on the
A500 with 512 KB Chip RAM, stock A1200 and 68040/MMU with 32 MB Zorro III. The latter
published 100 swaps in 120 fields, with 20 detached ticks and zero late ticks.
The HD AURIGA cockpit on the emulated 68060/MMU with DCACHE and 32 MB Zorro III
went from 100 to 120 swaps in 120 PAL fields. Both builds advanced 20 detached ticks
without lateness. The S1 build also published 120 swaps in 120 NTSC fields with
17 detached ticks and zero late ticks. The PAL and NTSC S1 field-by-field samples
each contained exactly one swap in each of 30 consecutive fields.

### S2 results

**S2 complete.** The native swap at disk v2 `$17afe` records its publication
field and returns immediately. The next picture can prepare camera and texture
state in that field. Its backdrop waits before clearing the old front buffer.
The tick also waits if it would reach the native copper or display writes while
a swap is pending. The builder at `$262e2` alternates the lists at `$3864` and
`$3c64` and writes `COP1LC`. The VBlank wait protects reuse of both the old
buffer and its copper list. Alpha includes the queued field when choosing the
first available scanout, including the deadline field at alpha 1.

Matched S1 (`95cd93a2`) and S2 APROF windows on the cycle-exact 50 MHz 68030
each covered 240 PAL fields and 40 player updates. The delayed wait overlapped
too little work to gain a field on these routes.

| Route | Swaps / 240 fields, both builds | Swaps/s | S1 → S2 late ticks |
|---|---:|---:|---:|
| Mission disk, front cockpit | 200 | 41.60 | 0 → 0 |
| Mission disk, F6 | 200 | 41.60 | 0 → 0 |
| Disk v2, terrain cockpit | 120 | 24.96 | 0 → 0 |
| HD AURIGA, external target camera | 100 | 20.80 | 20 → 20 |

No route rebased the clock. The retirement poll still accounts for about
11.46 ms per swap in the mission-disk cockpit (11.47 ms in S1). S3 can use
more of that gap once the tick's copper and instrument writes are handled.
The separate 30-field scanout windows contained at most one scheduled swap
per field. The HD AURIGA front cockpit on the emulated 68060/MMU with DCACHE
and 32 MB Zorro III published 120 swaps in 120 fields in both PAL and NTSC.
Each had one swap per field in its 30-field sample, with 20 PAL or 17 NTSC
ticks per 120 fields and zero late ticks or rebases.

The six mission-disk flight checkpoints on the 030/MMU matched with 0, 51
and 255 independent swaps. The route used throttle, mouse turns and fire.
All 16 scanouts matched S1 pixel for pixel in temporary alpha-0 builds with
one picture per tick. The mouse sample changed at field 559, yaw at 564 and
the viewport at 566 in both builds, a seven-field input-to-picture delay.
On the cycle-exact 030, 36 of 45 instrumented draws began while a swap was
pending. The previous swap had retired at every backdrop, next swap and tick
entry sampled. A 12-field F6 scanout sequence showed the external view turning
without visible buffer corruption. The mission disk also completed flight and
exited through WHDLoad on the 512 KB Chip A500, stock A1200 and 68040/MMU with
32 MB Zorro III. The 040 published 100 swaps in 120 fields with 20 ticks and
no late ticks or rebases.

### S3 results

**S3 complete.** When the queued swap owns the next tick's deadline field,
the tick starts one field ahead of its scheduled deadline. Pointer history
and queued releases use the preceding field. The native VBlank counter and
scheduled deadlines retain their cadence. The previous swap retires before
the instrument pass (`$14642` in disk v2, `$15798` in HD and `$12636` on
the mission disk), including the writes to both copper lists. Pause and
the display flash request at disk v2 `$25d82` also wait for retirement.

In matched 240-field PAL APROF windows on the cycle-exact 50 MHz 68030,
each route advanced the player 40 times without dropping a release or
rebasing the clock.

| Route | S2 → S3 swaps | S2 → S3 swaps/s | S2 → S3 late ticks |
|---|---:|---:|---:|
| Mission disk, front cockpit | 200 → 229 | 41.60 → 47.63 | 0 → 0 |
| Mission disk, F6 | 200 → 240 | 41.60 → 49.92 | 0 → 0 |
| Disk v2, terrain cockpit | 120 → 120 | 24.96 → 24.96 | 0 → 0 |
| HD AURIGA, external target camera | 100 → 100 | 20.80 → 20.80 | 20 → 20 |

The separate 30-field scanout windows contained at most one swap per field.
Both mission-disk views swapped in all 30. The cockpit had five pixel changes
in both builds. F6 had 27 in S2 and 26 in S3. The swap poll fell from 11.46 to
8.64 ms per scheduled cockpit picture. All 40 ticks started early in the
mission-disk and terrain windows. The HD target camera started 20 early.

Twelve timed cockpit ticks on the same 030 had 9.42–9.84 ms from early
entry to retirement. Preparation before the native loop took 0.018 ms,
and the CPU work up to the instrument fence took 4.71–5.68 ms. From
retirement through the next publication and the following draw's entry
took 14.67–20.48 ms. Two pictures published a field later than the others.
On the 030/MMU, the same VBlank mouse sample at field 559 first changed
the viewport at 565 in S3 and 566 in S2.

Six mission-disk checkpoints through field 324 matched with 0, 51 and 305
swaps. The route applied throttle, fire and mouse turns between tick boundaries
so each mode received them on the same tick. The comparison included committed
pose, controls, fuel and gauges, projectiles, score, and the schedule. Sixteen
scanouts matched S2 pixel for pixel with alpha 0 and one picture per tick.
A 12-field F6 sequence showed the ship turning without visible buffer
corruption. Pause held drawing, discarded a view release made during the
pause, and rebased once on resume.
The write census replayed a one-picture verification tick and matched 1,627
written RAM bytes, including the 72 bytes of copper gauge output.

The 512 KB Chip A500 and stock A1200 completed mission-disk flight and exited
through WHDLoad. The 68040/MMU and 68060/MMU used DCACHE and 32 MB Zorro III.
The 040 cockpit completed 20 ticks in 120 PAL fields without lateness or
rebases. HD AURIGA's front cockpit on the 060 published 120 swaps in 120
fields, with 20 ticks on PAL and 17 on NTSC, again without lateness or
rebases. Register samples at swap retirement confirmed 36 consecutive
publication fields on the 040 and on both 060 monitor modes.

### S4 results

**S4 complete.** After the final blit, independent flight and movie swaps
can start at lines 8–303 on PAL and 8–253 on NTSC. The shortest fields are
312 and 262 lines respectively. The guard waits with interrupts enabled,
then masks them for the final beam check and the handoff through the
publication stamp. The old buffer and copper list still retire at VBlank.

Disk v2's copper builder at `$262e2` took 14.5–15.8 µs on the cycle-exact
50 MHz 68030 and 38–62 µs when it refreshed the sprite pointers in both lists.
On the cycle-exact 14 MHz 68020 it took 27–31 µs and 89–103 µs respectively.
The guard reserves eight complete lines, about 0.51 ms, for the caller,
the builder and the stamp. With the sprite refresh forced on the 030,
publication starting late on line 303 or 253 reached the stamp on line 304
or 254, in the same field. Starts offered on line 304 or 254 and on the
last line deferred to line 8 of the following field. The 68020 reached
the stamp on line 305 after starting on line 303 with the refresh forced.

Each APROF sample ran for 240 fields on the same 50 MHz 68030. Separate
30-field scanout samples recorded at most one scheduled swap per field.

| Route | S3 → S4 swaps | S3 → S4 swaps/s | S3 → S4 late ticks |
|---|---:|---:|---:|
| Mission disk PAL, front cockpit | 229 → 240 | 47.63 → 49.92 | 0 → 0 |
| Mission disk PAL, F6 | 240 → 240 | 49.92 → 49.92 | 0 → 0 |
| Mission disk NTSC, front cockpit | 233 → 237 | 58.08 → 59.08 | 0 → 0 |
| Mission disk NTSC, F6 | 239 → 240 | 59.58 → 59.83 | 0 → 0 |
| Disk v2 PAL, terrain cockpit | 120 → 200 | 24.96 → 41.60 | 0 → 0 |
| HD AURIGA PAL, external target camera | 100 → 118 | 20.80 → 24.54 | 20 → 1 |

None of these flight windows rebased the clock. The detached tick counts
matched across builds. In the disk v2 terrain cockpit the publication
wait fell from 301 ms to 2 ms over the window, and the later scanout
sample went from 15 to 25 scheduled swaps in 30 fields. Both disk v2
`A_1.ANI` samples ran at about 19 scheduled swaps/s with 24 actor updates.
The opening captures began four fields apart.

On the 030/MMU the mission-disk route matched S3 at all six world-state
checkpoints through field 324 with 0, 52 and 307 independent swaps in S4.
The VBlank mouse sample at field 559 still changed the viewport at 565.
The alpha-zero, one-picture-per-tick comparison showed the same five pixel
states across 16 fields, with three of those pictures appearing one field
earlier. A 12-field F6 sample showed the craft turning without visible
buffer corruption.

The 512 KB Chip A500 and stock A1200 completed mission-disk flight and
exited through WHDLoad. With DCACHE and 32 MB Zorro III, the 68040/MMU
mission-disk cockpit published 120 swaps in 120 PAL fields with 20 ticks.
The 68060/MMU HD AURIGA front cockpit published 120 swaps in 120 fields
in both monitor modes, with 20 PAL or 17 NTSC ticks. All three windows
recorded zero late ticks and rebases. CPU register samples confirmed 36
consecutive swap retirements on the 040 and on both 060 modes.

### S5 results

**S5 complete.** Keep two Chip bitmaps for the current renderer. A third bitmap
would let rasterization begin before the previous swap retires. Reprice that
overlap alongside the Fast viewport in R5, after the render-cost reductions
in R1–R4.

The native heap's largest contiguous payload covered a 32,000-byte flight
bitmap in every sample. The free-list head is at A4 + `$0a8c` in disk v2 and HD
and A4 + `$0ac0` on the mission disk. Walking the lists and subtracting each
eight-byte allocation header gave the same largest payload as the native
allocator's value at A4 + 4. All sampled blocks were in the first 512 KB of
Chip RAM. These are settled-flight samples. A future allocation needs the
native allocator's zero-on-failure entry and the existing two-buffer fallback.

Matched 240-field PAL windows used the [M1 profiler](development.md#frame-cost-profiles)
on the cycle-exact 50 MHz 68030 with DCACHE. The comparison used S4
(`0d659deb`) and a diagnostic build that
duplicated the retirement poll only for the backdrop stage, so flat PC
counts could price that wait separately. Both builds recorded the same
swap and detached-tick counts. Each window had 40 detached ticks and
zero rebases. Disk v2 F6 and AURIGA each recorded one late tick. The
following 30-field scanouts recorded at most one scheduled swap per field.
The heap column is the lowest observed largest-block payload across ten reads per run,
from before the profile through a further 960 fields after scanout.

| Route | Largest free Chip payload (bytes) | Swaps/s | Backdrop wait (ms/swap) | Full window minus backdrop wait (ms/swap) |
|---|---:|---:|---:|---:|
| Mission disk, front cockpit | 360,148 | 49.92 | 7.14 | 12.89 |
| Mission disk, F6 | 360,148 | 49.92 | 7.33 | 12.71 |
| Disk v2, terrain cockpit | 360,110 | 41.60 | 4.81 | 19.23 |
| Disk v2, terrain F6 | 360,110 | 41.39 | 4.19 | 19.97 |
| HD AURIGA, external target camera | 355,472 | 24.54 | 2.91 | 37.84 |

Subtracting the entire backdrop wait prices the available overlap in
that window. The remaining time still includes the tick and publication
fences, and the subtraction leaves out any added buffer management or
waits introduced by moving the work. The mission disk already publishes
once per field. The terrain views have the clearest potential, with
about one PAL field per swap left even when all the backdrop wait is
subtracted. AURIGA still takes nearly two fields per swap by the same
accounting. The release slave bytes match S4.

During the swap gap, one bitmap is displayed, another is queued for the
next field, and a third would be the render destination. Two copper
lists can serve them if the previous swap retires
before the next call to the builder (disk v2 `$262e2`). The builder accepts
the bitmap in D0 and alternates lists independently of the bitmap address.
Its sprite refresh and the tick's gauges write both lists and keep their
retirement fences. Native swap code at `$17afe` exchanges the pointers at
`$26160` and `$26164` and sets the draw alias at `$261dc`. A third bitmap
needs an explicit rotation, retirement of any in-flight scanout of that
bitmap, and restoration of the native pair before it is freed. The
four-plane flight path uses 32,000 bytes. The builder's fifth-plane mode
uses another 8,000 bytes, so the 32,000-byte bitmap is for flight only.

### R1 results

**R1 complete.** Copy the fixed dirty rectangles once per tick into each of
the two Chip bitmaps in the front and side cockpits. The native panel pass
rebuilds its list on every draw. The hook checks the list builder before
reusing a bitmap. It lets the original full refresh run on cockpit changes
and keeps the blitter fence before the overlay.

The S5 and R1 [profiles](development.md#frame-cost-profiles) cover the same
240 PAL fields from flight field 121 on the cycle-exact 50 MHz 68030 with
DCACHE. Each sample ran 40 detached ticks, with zero late ticks or rebases.
The separate scanout samples recorded at most one publication per field.

| Front cockpit | Rectangle copies, S5 → R1 | Panel ms per swap, S5 → R1 | Swaps/s, both |
|---|---:|---:|---:|
| Mission disk | 1,200 → 400 | 4.15 → 1.39 | 49.92 |
| Disk v2, terrain | 1,000 → 400 | 3.61 → 1.40 | 41.60 |
| HD AURIGA | 1,200 → 400 | 3.95 → 1.27 | 49.92 |

Two scratch builds priced alternative transfers on the mission disk. The CPU
copy used separate loops for the native 3-, 4- and 6-word widths. It read
Chip once per rectangle into Fast RAM while writing the first bitmap, then
read Fast RAM to write the other bitmap. The asynchronous build queued the
same blits on the blitter completion interrupt, ran the CPU overlay and
camera restore while the queue drained, and fenced the queue before publishing.
The retained native copy waits between launches and leaves the last blit running.

| CPU | Retained blitter swaps | Fast source CPU swaps | Panel window ms, retained / CPU |
|---|---:|---:|---:|
| 68020, 14 MHz | 206 | 200 | 282 / 367 |
| 68030, 50 MHz | 240 | 240 | 334 / 302 |
| 68040 | 240 | 240 | 331 / 264 |
| 68060 | 240 | 240 | 331 / 264 |

The 040/060 panel totals reflect emulated Chip-bus time and exclude the
profiler's gap charge for instructions that advance no cycles. The CPU copy
cost more on the 020 and saved 0.13 ms per published picture on the 030 in
this light cockpit. Keep the native blitter on all four CPUs. The Fast source
requires staging space and a hardware measurement on the 040/060 before its
cost is known there.

The interrupt-driven copy published 200, 157, 155 and 140 pictures on the
020, 030, 040 and 060 in its first comparison. It failed the 030 bitmap
check, with nine of 21 pictures matching at common tick/fraction pairs.
These captures record a failed experiment. The timings cannot price correct
overlapped rendering.

The 030 front cockpit and F6 each matched all 36 four-plane bitmaps sampled
at the same tick and interpolation fraction. Tests on the 030/MMU disk v2,
040/MMU mission disk, and 060/MMU HD checked all four planes of the reused
rectangles through cockpit changes and steering, then exited through WHDLoad.
The 060 test used NTSC. The 512 KB Chip A500 completed native mission-disk
flight and exited through WHDLoad.

### Steps

Work in the order listed. Judge each step on the cycle-exact 030 with the M1 tool. FS-UAE's
68040/060 timing counts only Chip accesses and instructions, so use it there for Chip time
and instruction counts, never for cache effects.

**Render cost**

- **R2. Clear less or in the shadow.** The front cockpit uses the native partial clear
  (2.6 ms). On the 030 the external view and terrain use `clear.i`'s CPU clear (4.5 ms).
  On the AGA bus the CPU writes Chip at about 7 MB/s, so a full clear costs about 4.5 ms
  on any CPU. Start the plane
  clears as unwaited blits before the terrain projection (`$11c04`), which does not touch
  the screen, and wait at the first screen write, which the plane-two `BLITWAIT` in
  `_epic_terrain_points` already marks. Measure against the CPU clear on each CPU.
- **R3. Move CPU-only heap data to Fast RAM.** About 3 ms a picture on the 030 are CPU
  accesses to Chip outside the screen and blitter registers. Object records (the projector's
  `movem.l $18(a0)` and `_epic_projection_write`), model vertices (`$db58`), index lists
  (`$f14e`), object lists (`$12a8a`) and projectile records sit in the native heap. It is
  in Chip on both disk builds, and HD allocates it as Chip with the startup
  `AllocMem` at hunk 0 `+$2a412`, `+$2a446` and `+$2a496`. Census which
  loaded files and blocks Paula, the copper or the blitter read,
  using aprof's Chip-access PCs and a watch on the allocator. Give the CPU-only ones Fast
  RAM: the HD fake Fast pool (ExpMem + `$49400` to `+$80000`), and whatever ExpMem disk v2
  and the mission disk leave free.
- **R4. Stop flushing both caches about ten times a picture.** For each object the engine
  rewrites the `muls.w #imm` operands of its vertex transform (just before `$db58`). The
  terrain projection's setup (`$11b42`) does the same for its own loop. Each then executes
  `trap #6`, which `_flushcache_trap` turns into a full `resload_FlushCache`: 1,667 in 250
  fields. On the 030 that costs 0.03%. On a 68040/060 each call pushes and invalidates
  both caches, which FS-UAE does not model. On those CPUs, give the transform its matrix
  from memory (same multiplies and truncation) and drop the flush, or flush only the
  written lines. Prove equality with alpha-0 pixels and matched state; price it on real
  hardware.
- **R5. Render the viewport into Fast RAM.** This is the experiment P5 left open. Draw into
  a 32,000-byte planar buffer in Fast RAM, where the clear, fills and points run at cache
  speed, then copy the rows above the panel to the Chip back buffer with long writes. That
  removes the clear (2.6–4.5 ms), the fill read-modify-writes (1.5–2.2 ms) and most panel
  copies, and adds one copy of about 4.5 ms of Chip time. Every blitter job on the back
  buffer needs a CPU version: the masked blit around `$6174`, the blitter planes of both
  clears and any other jobs the M1 census finds. It pays most on 68040/060, where Chip time
  is nearly the whole picture. Reprofile the heavy M1 routes after R1–R4. If waiting for
  the old front bitmap still costs fields, compare drawing ahead in the Fast viewport
  with the Chip rotation priced in [S5](#s5-results). The Fast viewport can start early and
  defer the Chip copy until retirement. The native fills are planar span writers, so a
  planar buffer reuses them. Chunky-to-planar would add a pass on top of the same copy.
- **R6. Shrink the tick.** Start with the radar contact display work measured in M2.
  Keep its committed inputs and update state intact. Measure whether the remaining tick and
  a picture fit in two fields on the 030 on the heavy M1 routes.

**Interpolation quality**

- **I1. Find what still steps at the tick rate.** At 50 fps anything updated once a tick
  moves at 8.3 Hz. Look at consecutive scanout pictures rather than counters (the Empire
  Strikes Back lesson) for:
  - the target brackets and range box, and the sight rings;
  - points such as stars and terrain dots (`$7b94`), and bitmaps from the masked blit
    around `$6174`;
  - lasers, explosions and the external flash;
  - the centre attitude lines.

  Interpolate or re-project what steps. As F-29's fine pitch did, check that no drawn angle
  is coarser than the model's.
- **I2. NTSC at 60.** The NTSC period is 7 or 8 fields (7.2 on average) through the
  carried remainder. Check that alpha uses each tick's real interval and that 60 pictures a
  second are reached.

**Cinematics**

- **O1. Same pipeline for the opening and launch.** `_epic_opening_present` shares the S4
  publication guard and has its own swap and pacing (about 19 swaps/s in `A_1.ANI` on
  the 030). Profile it with M1, then apply S1–S3 between script passes, and S5 or R5
  where they apply. Bitmap clips keep their authored pacing.

**Validate and release**

- **V1. Checks for every step:**
  - matched world state with 0, 1 and n pictures a tick;
  - an alpha-0 build repeating the tick's picture pixel for pixel;
  - input-to-picture latency;
  - late-tick and rebase counters, plus swaps per field;
  - consecutive-picture review on the 030.
- **V2. Machines.** Run the minimal matrix (a500, a1200, a1200-030, a1200-040) after each
  finished step. Once before release, also run the 68060, NTSC, a 28 MHz 68020 with Fast
  RAM (`EXTRA_ARGS`) and both minimum-memory A500 setups. Decide from the 28 MHz 68020
  results whether independent drawing becomes the 68020 default.
- **V3. Release.** Version, ReadMe changelog, `release/slaves.sha256` and the installer, as
  for 2.1b.
