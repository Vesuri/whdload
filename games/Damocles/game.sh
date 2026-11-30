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

# The harness's unit tests (no emulator).
game_check() {
  (cd "$GAME_ROOT" && python3 -m unittest discover -s tools -p 'test_*.py' -q)
}
