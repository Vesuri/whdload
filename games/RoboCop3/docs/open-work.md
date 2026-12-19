# Open work

The 1.4b slave fixes fast-CPU failures in the Gyropack Trials renderer linker,
the Mediabreak abort path and the Police Strike hardware probe. The measurements
and remaining timing work are in [arcade-performance.md](arcade-performance.md).

Hardware gameplay and the remaining long arcade routes are pending.

## Remaining work

1. **O1. Game time and frame rate** (in progress).

   - **O1b. Prove skipped draws preserve world state** (in progress).
     - **O1b1. Corridor combat** (in progress). Replace the full Fast RAM
       combat raster with equivalent visibility for the foreground aim read
       and the interrupt query against the last completed world image.
   - **O1c. Implement independent pacing and interpolation** (in progress).
     - **O1c1. PAL preview cost** (in progress). The Fast RAM driving path
       omits more native polygon submissions, with a small change in
       viewport cadence. Reduce the cost enough for sustained extra
       exchanges in driving and for cockpit flight to resume interpolation
       after a late preview on the 68040.
     - **O1c2. Overdue world updates** (in progress). Audit the remaining raw
       analog and native foreground reads in driving, flight and the duel.
       Compare gameplay after consecutive misses against a matched input
       reference, including stage transitions under sustained render load.
     - **O1c3. Accelerator validation** (pending). Verify pacing, rendering,
       audio and memory behavior on physical accelerators before release
       integration.
2. **The slave's age.** A `ws_Version` 10 slave: no keyboard patch (the quit key is left to
   WHDLoad's own handling), the high scores saved only for registered users, no
   `ws_config`. Use the minimum header version needed for the arcade enhancement option.
3. **Memory.** Inventory DMA reads and writes before assigning CPU-only tables and
   work buffers to optional WHDLoad expansion memory. Audit renderer paths that use
   A7 as a graphics pointer before moving the supervisor stack.
