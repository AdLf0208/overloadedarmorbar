#!/usr/bin/env bash
# In-game proof for Overloaded Armor Bar (client tier, first publication 0.1.0).
#
# The package's `health_hud` hook replaces the armour row and shares its pure
# plan with a client probe command. `ctl chat "/oab plan N"` is the parsed HUD
# readback; `ctl chat "/oab hud"` reports the live armour the hook actually saw;
# `ctl screenshot` samples the tier colour on the HUD itself. The same run on
# the unmodded control game knows no /oab command and draws no orange pixel,
# and SELFTEST=1 inverts the parsed assertion so the run must fail.
#
# Slice 2 also writes the client config through the port's own /oab config
# probe (a real ConfigFiles::write + read-back on the client) and asserts the
# parsed empty=5 / emptydraw=5 fields and the extra empty-sprite pixels.
set -uo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/overloadedarmorbar
CTL=${CTL:?CTL must name the launcher-built horizon-ctl}
GAME=${GAME:?GAME must name the game carrying overloadedarmorbar.hmod}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
TMP=${E2E_TMP:-/tmp/opencode}
SOCK=${SOCK:-$TMP/overloadedarmorbar-e2e.sock}
EVIDENCE=${EVIDENCE:-$CLONE/ports/_shared/evidence/overloadedarmorbar-e2e}
SELFTEST=${SELFTEST:-0}

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing game: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
mkdir -p "$TMP" "$(dirname "$SOCK")" "$EVIDENCE"

SCRATCH=$(mktemp -d "$TMP/overloadedarmorbar-home.XXXXXX")
HOME_DIR=$SCRATCH/home
mkdir -p "$HOME_DIR"
export HORIZON_HOME=$HOME_DIR
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1

ctl() { "$CTL" --socket "$SOCK" "$@"; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 60 >&2 2>/dev/null || true; exit 1; }
pass() { echo "PASS: $*"; }
say() { echo "== $*"; }

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # game world [socket]
    local game=$1 world=$2 sock=${3:-$SOCK}
    rm -f "$sock"
    # Survival: Horizon's health-HUD pass (and so `health_hud`) is skipped in
    # creative, so the live readback needs a survival player.
    "$CTL" --socket "$sock" launch --game "$game" --world "$world" --seed 20261105 \
        --offscreen --wait --game-dir "$SCRATCH/game" --resources "$RES" \
        >"$SCRATCH/launch.json" 2>&1 \
        || { cat "$SCRATCH/launch.json" >&2; return 1; }
    "$CTL" --socket "$sock" wait-ready 180 >/dev/null 2>&1 \
        || { echo "wait-ready failed" >&2; return 1; }
    echo "  launched $world: $(jq -c '{ok, screen, player: .player.position}' <"$SCRATCH/launch.json" 2>/dev/null)"
}

# A native mod command goes through player chat; `ctl command` runs the
# console path and bypasses it. Chat history is never cleared, so diff the
# message list before and after to return only what this call added.
probe() { # <full command without the leading slash> [socket]
    local sock=${2:-$SOCK} before after
    before=$("$CTL" --socket "$sock" messages 100 | jq -c '.chat')
    echo "== ctl chat \"/$1\"" >&2
    "$CTL" --socket "$sock" chat "/$1" >/dev/null 2>&1
    "$CTL" --socket "$sock" wait 2 >/dev/null 2>&1
    after=$("$CTL" --socket "$sock" messages 100 | jq -c '.chat')
    echo "  before=$before" >&2
    echo "  after =$after" >&2
    jq -r -n --argjson b "$before" --argjson a "$after" '
        ($b | group_by(.) | map({k: .[0], n: length})) as $B
        | ($a | group_by(.) | map({k: .[0], n: length})) as $A
        | [ $A[] | . as $x
            | (($B | map(select(.k == $x.k)) | .[0].n) // 0) as $bn
            | range(0; $x.n - $bn) | $x.k ]
        | .[]'
}

expect_line() { # label wanted actual
    if printf '%s\n' "$3" | grep -Fq "$2"; then
        if [ "$SELFTEST" = 1 ]; then
            fail "selftest: $1 emitted the expected line; the inverted assertion (must be absent) fails"
        fi
        pass "$1: $2"
    else
        if [ "$SELFTEST" = 1 ]; then
            pass "selftest: $1 line absent as inverted"
        else
            fail "$1 emitted no '$2' (got: $3)"
        fi
    fi
}

scene() {
    ctl fill -24 69 -24 40 69 40 minecraft:stone >/dev/null || fail "cannot fill the test floor"
    ctl tp 8 70 8 >/dev/null || fail "cannot teleport"
    ctl look 0 30 >/dev/null || fail "cannot look down at the HUD row"
    ctl wait 4 >/dev/null
}

if [ "$SELFTEST" != 1 ]; then
    say "modded game: the parsed HUD plan"
    launch "$GAME" OverloadedArmorBarE2E || fail "cannot launch the modded game"
    scene

    out=$(probe 'oab plan 30')
    expect_line "plan-30" "oab armor=30 scale=1 icons=FFFFFNNNNN primary=#FF5500 secondary=#FFFFFF" "$out"

    out=$(probe 'oab plan 21')
    expect_line "plan-21" "oab armor=21 scale=1 icons=HNNNNNNNNN primary=#FF5500 secondary=#FFFFFF" "$out"

    out=$(probe 'oab plan 200')
    expect_line "palette-cap" "oab armor=200 scale=9 icons=FFFFFFFFFF primary=#7F00FF secondary=#7F00FF" "$out"

    say "live HUD readback: the hook's own armour value"
    out=$(probe 'oab hud')
    expect_line "hud-empty" "oab armor=0 scale=0 icons=NNNNNNNNNN primary=#FFFFFF secondary=#FFFFFF" "$out"

    ctl command "attribute @s minecraft:armor base set 30" || fail "attribute command failed"
    ctl wait 4 >/dev/null
    out=$(probe 'oab hud')
    expect_line "hud-armor-30" "oab armor=30 scale=1 icons=FFFFFNNNNN primary=#FF5500 secondary=#FFFFFF" "$out"

    say "screenshot pixel oracle: the second tier's colour on the HUD"
    ctl screenshot "$EVIDENCE/armor-30.png" >/dev/null 2>&1 || fail "cannot capture armor-30.png"
    [ -s "$EVIDENCE/armor-30.png" ] || fail "empty armor-30.png"
    counts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-30.png")
    orange=$(jq -r .orange <<<"$counts")
    empty_base=$(jq -r .empty <<<"$counts")
    echo "  armor-30: $counts"
    [ "$orange" -ge 20 ] || fail "armor=30 drew only $orange orange pixels (expected >= 20)"

    say "client config read: write both flags through the port's own probe"
    out=$(probe 'oab config showEmptyArmorIcons=true alwaysShowArmorBar=true')
    expect_line "config-write" "oab config showEmptyArmorIcons=true alwaysShowArmorBar=true empty=5" "$out"
    ctl wait 3 >/dev/null
    out=$(probe 'oab hud')
    expect_line "hud-empty-5" "empty=5 emptydraw=5" "$out"
    expect_line "hud-colours" "colors=#FFFFFF,#FF5500,#FFC747,#27FFE3,#00FF00,#7F00FF" "$out"

    ctl screenshot "$EVIDENCE/armor-empty.png" >/dev/null 2>&1 || fail "cannot capture armor-empty.png"
    [ -s "$EVIDENCE/armor-empty.png" ] || fail "empty armor-empty.png"
    ecounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-empty.png")
    empty_on=$(jq -r .empty <<<"$ecounts")
    echo "  armor-empty: $ecounts"
    [ "$empty_on" -gt "$((empty_base + 20))" ] \
        || fail "empty sprites gained only $((empty_on - empty_base)) pixels ($empty_base -> $empty_on, expected > +20)"

    say "changed tier colour: write a green colorValues and read the drawn frame"
    # Differential baseline: the default palette cannot have drawn green yet.
    green_base=$(jq -r .green <<<"$ecounts")
    echo "  green baseline on the default palette: $green_base"
    [ "$green_base" -lt 5 ] \
        || fail "the default palette already drew $green_base green pixels; the differential is not specific"
    out=$(probe 'oab config showEmptyArmorIcons=true alwaysShowArmorBar=true colorValues=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF')
    expect_line "color-write" "colors=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF" "$out"
    ctl wait 3 >/dev/null
    out=$(probe 'oab hud')
    expect_line "hud-green" "primary=#00FF00" "$out"
    ctl screenshot "$EVIDENCE/armor-green.png" >/dev/null 2>&1 || fail "cannot capture armor-green.png"
    [ -s "$EVIDENCE/armor-green.png" ] || fail "empty armor-green.png"
    gcounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-green.png")
    green=$(jq -r .green <<<"$gcounts")
    orange_now=$(jq -r .orange <<<"$gcounts")
    echo "  armor-green: $gcounts"
    [ "$green" -ge 20 ] || fail "the green tier drew only $green pixels (expected >= 20)"
    [ "$orange_now" -eq 0 ] \
        || fail "the orange tier is still drawn ($orange_now px) after the palette change"

    say "external client-toml reload: edit the config file behind the port's back"
    # The game wrote config/overloadedarmorbar-client.toml under the scratch
    # game dir when the Client config loaded. The pin polls it once a second
    # (native_configs.rs `due`/`changed`: a content change fires
    # `config_reloading`; the same text written again does not). No /oab call
    # happens in this leg — only the external file edit, a wait past the poll,
    # and the read-only /oab hud readout plus a screenshot.
    cfg_file=$(find "$SCRATCH" -name 'overloadedarmorbar-client.toml' 2>/dev/null | head -1)
    [ -n "$cfg_file" ] || fail "the game wrote no overloadedarmorbar-client.toml under $SCRATCH"
    echo "  config file: $cfg_file"
    [ -f "$cfg_file" ] || fail "config file missing: $cfg_file"
    # Put the file back to the flags-off default palette through the probe, so
    # the reload leg starts from a known state with no empty sprites drawn and
    # the png_counts.py empty anchor (the orange tier icons) is present.
    out=$(probe 'oab config showEmptyArmorIcons=false alwaysShowArmorBar=false colorValues=#FFFFFF,#FF5500,#FFC747,#27FFE3,#00FF00,#7F00FF')
    expect_line "reload-baseline-write" "empty=5" "$out"
    ctl wait 3 >/dev/null
    out=$(probe 'oab hud')
    expect_line "reload-baseline-hud" "empty=5 emptydraw=0" "$out"
    ctl screenshot "$EVIDENCE/armor-reload-before.png" >/dev/null 2>&1 || fail "cannot capture armor-reload-before.png"
    rcounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-reload-before.png")
    reload_empty_base=$(jq -r .empty <<<"$rcounts")
    echo "  reload before: $rcounts"

    # Control: rewrite the file with the same (flags-off) text. The content is
    # unchanged, so the pin's content-based `changed()` must NOT fire and the
    # readout must stay emptydraw=0 — a touch without a content change does not
    # reload (native_configs.rs: `a_change_reloads_once_and_a_touch_without_one_does_not`).
    cp "$cfg_file" "$SCRATCH/overloadedarmorbar-client.default.toml"
    cat "$cfg_file" >"$cfg_file.tmp"
    mv "$cfg_file.tmp" "$cfg_file"
    ctl wait 30 >/dev/null
    out=$(probe 'oab hud')
    expect_line "reload-same-text-control" "empty=5 emptydraw=0" "$out"
    ctl screenshot "$EVIDENCE/armor-reload-control.png" >/dev/null 2>&1 || fail "cannot capture armor-reload-control.png"
    ccounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-reload-control.png")
    reload_empty_control=$(jq -r .empty <<<"$ccounts")
    echo "  reload same-text control: $ccounts"
    [ "$reload_empty_control" -le "$((reload_empty_base + 20))" ] \
        || fail "a same-text rewrite changed the empty pixels ($reload_empty_base -> $reload_empty_control); the control is not clean"

    # Reload leg: write the flags ON behind the port's back, in the exact
    # default palette. No /oab command runs until the poll has picked it up.
    cat >"$cfg_file.tmp" <<'TOML'
# Overloaded Armor Bar client config (read by the Horizon port)
alwaysShowArmorBar = true
showEmptyArmorIcons = true
colorValues = ["#FFFFFF", "#FF5500", "#FFC747", "#27FFE3", "#00FF00", "#7F00FF"]
TOML
    mv "$cfg_file.tmp" "$cfg_file"
    # Wait past the pin's once-a-second config poll (native_configs.rs `due`:
    # CHECK_EVERY = 1 s) before reading anything. The HUD hook draws from
    # `config::snapshot()` (the cache `config_reloading` fills), so the
    # screenshot below is the decisive proof the reload hook fired — the
    # `/oab hud` read-back re-reads by mtime and is corroboration only.
    ctl wait 30 >/dev/null
    reload_hud=$(probe 'oab hud')
    echo "  reload hud after external edit: $reload_hud"
    expect_line "reload-external-edit" "empty=5 emptydraw=5" "$reload_hud"
    ctl screenshot "$EVIDENCE/armor-reload-after.png" >/dev/null 2>&1 || fail "cannot capture armor-reload-after.png"
    acounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-reload-after.png")
    reload_empty_after=$(jq -r .empty <<<"$acounts")
    echo "  reload after: $acounts"
    [ "$reload_empty_after" -gt "$((reload_empty_base + 20))" ] \
        || fail "the external client-toml edit did not raise the empty pixels ($reload_empty_base -> $reload_empty_after, expected > +20)"

    ctl quit >/dev/null 2>&1 || true
    sleep 2
    pass "modded legs: parsed plan, live HUD readback, tier pixels, client config read and external client-toml reload"

    if [ -n "$CONTROL_GAME" ] && [ -x "$CONTROL_GAME" ]; then
        say "unmodded control: no /oab command and no tier colour"
        CSOCK=$TMP/overloadedarmorbar-control.sock
        launch "$CONTROL_GAME" OverloadedArmorBarControl "$CSOCK" || fail "cannot launch the control game"
        ctl2() { "$CTL" --socket "$CSOCK" "$@"; }
        "$CTL" --socket "$CSOCK" fill -24 69 -24 40 69 40 minecraft:stone >/dev/null || fail "control fill failed"
        "$CTL" --socket "$CSOCK" tp 8 70 8 >/dev/null || fail "control teleport failed"
        "$CTL" --socket "$CSOCK" command "attribute @s minecraft:armor base set 30" >/dev/null || true
        "$CTL" --socket "$CSOCK" wait 4 >/dev/null
        out=$(probe 'oab plan 30' "$CSOCK")
        # The vanilla dispatcher answers an unknown command with its own error
        # text; what must be absent is the mod's distinctive parsed readout.
        printf '%s\n' "$out" | grep -Fq 'oab armor=' \
            && fail "the unmodded control answered /oab: $out" || true
        pass "control: no /oab plan readback (vanilla unknown-command text only)"
        "$CTL" --socket "$CSOCK" screenshot "$EVIDENCE/control.png" >/dev/null 2>&1 || fail "control screenshot failed"
        ccounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/control.png")
        corange=$(jq -r .orange <<<"$ccounts")
        echo "  control: $ccounts"
        [ "$corange" -eq 0 ] || fail "the unmodded control drew $corange orange pixels"
        "$CTL" --socket "$CSOCK" quit >/dev/null 2>&1 || true
        sleep 2
        pass "control: no probe line and no tier-colour pixels"
    fi
else
    say "SELFTEST: invert the central parsed assertion"
    launch "$GAME" OverloadedArmorBarSelfTest || fail "cannot launch the modded game"
    scene
    out=$(probe 'oab plan 30')
    if printf '%s\n' "$out" | grep -Fq 'oab armor=30 scale=1 icons=HHHHHNNNNN'; then
        fail "selftest: the inverted (wrong) plan was emitted, so the oracle did not reject it"
    else
        pass "selftest: the inverted plan was rejected as expected"
    fi
    [ -z "$out" ] && fail "selftest: no probe line at all; the parsed oracle cannot fail"

    say "SELFTEST: invert the client-config assertion (expect empty=0)"
    ctl command "attribute @s minecraft:armor base set 30" >/dev/null 2>&1 || fail "attribute command failed"
    ctl wait 4 >/dev/null
    out=$(probe 'oab config showEmptyArmorIcons=true alwaysShowArmorBar=true')
    ctl wait 3 >/dev/null
    out=$(probe 'oab hud')
    if printf '%s\n' "$out" | grep -Fq 'empty=0'; then
        fail "selftest: the inverted config line (empty=0) was emitted, so the oracle did not reject it"
    else
        pass "selftest: empty=0 absent as inverted (the readout really reports empty=5)"
    fi
    say "SELFTEST: invert the changed-colour assertion (expect the orange row to remain)"
    out=$(probe 'oab config showEmptyArmorIcons=true alwaysShowArmorBar=true colorValues=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF')
    ctl wait 3 >/dev/null
    ctl screenshot "$EVIDENCE/armor-green-selftest.png" >/dev/null 2>&1 || fail "cannot capture armor-green-selftest.png"
    gcounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-green-selftest.png")
    green=$(jq -r .green <<<"$gcounts")
    orange_now=$(jq -r .orange <<<"$gcounts")
    echo "  selftest armour-green: $gcounts"
    if [ "$orange_now" -gt 0 ]; then
        fail "selftest: the inverted assertion (orange must remain) unexpectedly held; the oracle did not reject it"
    else
        pass "selftest: inverted colour assertion rejected (orange gone, green=$green)"
    fi

    say "SELFTEST: invert the external client-toml reload assertion (expect the flags-off default to remain)"
    cfg_file=$(find "$SCRATCH" -name 'overloadedarmorbar-client.toml' 2>/dev/null | head -1)
    [ -n "$cfg_file" ] || fail "selftest: the game wrote no overloadedarmorbar-client.toml under $SCRATCH"
    out=$(probe 'oab config showEmptyArmorIcons=false alwaysShowArmorBar=false colorValues=#FFFFFF,#FF5500,#FFC747,#27FFE3,#00FF00,#7F00FF')
    ctl wait 3 >/dev/null
    out=$(probe 'oab hud')
    if printf '%s\n' "$out" | grep -Fq 'empty=5 emptydraw=0'; then
        pass "selftest: the flags-off baseline readout is empty=5 emptydraw=0"
    else
        fail "selftest: the flags-off baseline readout is wrong: $out"
    fi
    ctl screenshot "$EVIDENCE/armor-reload-before-selftest.png" >/dev/null 2>&1 || fail "cannot capture armor-reload-before-selftest.png"
    srcounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-reload-before-selftest.png")
    reload_empty_base=$(jq -r .empty <<<"$srcounts")
    cat >"$cfg_file.tmp" <<'TOML'
# Overloaded Armor Bar client config (read by the Horizon port)
alwaysShowArmorBar = true
showEmptyArmorIcons = true
colorValues = ["#FFFFFF", "#FF5500", "#FFC747", "#27FFE3", "#00FF00", "#7F00FF"]
TOML
    mv "$cfg_file.tmp" "$cfg_file"
    ctl wait 30 >/dev/null
    reload_hud=$(probe 'oab hud')
    echo "  selftest reload hud after external edit: $reload_hud"
    # The inverted assertion: the flags-off default was expected to remain, so
    # the real reload (emptydraw=5) must be rejected by this leg.
    if printf '%s\n' "$reload_hud" | grep -Fq 'empty=5 emptydraw=5'; then
        fail "selftest: the external reload fired (emptydraw=5), so the inverted expectation (must stay) was not rejected (selftest, must fail)"
    else
        pass "selftest: inverted external-reload assertion rejected (no emptydraw=5)"
    fi
    ctl screenshot "$EVIDENCE/armor-reload-after-selftest.png" >/dev/null 2>&1 || fail "cannot capture armor-reload-after-selftest.png"
    sacounts=$(python3 "$PORT/tools/png_counts.py" "$EVIDENCE/armor-reload-after-selftest.png")
    reload_empty_after=$(jq -r .empty <<<"$sacounts")
    echo "  selftest reload after: $sacounts"
    [ "$reload_empty_after" -gt "$((reload_empty_base + 20))" ] \
        || fail "selftest: the external reload did not raise the empty pixels ($reload_empty_base -> $reload_empty_after), so the inverted expectation (must stay) did not reject it (selftest, must fail)"
    fail "the SELFTEST leg failed on purpose"
fi
