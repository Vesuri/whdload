# Alien Breed 3D hooks (common/template/game.sh lists them).

# SetPatch 40.16 ($SETPATCH) before WHDLoad, as a real Amiga's startup runs it; NOSETPATCH=1
# leaves it out. The binary goes onto DH0 here; the line goes into the startup-sequence in
# game_setup, after common/run.sh has written it.
game_drives() {
  [ "${NOSETPATCH:-0}" = 1 ] && return 0
  mkdir -p "$1/c"
  cp -f "$SETPATCH" "$1/c/SetPatch"
  chmod u+w "$1/c/SetPatch"
}

# The launcher may set the machine up more than once; the line goes in once.
game_setup() {
  local seq="$DH0/s/startup-sequence"
  [ "${NOSETPATCH:-0}" = 1 ] && return 0
  grep -q '^DH0:c/SetPatch' "$seq" && return 0
  awk '/^Stack / && !sp { print "DH0:c/SetPatch QUIET"; sp = 1 } { print }' "$seq" > "$seq.new"
  mv "$seq.new" "$seq"
}

# BUILD=original (-DORIGINAL) must rebuild Psygore's two slaves byte for byte; the release
# build adds Enhanced resolution (CUSTOM5).
game_check() {
  (cd "$GAME_ROOT" || exit 1
    for v in $VARIANTS; do
      env -u GAME_DIR -u SLAVE_FILE -u SOURCE VARIANT="$v" "$COMMON/build.sh" original > /dev/null &&
        cmp "tmp/build/original/$v.Slave" "tmp/game/AlienBreed3DHD/$v.slave" || exit 1
    done) && echo "original: both slaves identical to Psygore's" && game_check_cd32
}

# The CD32 version's Enhanced resolution is the $c4dc one's, mapped (tools/port.py): every
# site maps, the bytes each patch replaces are the same, and src/cd32.s and cd32segs.s are
# current. The two executables unpacked first when they are not.
game_check_cd32() {
  (cd "$GAME_ROOT" || exit 1
    [ -f tmp/exe/abd ] || python3 tools/exe.py > /dev/null || exit 1
    [ -f tmp/exe-cd32/abd ] || python3 tools/exe.py tmp/game/AlienBreed3DCD32/data/abd tmp/exe-cd32 > /dev/null || exit 1
    python3 tools/port.py check > tmp/port-check.txt || { grep -v ' code\| references' tmp/port-check.txt | tail -5; exit 1; }
  ) && echo "CD32: every site mapped, src/cd32.s and src/cd32segs.s current"
}
