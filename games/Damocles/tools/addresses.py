"""Every Damocles game address the tools use, in one table (chip addresses).

The game image is Disk.1 $9000.. loaded at chip $5F40 (docs/internals.md). The Mercenary 3
counterpart of each address is in docs/comparison.md ("Key addresses"); tools/m3map.py maps
the rest.
"""

# The image.
IMAGE, IMAGE_SIZE = 0x5f40, 0x6cbc0
IMAGE_END = IMAGE + IMAGE_SIZE
DISK_DELTA = 0x9000 - IMAGE          # Disk.1 offset = chip + DISK_DELTA
CODE = (0x42000, 0x5d8b8)            # the main code, as tools/m3map.py aligns it

# The slave's jump into the game (src/Damocles.s): the first instruction after loading.
# The game clears $59472..$594D7 after running it once, so it is a one-time anchor.
ENTRY = 0x59472

# The main loop (docs/comparison.md, "The frame loop and game time").
LOOP = 0x5953c                       # head: move.w $7E1A.w,d7 / addq.w #2,d7
TICKS = 0x5953a                      # the code word that counts the pass's world ticks
TICK_LOOP = 0x59618                  # each world tick
TICKS_DONE = 0x5963c                 # the first instruction after the tick loop

# The frame publication (routine $599D0): COP1LC, the wait for the VERTB counter to change
# (loop $59A4E..$59A54), then at FRAME the pass counter, the stamp and the elapsed fields.
PUBLISH = 0x599d0
FRAME, FRAME_WAIT = 0x59a56, (0x59a4e, 0x59a54)
PASSES = 0x7ae8                      # word: frames published (one per logic pass natively)
VERTB = 0x516cc                      # word: the level-3 handler's field counter
STAMP = 0x5162c                      # word: VERTB at the previous publication
ELAPSED = 0x5162e                    # word: fields between the last two publications

# Modes and the pose. MODE is the render copy's mode: 1 walking, 0 vehicles and surface
# flight, 2 space. POSE is the live block (mode, X, Y, Z longs, then the angles).
MODE = 0x7a8e
POSE, POSE_WORDS = 0x7aae, 16        # $7AAE..$7ACD
X, Y, Z = 0x7ab2, 0x7ab6, 0x7aba     # signed longs
ANGLES = (0x7abe, 0x7ac0, 0x7ac2)    # words; $7AC2 is the heading
ROOM_XYZ = (0x79a8, 0x79ac, 0x79b0)  # room-local camera words
NAV_POSE = (0x799a, 0x79a6)          # the navigation pose (space)
ROOM = 0x7b34                        # enclosed-room word (negative: outside or open room)

# The recorded-input replay (the opening, docs/comparison.md "Replays").
REPLAY = 0x7a0c                      # word: non-zero while replaying
REPLAY_LIST = 0x7a08                 # long: the next recorded input
REPLAY_START = 0x50a4e               # the opening's replay setup (list $6FD80)
OPENING_FLAG = 0x599ce               # set by the entry: start the opening on the first pass
OPENING_LIST = 0x6fd80

# The in-game clock (the countdown to the comet's impact). CLOCK is a signed long of game
# seconds, starting at CLOCK_START (PAL) and counting up; DAYS counts whole days. The
# level-3 interrupt advances it ($51794 subtracts from the accumulator $787A, the loop at
# $51BD2 adds the rate $7878 back one game second at a time).
CLOCK, DAYS = 0x793c, 0x7940
CLOCK_START = {'pal': -15800, 'ntsc': -16040}
CLOCK_ACC, CLOCK_RATE = 0x787a, 0x7878

# Saved games: the slave's _Load/_Save (load at $54F22, save at $54FC6) move $1CD8 bytes
# at $6140 to Mercenary2.save<n>; the slot is ($55027 / 2) - 1, 0..9.
SAVE_AREA, SAVE_SIZE = 0x6140, 0x1cd8
SAVE_SLOT_BYTE = 0x55027

# Other code named by the plan.
DELAY_LOOP = 0x50a24                 # the CPU-timed delay (B3)
CLIP_LIMIT = 0x4f316                 # the polygon clipper's self-modified immediate (B2)
