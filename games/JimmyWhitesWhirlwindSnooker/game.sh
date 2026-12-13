# Jimmy White's Whirlwind Snooker: build hook (common/template/game.sh lists the hooks).

# The slave INCBINs SaveDat.6CA.RNC and SaveDat.6B4.RNC, the game's initial saved-game and
# score tracks, RNC-packed, which it writes when the player re-initialises them. They are
# game bytes from the install package (JimmyWhiteSnookerInstall/source/), so they are not
# tracked: the build copies them from the unpacked package into the ignored tmp/include
# (INCLUDES), each checked against its hash, and the release packager ships them in the
# source drawer as before.
SAVEDAT_SHA256="SaveDat.6CA.RNC:75d22b9b17b0f31847f9fee9385a6f2c37f530e1580274546c11d025aa9a8ece SaveDat.6B4.RNC:92ec7af04177bcb67779746da2bceeb5016ea1fa8a90dce8164d453fb6321790"

game_build() {
  local entry name sum from dst="$GAME_ROOT/tmp/include"
  mkdir -p "$dst"
  for entry in $SAVEDAT_SHA256; do
    name=${entry%%:*} sum=${entry#*:}
    from="$GAME_ROOT/tmp/game/JimmyWhiteSnookerInstall/source/$name"
    [ -f "$from" ] || die "no tmp/game/JimmyWhiteSnookerInstall/source/$name: run make unpack first"
    [ "$(shasum -a 256 "$from" | cut -d' ' -f1)" = "$sum" ] || die "$from differs from its pinned hash"
    cp -f "$from" "$dst/$name"
  done
  vasm_build "$1" "$2"
}
