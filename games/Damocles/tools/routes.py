"""The routes: what the player does, field by field, from the game's entry.

A route starts at the entry, or after the opening (`after_opening`: the game takes no keys
and no joystick while the opening replay runs, $5547A), or from a saved game (`load`, slot
0..9 from the SAVES directory, loaded after the opening for the same reason). Then it runs
segments: (fields, joystick events held). ROUTE=name picks one; ROUTE='F:EV+EV,F:,...'
gives segments directly, run after the opening (or after LOAD=slot).

Joystick events are FS-UAE's port-1 events (JOY2_UP, JOY2_LEFT, JOY2_FIRE_BUTTON, ...),
the game's joystick port. Keys are raw Amiga key codes.
"""
import os

import addresses as A
from route_runtime import word

# Raw key codes.
KEY_HELP, KEY_F1, KEY_F2, KEY_RETURN = 0x5f, 0x50, 0x51, 0x44
DIGITS = [0x0a, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09]

# Fields from the entry to the end of the opening replay on the A500 (6,896 on the shipped
# slave, docs/development.md "Routes"), with room for the 40 passes after it.
OPENING_FIELDS = 7400
OPENING_LIMIT = 12000                # give up waiting for the landing after this
SETTLE = 50                          # fields after the landing before the route starts

ROUTES = {
    # Boot to the end of the opening flight: the replay check's input.
    'opening': dict(after_opening=False, load=None, segments=[(OPENING_FIELDS, [])]),
    # Walking and turning at the Capital City spaceport, from the landing.
    'walk': dict(after_opening=True, load=None,
                 segments=[(100, []), (150, ['JOY2_UP']), (150, ['JOY2_RIGHT']), (100, [])]),
}


def press(controls, code, hold=5, settle=40):
    controls.key(code, True)
    controls.fields(hold)
    controls.key(code, False)
    controls.fields(settle)


def finish_opening(g, controls, step=50):
    """Run until the opening replay ($7A0C) has been set and has cleared; return fields."""
    field, seen = 0, False
    while field < OPENING_LIMIT:
        controls.fields(step)
        field += step
        replay = word(g, A.REPLAY)
        seen = seen or bool(replay)
        if seen and not replay:
            controls.fields(SETTLE)
            return field + SETTLE
    raise RuntimeError(f'the opening replay did not end within {OPENING_LIMIT} fields')


def load_game(controls, slot):
    """After the opening: HELP, F2, the slot's digit, Return."""
    if not 0 <= slot <= 9:
        raise ValueError('save slots are 0..9')
    for code in (KEY_HELP, KEY_F2, DIGITS[slot], KEY_RETURN):
        press(controls, code, settle=60)


def parse(text):
    return [(int(f), [e for e in events.split('+') if e])
            for f, events in (segment.split(':') for segment in text.split(','))]


def selected():
    """(name, after the opening, load slot or None, segments) from ROUTE and LOAD."""
    spec = os.environ.get('ROUTE', 'walk')
    load = int(os.environ['LOAD']) if os.environ.get('LOAD') else None
    if spec in ROUTES:
        route = ROUTES[spec]
        name, after, segments = spec, route['after_opening'], route['segments']
        load = route['load'] if load is None else load
    else:
        name, after, segments = 'custom', True, parse(spec)
    after = after or load is not None
    if any(n <= 0 for n, _ in segments) or not 0 < sum(n for n, _ in segments) < 60000:
        raise ValueError('a route has positive segments and fewer than 60000 fields')
    return name, after, load, segments


def start(g, controls, after, load):
    """Bring the game from the entry to the route's start; return the fields it took."""
    fields = finish_opening(g, controls) if after else 0
    if load is not None:
        load_game(controls, load)
    return fields
