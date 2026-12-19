# Fixed world updates and faster drawing

The 2.1b implementation below covers disk v2 (SPS 1819), the HD edition
(SPS 1820) and the mission disk. [Timing and validation](timing.md) records the
measurements, native code offsets and observer commands. The [frame-rate
work](open-work.md#s1-results) records changes to the scheduler after 2.1b.

## P1. Capture a reference — complete

The A500 captures identify native flight update rates, authored movie passes
and scene boundaries. The accelerated captures correlate field time, world
motion, buffer swaps and changes in the displayed image. The matched-tick
routes exercise flight controls, fire, impact, target cycling, camera changes
and abort. Other routes cover pause, mission timeout, terrain and space.

## P2. Separate world state from drawing — complete

The world tick retains controls, mission logic, object dispatch, collision,
targeting and gameplay-visible HUD state. Independent drawing uses committed
inputs and private render records. The committed-state comparisons cover zero,
one and several independent draws per tick. The target, gear, projectile and
effect comparisons include CEPHEUS in addition to the straight-flight routes.

## P3. Schedule world ticks and presentation — complete

Five-, six- and ten-field cadences were tested on equivalent routes. The
default uses six PAL fields with a fractional NTSC conversion. With independent
drawing, keyboard releases and pointer state are sampled against the field
clock and overdue world ticks remain pending. The renderer can omit a picture
when the next tick is due and publishes completed pictures at a field boundary.
Pause resets the presentation schedule. See
[flight timing](timing.md#flight-timing-and-presentation).

## P4. Interpolate the 3D scene — complete

The renderer mixes camera and supported object poses in world space before
the native projection, clipping and sort. This covers cockpit, target and
external views, ordinary moving polygon models, projectile lifetimes and
the effect ages used for drawing. Camera cuts and actor lifetime changes
seed new snapshots. The native tick still chooses the scene candidates and
owns all collision and targeting decisions.

## P5. Put CPU work in expansion memory and measure drawing changes — complete

Pose, radar and other CPU-only work buffers use the slave workspace. The HD
star table and the inactive title module use expansion memory. The Zorro III
runs verified where the program and workspace actually landed. DMA-visible
screen and sound data stay in Chip RAM. The measured CPU clear is used on
the 68030 where it improves the disk terrain path, with synchronized
plane-two point plotting. The hybrid clear remains available on other
paths. [HD title music](internals.md#hd-title-music) gives the allocation
lifetimes and 512 KB playback checks.

The release uses the existing planar renderer. A Fast RAM staging renderer
is step R5 of the [open work](open-work.md); chunky-to-planar conversion
would be a separate experiment.

## P6. Pace cinematics by scene — complete

The bitmap hooks pace ALERT and PREP_LAU with their native pass counts,
sound order and final holds. The opening hooks use measured per-shot
intervals, including changing intervals in `A_6.LBM`, and draw interpolated
actors for the supported opening and launch clips. Other polygon paths
use a three-field minimum. Completion, skip and scene re-entry use the
native script and exit logic.

## P7. Validate and package the release — complete

The release and VERIFY builds cover both slaves. The 68000 path keeps native
timing and drawing. From 68020 the pacing fixes apply, and from 68030
independent drawing is enabled by default. `CUSTOM2=1` selects original timing
and drawing. `CUSTOM3=4` selects pacing with original drawing.

The [release checks](development.md#release-checks) cover the packaged
2.1b slaves. Disk v1 and physical accelerator hardware were unavailable.
