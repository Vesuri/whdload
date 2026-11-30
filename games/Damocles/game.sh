# Damocles hooks (common/template/game.sh lists them).

# SAVES=<directory> (absolute, or relative to the game directory): put its saved games
# (Mercenary2.save0..9) on the run's game drive, for routes that start from a saved
# situation (tools/routes.py).
game_drives() {
  [ -n "${SAVES:-}" ] || return 0
  local dir="$SAVES"
  case "$dir" in /*) ;; *) dir="$GAME_ROOT/$dir" ;; esac
  [ -d "$dir" ] || die "no saves directory $dir"
  cp -f "$dir"/Mercenary2.save[0-9] "$2/"
}

# The rebuilt original slave must equal the installed one byte for byte.
game_original() {
  (cd "$GAME_ROOT" &&
    env -u GAME_DIR -u SLAVE_FILE -u SOURCE VARIANT=Damocles-original "$COMMON/build.sh" release > /dev/null &&
    cmp tmp/build/release/Damocles-original.Slave tmp/game/Damocles/Damocles.slave) &&
    echo "original: identical to the shipped slave"
}

# The original, and the harness's unit tests (no emulator).
game_check() {
  game_original &&
    (cd "$GAME_ROOT" && python3 -m unittest discover -s tools -p 'test_*.py' -q)
}
