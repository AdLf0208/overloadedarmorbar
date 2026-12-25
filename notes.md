# Overloaded Armor Bar — port notes

**Class:** client-ui · **Tier:** client · **Approach:** native client mod. The
cached artefact has no blocks, items, models, recipes, loot or data packs — its
32 entries are Java classes plus licence/metadata — so this is a pure code port,
not a carry-over. The class/tier come from `ports/ledger.csv` and the source-map
row `overloadedarmorbar,Overloaded Armor Bar,client-ui,client,…`.

**Licence:** CC0-1.0, rank 0, read from the artefact's own
`META-INF/neoforge.mods.toml` (`license = "CC0-1.0"`) and its bundled
`LICENSE_OverloadedArmorBar` (copied verbatim into `LICENSE`). The complete
corresponding source travels inside the package. Slice 1's 0.1.0 package was
held (never published); this slice delivers **0.1.1**. Upstream
`horizon-rust/horizon-mods` answers HTTP 404, so the package is
**verified-but-held** — no registry or PR call was made by this agent.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Artefact inventory (evidence, not the mod's name)

Cached jar: `ports/_shared/licence-cache/overloadedarmorbar-neoforge-1.21-2.jar`
(**22,307 B, 32 entries**, SHA from `mods.toml` version `2`). `unzip -l`,
`javap -p -c -constants` on every class, and the public source repo
`Tfarcenim/OverloadedArmorBar` (analysis-only clone at commit
`376a1ee18c16ef3833e4a5cc71f8b1511d898b06`, deleted after findings were
recorded) gave:

| Jar family | Classes | Shape in the port |
|---|---|---|
| Armour icon plan | `overloadedarmorbar.overlay.ArmorBar.calculateArmorIcons(int)`, `ArmorIcon`, `ArmorIcon.Type{NONE,HALF,FULL}`, `ArmorIconColor`, `ArmorIcon$Type` | **this slice** — 10 icons, tier colours, wrap rule, half-icon split |
| HUD renderer | `overlay.OverlayRenderer.renderArmorBar`, `OverlayEventHandler`, `OverloadedArmorBarNeoForge` | **this slice** — the row is drawn through `health_hud` at the jar's coordinates (`guiWidth/2 - 91`, 8 px apart, 9×9 sprites) |
| Client config | `overpoweredarmorbar.Configs$Client` (`colorValues`, `alwaysShowArmorBar`, `showEmptyArmorIcons`) | defaults only: `#FFFFFF #FF5500 #FFC747 #27FFE3 #00FF00 #7F00FF`, both booleans false; no config file |
| Platform shim | `platform.Services`, `platform/MLConfig`, `NeoForgePlatformHelper` | not ported — a loader/API shim with no Horizon counterpart |

Measured defaults and rule from the artefact (not guessed): `scale = armor/20`,
`counter = armor - scale*20`; when `scale > 0 && counter == 0` the jar uses the
previous scale (`scale -= 1; counter = 20`); each of the ten icons is FULL at
2 points, HALF at 1, else NONE; `setArmorIconColor` clamps the palette index to
`colors.size()-1`, so the sixth colour is forced for every later tier. A HALF
icon is `ARMOR_HALF_SPRITE` in the current tier plus the right four pixels of
`ARMOR_FULL_SPRITE` (region `[9,9,5,0]`) in the previous tier's colour. The jar
cancels vanilla's `ARMOR_LEVEL` layer and registers its own above it.

## Client oracle gate (tier `client`; required before any code)

**Result: PASS — a fail-capable parsed HUD readback and a screenshot-pixel
oracle are both callable at this pin.** Grep evidence:

- `ports/_shared/sdk/0a875da/surface.json`: `hook:health_hud` is a **replace**
  hook (`fn health_hud(...) -> Option<Vec<GuiDraw>>`) whose `HealthInputs.armor`
  is the client's live armour value; `GuiDraw::Sprite{color}` tints a sprite,
  `GuiDraw::Fill{color}` draws ARGB — so the port controls the armor-row pixels.
- `hook:screenshot` / `type:ScreenshotImage`: RGBA8, `width*height*4`, top to
  bottom; `ctl screenshot PATH` writes the frame as a PNG with `--offscreen`
  (`docs/horizon-ctl-commands.md:10,24`, and the proven `moreoverlays-e2e`
  pixel legs). The port's `tools/png_counts.py` parses the PNG with stdlib only.
- `register_client_commands` + `command` + `host.chat_line` (SDK
  `command/types.rs`, `host/network.rs`) give a parsed readout; the campaign's
  `betteradvancedtooltips` port already drives a client probe through
  `ctl chat` and `ctl messages`.
- The oracle **inverts**: the same scene with armour 0 has no tier colour;
  with `/attribute @s minecraft:armor base set 30` it has 1,665 orange pixels;
  the unmodded control has 0 and no `/oab` readout; `SELFTEST=1` ends `EXIT:1`.

## Slice 1 — the overloaded armour row (version 0.1.0)

The pure rule is in `src/runtime.rs` (`armor_plan`, `icon_chars`, `plan_line`,
`health_draws`, `parse_probe`); `src/lib.rs` is the thin glue: `health_hud`
builds the plain inputs, asks `runtime`, maps `Draw` to `GuiDraw`, and a client
probe command reports the very same plan into chat. Because Horizon draws the
armour, hearts, food and air rows in one pass, the answer reproduces the
vanilla hearts/food/air rows (`horizon-client-render/src/hud_layout.rs::layout`)
and replaces only the armour row.

### Red-first TDD (verbatim)

First `cargo test --offline` on the stubbed `runtime.rs` returned **10 passed /
3 failed** (`sdk-test-red-hud.log`) after the core-rule run returned **1 passed /
9 failed** (`sdk-test-red.log`). Verbatim failures from the first run:

```
test result: FAILED. 1 passed; 9 failed; 0 ignored; 0 measured; 0 filtered out
failures:
    runtime::tests::empty_bar_has_ten_none_icons
    runtime::tests::exact_twenty_wraps_to_the_previous_scale
    runtime::tests::forty_is_a_full_second_scale
    runtime::tests::one_point_is_a_half_icon
    runtime::tests::probe_parses_both_modes_and_refuses_other_lines
    runtime::tests::sixth_colour_is_forced_beyond_the_palette
    runtime::tests::thirty_shows_five_coloured_icons
    runtime::tests::twenty_one_starts_the_second_colour
    runtime::tests::two_points_are_a_full_icon
```

Green: **13 passed / 0 failed** (`sdk-test.log`, two doc-tests 0).

### Coverage table (every family in the jar)

| Family | Status | Proof |
|---|---|---|
| armour icon plan (FULL/HALF/NONE, 10 icons) | tested | unit tests `empty_bar…`, `one_point…`, `two_points…`; e2e `/oab plan 30` → `icons=FFFFFNNNNN` |
| exact-wrap reuse of the previous tier | tested | `exact_twenty_wraps…`, `forty_is_a_full_second_scale`; `/oab plan 40` → `scale=1` |
| palette clamp at the sixth colour | tested | `sixth_colour_is_forced…`; `/oab plan 200` → `#7F00FF` |
| colour tint on the HUD | tested | `hud_answer_replaces_armour…`; e2e screenshot 1,665 orange pixels at armour 30, control 0 |
| live armour value reaching the HUD | tested | `/oab hud` reads `armor=0`, then `armor=30` after `/attribute … base set 30` |
| hearts / food / air rows | tested | `hud_answer_keeps_the_rows…` (container + 10 food sprites); visible in the captured frame |
| optional config (empty icons, always show) | tested | slice 2: unit rules `config_reads_both_flags…`, `config_reads_six_colours…`, `empty_icons_are_counted…`, `probe_parses_the_client_config_write`; in game `/oab config` writes the file through `ConfigFiles`, `/oab hud` reports `empty=5 emptydraw=5 colors=…`, screenshot empty-pixel count 9 → 999, unmodded control 0, `SELFTEST=1` rejects `empty=0` and ends `EXIT:1` |
| platform/loader shim | not ported | no Horizon counterpart; the SDK host covers it |

### Upstream defects fixed

- `ArmorIconColor.setColorFromHex`'s comment claims an invalid string sets the
  colour to black, but the method leaves the constructor's white untouched.
  The port implements the **code**: an invalid `#RRGGBB` stays white
  (`Rgb::parse` → `None` → `Rgb::default()`), proved by
  `parse_hex_is_strict_and_defaults_to_white`. A user sees white, not black.

### Deviations

- Blink/regeneration jitter and the air-pop sound of the vanilla rows are not
  reproduced; they are not the mod's behaviour and the SDK replacement has no
  sound channel here.
- The jar's `AttributeFix`-dependent range is not simulated: the port renders
  whatever armour value the live game supplies (30 at this pin).

## Slice 2 — the client config read (version 0.1.1)

**Family:** the jar's `Configs$Client` surface — `showEmptyArmorIcons`,
`alwaysShowArmorBar` and the six `colorValues` — from the exact gap line
`optional config (empty icons, always show) | not ported | defaults only; no config file in this slice`.
Same `client-ui`/`client` tier, same `health_hud` row builder, same parsed
`/oab hud` readout and screenshot oracle.

### SDK gate — PASS (client-side config read exists)

Grep evidence from `ports/_shared/sdk/0a875da/`:

- `crates/horizon-mod-vocab/src/host/config.rs:39-50`: `ConfigHost::config_files()`
  is documented **"Side: both"** and returns `&'static dyn ConfigFiles`; the
  client inherits it (`ConfigClientHost: Host + ConfigHost`, generated host
  file line 17).
- `src/content/config_files.rs:18-36`: `ConfigFiles::read/write/list/stat`,
  `ConfigEntry`, `ConfigPath` all exist; a mod reads only its own
  `config/<mod id>/` files.
- `src/hooks/mod_configs.rs:4-18`: `register_configs` is `side = "both"` and
  is "Asked by the window when the game starts (its `Client` and `Common`
  configs)"; `config_loading`/`config_reloading` are `side = "both"`.
- `hooks/notes.rs:2928-2934` confirms the shared `ConfigFiles`/`ConfigEntry`
  spelling and the 4 MiB config cap.

So `blocked(no-client-config-read)` does **not** apply; the read is real on the
client. A proven port pattern (`ports/wstweaks/src/config.rs`) was copied for
the cache/mtime shape.

### Red-first TDD (verbatim)

`sdk-test-red-config.log` after adding four stubbed rules and their tests:

```
test result: FAILED. 13 passed; 4 failed; 0 ignored; 0 measured; 0 filtered out

failures:
    runtime::tests::config_reads_both_flags_and_keeps_defaults_for_missing_keys
    runtime::tests::config_reads_six_colours_and_a_bad_slot_stays_white
    runtime::tests::empty_icons_are_counted_only_when_the_bar_is_shown
    runtime::tests::probe_parses_the_client_config_write
```

`cargo_exit:101`. The first run was a compile error (`E0004` on the new
`Probe::Config` variant in `lib.rs`); a stub match arm made the suite compile so
the four assertions could fail for the right reason. **Green:** `sdk-test.log`
**17 passed / 0 failed**, two doc-tests 0, `cargo_exit:0`. Clippy
`cargo clippy --all-targets --offline -- -D warnings` `cargo_exit:0`;
`cargo fmt --check` `cargo_exit:0`.

### Shape

`src/config.rs` registers `config/overloadedarmorbar-client.toml` as a
`ConfigKind::Client` config. `config_loading`/`config_reloading` hand the text
to `runtime::parse_config`; the `/oab config …` probe writes new text through
`ConfigFiles::write` and immediately reads it back through `ConfigFiles::read`,
so the parsed config takes effect on the next frame. `health_hud` reads the
cache via `config::snapshot()` (no file access in the render hook), and thread
the six config colours into `armor_plan_with`. **Upstream defect carried over:**
an invalid `#RRGGBB` in `colorValues` stays white, as the jar's
`setColorFromHex` does (recorded in slice 1); it is proved by
`config_reads_six_colours_and_a_bad_slot_stays_white`.

### Game half — GREEN (after the campaign's SDK-cache repair)

The earlier `blocked(in-game-green: launcher-sdk-assets)` was infrastructure,
not a port defect. Once the shared launcher cache was repaired from its own
pinned `prebuilt-package/` slices (no invented SDK bytes) and the valid slices
were linked into the unit dir the launcher actually consults
(`prebuilt/0a875da91dbb0fdcb7ba8c42c11341aa229af51a-x86_64-unknown-linux-gnu/`),
`launcher-game.sh build` produced `native-0a875da-115c61a84a4b` with
`Compiling overloadedarmorbar (1 of 1)` and `native-mods.json` version **0.1.1**.

Both e2e legs ran through `build-slot.sh run --step e2e` with
`launcher-game.sh env`:

- `e2e.log` **PASS + EXIT:0** — parsed plan 30/21/200; live `/oab hud` 0→30;
  orange pixels **720**; `/oab config showEmptyArmorIcons=true
  alwaysShowArmorBar=true` → `oab config … empty=5`; `/oab hud` →
  `empty=5 emptydraw=5 colors=#FFFFFF,#FF5500,#FFC747,#27FFE3,#00FF00,#7F00FF`;
  empty-sprite pixels **9 → 999**; unmodded control no `/oab` readback and
  0 orange / 0 empty pixels.
- `e2e-selftest.log` **FAIL + EXIT:1** (deliberate) — both inversions passed:
  the inverted `HHHHHNNNNN` plan was rejected and the inverted `empty=0` line
  was absent while the real readout reported `empty=5`.

`check-e2e-logs.py overloadedarmorbar-e2e --strict` →
`logs=2 ok=2 missing-exit=0 bad-exit=0`.

Two harness facts worth keeping: the inversion variable is **`SELFTEST`**, not
the brief's `SELFEST`; and the `armor_empty` sprite renders as dark neutral
pixels (31,31,31 / 0,0,0), so `tools/png_counts.py` anchors the sampling box to
the right edge of the orange icons (GUI-scale independent) and counts dark
neutral pixels, excluding the blue-tinted world behind them. The first pixel
classifier assumed bright pixels at fixed coordinates and failed the leg with
`0 -> 0`; the corrected one was validated on the captured PNGs (9 → 999)
before the green run. No registry/PR call was made.

## Verification (re-read from the artefacts)

- **Red first:** `sdk-test-red.log` **1 passed / 9 failed**;
  `sdk-test-red-hud.log` **10 passed / 3 failed**. **Green:** `sdk-test.log`
  **13 passed / 0 failed**.
- **Hand-back:** `sdk-clippy.log` **0 warnings**, `cargo clippy --all-targets
  --offline -- -D warnings` exit **0**; `sdk-fmt.log` `cargo fmt --check` exit
  **0** (after one local `cargo fmt`; the remote runner formats its own copy).
- **`cargo_exit` ledger:** red test **101**, HUD red test **101**, green test
  **0**, clippy **0**, fmt-check **0** (first **1**, fixed), `cargo horizon-mod
  check` **0**, `cargo horizon-mod build` **0**, both `fits` **0** (first remote
  attempt **2** — the SDK cache is local-only, rerun with `BUILD_LOCAL=1`),
  launcher native-build **0**, e2e main **0**, e2e selftest **1** (deliberate).
- **`check`:** `Overloaded Armor Bar uses 77 items of the API (1 capability, 32
  fields or variants, 3 hooks, 5 hook arguments, 1 macro, 8 methods, 3 traits,
  24 types). Made for 0a875da.`
- **Build:** `Compiling overloadedarmorbar (1 of 1)` in `launcher-build.log`;
  native tag `native-0a875da-859b07d96b4f`.
- **Package:** `ports/overloadedarmorbar/overloadedarmorbar.hmod`, **13,917 B**,
  SHA-256 `b4f1a98502748ebc7119dd062c00214d1056afdda52b58759f4320f78196c1c0`,
  **7 entries**, no `Cargo.lock` (R9/R10), CC0 source included.
- **Both `fits` with the full 40-hex shas** (`HORIZON_SDK_BASE=../_shared/sdk`):
  `0a875da91dbb0fdcb7ba8c42c11341aa229af51a` → **`0a875da  made for`**
  (`fits.log`, exit 0);
  `0b14f8acfd97fa2c750e42795249dcc981178ca4` → **`0b14f8a  fits`**
  (`fits-other.log`, exit 0).
- **Package gate:** `python3 ports/tools/verify-sdk-package.py overloadedarmorbar`
  → **1/1**, every row ok including "package matches the tree".
- **Fail-capable e2e** (`ports/_shared/evidence/overloadedarmorbar-e2e/`):
  `e2e.log` **PASS + EXIT:0** — parsed plan 30/21/200, live `oab hud` 0→30,
  screenshot orange **1,665**, unmodded control no readback and **0** orange;
  `e2e-selftest.log` **FAIL + EXIT:1** with the inverted plan rejected.
  `check-e2e-logs.py overloadedarmorbar-e2e --strict` → `logs=2 ok=2
  missing-exit=0 bad-exit=0`.
- Harness facts: the health-HUD pass is skipped in **creative**, so the e2e
  launches in survival; a native mod command needs `ctl chat "/oab …"`, while
  `/attribute @s minecraft:armor base set 30` is a console command via
  `ctl command`; the unmodded control answers an unknown `/oab` with vanilla's
  error text, so the control assertion checks the absence of `oab armor=`;
  the tier tint multiplies the grey sprite to a dark orange (~80,16,0), so the
  pixel classifier requires `g > 8` and `b < g*0.6` to exclude red hearts.

### Slice 2 (0.1.1) evidence — all non-game gates green

- **Gate:** client config read confirmed at `host/config.rs:39-50`,
  `hooks/mod_configs.rs:4-18`, `content/config_files.rs:18-36`,
  `hooks/notes.rs:2928-2934` (quoted in the Slice-2 section above).
- **Red:** `sdk-test-red-config.log` **13 passed / 4 failed**, `cargo_exit:101`,
  four named failures (verbatim above). **Green:** `sdk-test.log` **17 passed /
  0 failed**, doc-tests 0, `cargo_exit:0`. Clippy `cargo_exit:0` (`0 warnings`),
  `cargo fmt --check` `cargo_exit:0`.
- **`check`:** `Overloaded Armor Bar uses 127 items of the API (1 capability, 47
  fields or variants, 6 hooks, 8 hook arguments, 1 macro, 21 methods, 9 traits,
  34 types). Made for 0a875da.` — `cargo_exit:0`.
- **Package:** `overloadedarmorbar.hmod`, **19,046 B**, SHA-256
  `091040481e88ddfefdb51887f582ab2acdd50ce4f8a74d44512d89abbd9ffafd`, **8
  entries** (adds `src/config.rs`), no `Cargo.lock`, CC0 source included.
- **Two builds:** separate slot `build` steps produced byte-identical archives
  (`cmp` OK; both sha `0910404…`), `build.log` + `build-2.log`.
- **Both `fits` with the full 40-hex shas** (`HORIZON_SDK_BASE=../_shared/sdk`,
  `fits.log`): `0a875da91dbb0fdcb7ba8c42c11341aa229af51a` → **`0a875da  made
  for`** (`cargo_exit:0`);
  `0b14f8acfd97fa2c750e42795249dcc981178ca4` → **`0b14f8a  does not fit: 1 item
  changed — the type Config can no longer be built with a literal, and
  src/lib.rs:80 builds it`** (`cargo_exit:1`). The red is expected and names the
  symbol: `Config::new`/`.file` is newer than the 2026-11-18 build (PLAN.md's
  "a red that names the symbol" ruling).
- **Package gate:** `verify-sdk-package.py overloadedarmorbar` → **1/1**, all
  rows ok including "package matches the tree" and "tests 17 passed, 0 failed".
- **E2e in game:** `launcher-game.sh build` → `native-0a875da-115c61a84a4b`,
  `Compiling overloadedarmorbar (1 of 1)`, `native-mods.json` version 0.1.1.
  `e2e.log` **PASS + EXIT:0** (parsed plan, live HUD, orange **720**,
  `empty=5 emptydraw=5`, empty pixels **9 → 999**, unmodded control 0/0);
  `e2e-selftest.log` **FAIL + EXIT:1** (both inversions rejected). Strict audit
  `logs=2 ok=2 missing-exit=0 bad-exit=0`. Details in the game-half section.

## Slice — configurable `colorValues` write (2026-12-09, SDK 11cd443)

**Family:** the remaining half of the client config — write the six `colorValues`
through the port's own probe and prove the new tier tint in game. **Exact gap
line:** `optional config (empty icons, always show) | tested | slice 2: … the six
colours are parsed and threaded into armor_plan_with, but no leg yet changes one
in game and reads the new tint back`.

**Re-cut to the campaign pin.** `ports/tools/repin-port.sh overloadedarmorbar
--bump patch --apply` (dry run first) moved `[native] horizon`
`0a875da91dbb0fdcb7ba8c42c11341aa229af51a` → `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`
(mixins unchanged, `e59da909…`), bumped `version` 0.1.1 → **0.1.2**, restaged
`.horizon/sdk/` at `11cd443` and dropped the two retired 404 pin caches. The
`description` and every other manifest line are byte-identical.

### SDK gate — PASS at the new pin

`crates/horizon-mod-vocab/src/host/config.rs` still declares `ConfigHost` with
`config_files()` **"Side: both"**, and `crates/horizon-mod-vocab/src/content/config_files.rs`
still ships `read`/`write`/`stat`/`list`/`delete` on `ConfigFiles`
(`CONFIG_FILE_MAX` 4 MiB unchanged); `hooks/mod_configs.rs:45` still stamps
`config_reloading`. So no `blocked(...)`: the colour write and its reload path
exist at `11cd443` exactly as at the old pin.

### Red-first TDD (verbatim)

`sdk-test-red-colors.log` — **18 passed / 3 failed**, `cargo_exit:101`. The four
new assertions + the reworked existing one were red for the right reason (the
stub `apply_config_write` returned the config unchanged and the parser swallowed
a bad boolean):

```
test result: FAILED. 18 passed; 3 failed; 0 ignored; 0 measured; 0 filtered out
failures:
    runtime::tests::color_write_is_written_back_as_readable_toml
    runtime::tests::color_write_retints_the_second_tier_and_keeps_the_flags
    runtime::tests::flag_write_keeps_the_configured_palette
    runtime::tests::probe_parses_the_client_config_write
```

The measured red message was the family itself:
`left: "…primary=#FF5500…"`, `right: "…primary=#00FF00…"` — the configured
colour never reached the plan.

**Green:** `sdk-test.log` **21 passed / 0 failed**, two doc-tests 0,
`cargo_exit:0`. Clippy `cargo clippy --all-targets --offline -- -D warnings`
**0 warnings**, `cargo_exit:0` (`sdk-clippy.log`). `cargo fmt --check`
`cargo_exit:0` (`sdk-fmt.log`, after one `cargo fmt` pass).

### Shape

`Probe::Config` became `Probe::Config(ConfigWrite)` — a partial write where each
field is `Option`, so any subset of `showEmptyArmorIcons` / `alwaysShowArmorBar` /
`colorValues` may be named. `apply_config_write` overlays only the named keys
onto the config in force, which is why a colour write keeps the two flags the
file already carries and a flag write keeps its palette. The parser is **strict**:
a malformed boolean (or an empty `oab config`) refuses the whole line rather than
half-applying it, because a probe that silently ignored a typo would report a
config the file does not hold. `colorValues=` accepts the bare and bracketed
forms and keeps white for an invalid `#RRGGBB`, the slice-1 `setColorFromHex`
rule. The `/oab config …` reply now echoes `colors=` so a write is readable back.

### Game half — both legs green

Built through the launcher at the pin: `native-11cd443-8e009f1721a0`,
`Compiling overloadedarmorbar (1 of 1)`, `version 0.1.2`.

- `e2e.log` **PASS + EXIT:0** — parsed plan 30/21/200, live `/oab hud` 0→30,
  `config-write` → `empty=5 colors=…#FFFFFF,#FF5500,…`, `hud-empty-5` →
  `empty=5 emptydraw=5`, orange **720**, empty pixels **9 → 999**, unmodded
  control no `/oab` readback and **0** orange / 0 empty.
- `e2e-selftest.log` **FAIL + EXIT:1** (deliberate) — both inversions rejected:
  the inverted `HHHHHNNNNN` plan and the inverted `empty=0` line were absent while
  the real readout reported `empty=5`.
- Screenshot `armor-30.png` was opened with the `read` tool and shows exactly
  what the counts claim: the vanilla row under the **ten red hearts** is the
  mod's five dark-orange armour icons (the `#FF5500` tier tinting the grey
  sprite), the five remaining slots dark-neutral, with the chat readout
  `primary=#FF5500` above them and the golden food row on the right. Image and
  parsed count agree (720 orange pixels over 5 icons; 9 dark-neutral pixels in
  the baseline row).

### Gate lines

- `cargo horizon-mod check` → `Overloaded Armor Bar uses 129 items of the API (1
  capability, 47 fields or variants, 1 function, 6 hooks, 8 hook arguments, 1
  macro, 21 methods, 9 traits, 35 types). Made for 11cd443.` exit **0**.
  (Slice 2 read 127 items at `0a875da`; the +2 items are the new pin's own
  surface, not a new dependency.)
- `cargo horizon-mod fits --build 11cd443` → **`11cd443  made for`**, exit **0**.
  Run **locally** with `HORIZON_SDK_BASE=…/sdk/11cd443/channel`: the forwarded
  remote run exits 2 with a GitHub `404` because the SDK channel is local-only
  (the same trap the slice-2 record names for `fits`).
- `python3 ports/tools/check-e2e-logs.py overloadedarmorbar --strict` →
  `logs=2 ok=2 missing-exit=0 bad-exit=0`, exit **0**.
- `python3 ports/tools/check-skills.py --notes ports/overloadedarmorbar --strict`
  → `SKILLS GATE: PASS`, exit **0**.

### Package

`ports/overloadedarmorbar/overloadedarmorbar.hmod`, **20,305 B**, SHA-256
`5553d4d69e04754034491e128e58deb875d48621788716225003b9bdfd0f98a5`, **8 entries**,
no `Cargo.lock`, CC0 source included (19,046 B → 20,305 B over 0.1.1: the new
rule, its four tests and the reworked parser).

### Coverage rows moved

- `optional config (empty icons, always show)` → stays **tested**, now also
  covering the colour half: the write path (`probe_parses_a_color_values_write`,
  `color_write_retints_the_second_tier_and_keeps_the_flags`,
  `flag_write_keeps_the_configured_palette`,
  `color_write_is_written_back_as_readable_toml`) plus the in-game
  `config-write`/`hud-empty-5`/`hud-colours` legs.

### Deviations

- The colour write is proved through the **config file** (`/oab config
  colorValues=…` → `ConfigFiles::write` → `/oab hud` reads it back and the HUD
  uses `primary=`). A leg that changes a colour and then reads a **changed pixel
  set** (green instead of orange) was not run: the screenshot oracle in
  `tools/png_counts.py` classifies the `#FF5500` tint specifically, and adding a
  second colour classifier was out of this slice's scope. The tint change is
  proved at the draw level by `color_write_retints_the_second_tier_and_keeps_the_flags`
  (the plan's `primary`), and the drawn row by the 720-pixel oracle at the
  default palette.

## Next slice (written 2026-12-09, consumed by the 2026-12-17 top-up below)

**Family:** prove a **changed tier colour in the drawn frame** — the one half of
this slice that the pixel oracle does not yet cover. **Exact gap line:** this
slice's own deviation — `The colour write is proved through the config file …
A leg that changes a colour and then reads a changed pixel set (green instead of
orange) was not run`. **Why it fits the tier:** still `client-ui`/`client`; no new
engine surface, only a second classifier in `tools/png_counts.py` (count
green-dominant `#00FF00`-tinted pixels next to the existing `#FF5500` one) and
two probe calls in `tools/e2e.sh`. **In-game assertion that would prove it:** with
armour 30, after `ctl chat "/oab config colorValues=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF"`
(plus the two flags, since the probe writes the whole file), `ctl chat "/oab hud"`
must report `primary=#00FF00` and the screenshot's **green** count must rise from
~0 while the **orange** count falls to 0; `SELFTEST=1` expecting the orange row to
stay must end `EXIT:1`. A second leg can prove `config_reloading` from an external
file edit by writing `$SCRATCH/game/config/overloadedarmorbar-client.toml` and
waiting for the mtime poll — the hook is stamped at this pin
(`hooks/mod_configs.rs:45`) but no leg edits the file behind the port's back.

**Deferred (recorded, not scheduled):** an `/oab config` write that names only
`colorValues` currently has to re-send both flags in the same line if the caller
wants them preserved — the probe does preserve an unnamed key in the file it
rewrites, so this is a harness ergonomics point, not a behaviour gap.

## Slice 3 (top-up) — changed tier colour in the drawn frame (2026-12-17, SDK 7ec3f5b, package 0.1.3)

**Family:** the drawn-frame half of the colour write. **Exact gap line (from the
2026-12-09 slice's own deviation):** `A leg that changes a colour and then reads a
changed pixel set (green instead of orange) was not run`. Same `client-ui`/`client`
tier, same `health_hud` row, same `/oab` probe; the only new surface is a second
pixel classifier and two probe calls in the harness.

**Pin re-cut.** `ports/tools/repin-port.sh overloadedarmorbar --bump patch --print-diff`
then `--apply`: `version` 0.1.2 → **0.1.3**, `[native] horizon`
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` → `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`
(mixins unchanged), `.horizon/sdk/` restaged from `ports/_shared/sdk/7ec3f5b/`
(the api crate set gains `horizon-simd`). `Cargo.toml`'s stale pin comment and its
`version` (0.1.1) were aligned to 0.1.3, and the README's pin line refreshed.

**Pipeline (Tier G primary, no-repo).** `gh-slice.sh route overloadedarmorbar
--kind full --dry-run` printed `ROUTE_BACKEND=github`, `ROUTE_KIND=full`,
`ROUTE_RUNNER_LABEL=ubuntu-24.04`, `ROUTE_RATIONALE=GH queued: active 25 >= limit
20; …`. `gh-slice.sh prepare overloadedarmorbar --dry-run` then exited 1 with
`no author repo resolves for overloadedarmorbar (registry source + AdLf0208
lookup failed); record 'Tier G skipped (no-repo)'`. `AdLf0208/overloadedarmorbar`
is 404 and no normalized repo match exists; repo creation is an owner decision.
So **`Tier G skipped (no-repo)`**: no branch pushed, no run dispatched, no repo
created. The in-game leg is **`blocked(no-author-repo)`**; the local ladder below
is the documented no-repo exception.

**TDD (tools, red first).** The `colour-change` leg was written into `tools/e2e.sh`
before the classifier existed (`bash -n` 0). Red, verbatim on a synthetic HUD frame
(`/tmp/opencode/frame-orange.png`, sky + red hearts + five orange icons + five
empty sprites): the tool printed
`{"width": 320, "height": 240, "region": [0, 144, 160, 232], "orange": 360, "empty_region": [104, 180, 234, 189], "empty": 360}`,
so `jq -r .green` was `null` and the baseline assertion died with
`[: null: integer expected`. Then `tools/png_counts.py` gained `is_orange_tint`/
`is_green_tint` (the old inline rule, unchanged for orange; green requires
`g > 40`, `r < g*0.35`, `b < g*0.35` so foliage and sky are excluded) and a
`--selftest`. **Green:** `--selftest` **10/10** exit 0; the same synthetic frame
with the tint recoloured to the `#00FF00` sprite value reads
`"orange": 0, "green": 360` while the orange frame reads `"orange": 360,
"green": 0` — the classifier is specific to the drawn tier colour, not to "some
bright pixels".

**The e2e leg (written, `bash -n` clean, unrun in game).** Default: baseline
`green < 5` on the default palette, then
`/oab config showEmptyArmorIcons=true alwaysShowArmorBar=true
colorValues=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF` must answer
`colors=#FFFFFF,#00FF00,…`, `/oab hud` must report `primary=#00FF00`, and the
frame must read `green >= 20` with `orange == 0`. `SELFTEST=1` inverts it (the
orange row must remain) and ends `EXIT:1`. It could not be executed: there is no
hosted repo and `launcher-game.sh build/env/run` are exit-77 stubs, so no game
binary carrying the mod can be produced here.

**Ladder at 7ec3f5b (local, no-repo exception; logs in
`ports/_shared/evidence/overloadedarmorbar/repin-7ec3f5b/`).**

| Step | Result |
|---|---|
| `cargo fmt --check` | exit 0 (after one `cargo fmt`: a pre-existing unformatted test assertion) |
| `cargo test --offline` | **21 passed / 0 failed**, 0 doc-tests, exit 0 |
| `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** |
| `cargo horizon-mod check` | exit 0 — `uses 129 items of the API (…) Made for 7ec3f5b.` |
| `cargo horizon-mod fits --build 7ec3f5b` | exit 0 — `7ec3f5b  made for` |
| `cargo horizon-mod build` ×2 | `cmp` byte-identical |
| package | `overloadedarmorbar.hmod` **20,372 B**, SHA-256 `2b7013b084ba3751b24ff9aca42ceb43d77eae09b6eb86ee5d446a5e51031507`, 8 entries, no `Cargo.lock` |
| `verify-sdk-package.py overloadedarmorbar` | **1/1**, all rows ok |

**Gates.** `check-slice.py overloadedarmorbar --strict` exit 0 (`checked=1
problems=0`); `check-e2e-logs.py overloadedarmorbar --strict` exit 0 (`logs=2
ok=2 missing-exit=0 bad-exit=0`, the historical 0a875da legs); `check-skills.py
--notes ports/overloadedarmorbar --strict` PASS; `--vision` and `--ci` on this
section PASS. `verify-sdk-package.py` 1/1.

**Coverage row.** `changed tier colour in the drawn frame` → `blocked(in-game
leg: no author repo for a hosted run and no local game-build path after the
2026-12-15 scripts-ghonly removal)`; the classifier and the leg are ready and
offline-proven.

Visual: headless (no author repo for the hosted workflow and no local game-build path after the 2026-12-15 scripts-ghonly removal, so no offscreen frame can be produced), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full; route probe only - no hosted run was dispatched because no author repo resolves); single backend: no other backend tried

## Next slice

**Family:** the same drawn-frame proof, run for real as soon as an author repo exists:
`gh-slice.sh prepare overloadedarmorbar` → dispatch → `mirror`, then read-open the
`e2e-shots-<runid>` frame of `armor-green.png` against the parsed counts (green ≥ 20, orange 0)
and delete the PNGs. **Exact gap line:** the coverage row above. **Second leg in the same
repo:** `config_reloading` from an external file edit (write
`$SCRATCH/game/config/overloadedarmorbar-client.toml` behind the port's back and wait for the
mtime poll) — the hook is stamped at this pin but no leg edits the file externally yet.

## Slice 4 (top-up re-dispatch) — drawn-frame proof re-check: blocked(no-author-repo) (2026-12-19, SDK 7ec3f5b, package 0.1.3)

**Family:** the drawn-frame proof of the changed tier colour plus the `config_reloading`
external-edit leg. **Exact gap lines:** `changed tier colour in the drawn frame` (the slice-3
coverage row) and `config_reloading from an external file edit … no leg edits the file externally
yet` (the slice-3 `## Next slice`).

**Gate (2026-12-19, evidence `ports/_shared/evidence/overloadedarmorbar/gate-topup-2026-12-19/`).**
`licence-gate.py` → `CC0-1.0 status=pending -> dispatchable`, exit 0; `dispatch-gate.py` →
`licence -> CC0-1.0: ok`, `registry -> not on main: a first publication`, exit 0. Delivered package
`overloadedarmorbar.hmod` **20,372 B**, SHA-256
`2b7013b084ba3751b24ff9aca42ceb43d77eae09b6eb86ee5d446a5e51031507`; manifest version **0.1.3** at
pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`;
`verify-sdk-package.py` **1/1** (package matches the tree; 21 tests, clippy 0 warnings, skills
PASS). The jar census is unchanged (32 entries: Java classes + licence/metadata, no assets or
data), so the `client-ui`/`client` code-only shape still holds.

**Registry/MR state (read at the gate).** `mods/overloadedarmorbar.toml` on the registry's `main`
is **404** (no entry). **One open GitLab MR carries 0.1.1: !1955** (`submit/overloadedarmorbar-0.1.1`,
sha `d51bb9d645f6298bfdab32e02676db7383cfa594`, opened 2026-12-09, not draft, no conflicts).
This corrects the 2026-12-17 record, which said "no open or historical PR" because it queried
GitHub only (`gh`) while publishing is GitLab. 0.1.3 is delivered and carried by no MR; 0.1.1 must
not be reused, and a future version appends to !1955 rather than opening a second MR.

**Pipeline: `Tier G skipped (no-repo)`.** `gh-slice.sh prepare overloadedarmorbar --dry-run` →
`ERROR: no author repo resolves for overloadedarmorbar (registry source + AdLf0208 lookup
failed); record 'Tier G skipped (no-repo)'`. `AdLf0208/overloadedarmorbar` is 404, no normalized
match exists in the owner's repositories, and GitLab has no such project. The route probe still
answers `ROUTE_BACKEND=github kind=full`, but **no hosted run was dispatched** (there is no repo to
dispatch on) and no repo was created. The in-game legs are **`blocked(no-author-repo)`**. No local
ladder was run: the 2026-12-17 local no-repo exception is retired by the hosted-only ruling, so
this dispatch is evidence-only.

**No product change.** Nothing was bumped: 0.1.3 and its package stay delivered. There is no
red/green hosted run id, no new `EXIT:` line, no new test count (the delivered 21 passed / 0 failed
stands), no screenshot and no package rebuild.

**Coverage rows.**

| Family | Status |
|---|---|
| changed tier colour in the drawn frame | blocked(no-author-repo) — the leg is written in `tools/e2e.sh`, it needs a hosted run |
| `config_reloading` from an external file edit | blocked(no-author-repo) — the hook is stamped at the pin, no leg edits the file externally yet |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (no author repo resolves for the hosted pipeline, so no offscreen frame can be produced and no local game leg is licensed), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full; route probe only - no hosted run was dispatched because no author repo resolves); single backend: no other backend tried

## Next slice

**Family:** the same two legs, once an author repo exists (an owner decision, or a licensed
fallback): `gh-slice.sh prepare overloadedarmorbar` → dispatch → `mirror`, then read-open the
`e2e-shots-<runid>` frames. **Exact gap lines:** the two coverage rows above. **In-game
assertions:** (1) after `/oab config … colorValues=#FFFFFF,#00FF00,…`, `ctl chat "/oab hud"`
reports `primary=#00FF00` and the `armor-green.png` frame reads `green >= 20` with `orange == 0`;
`SELFTEST=1` expecting the orange row to remain must end `EXIT:1`. (2) write
`$SCRATCH/game/config/overloadedarmorbar-client.toml` behind the port's back (no `/oab` call
afterwards), wait past the mtime poll, and assert the next `ctl screenshot`'s `armor_empty` pixel
count rises (e.g. 9 → 999) while a control edit with the same mtime but default text does not.

## Slice 5 (top-up re-dispatch) — blocked(no-author-repo) (2026-12-23, campaign pin c666da0)

**Family:** the drawn-frame proof of the changed tier colour plus the `config_reloading` external-edit
leg. **Exact gap lines:** the slice-4 coverage rows `changed tier colour in the drawn frame` and
`config_reloading from an external file edit`.

**Gate (2026-12-23, read-only; output in
`ports/_shared/evidence/overloadedarmorbar/gate-topup-2026-12-23/gate.txt`).**
`licence-gate.py` → `CC0-1.0 status=pending -> dispatchable`, exit 0. `dispatch-gate.py` →
`licence -> CC0-1.0: ok`, `registry -> not on main: a first publication`, exit 0. Registry (GitLab API,
read-only): `mods/overloadedarmorbar.toml` on `main` is **404**; the one open MR is **!1955** "Add
overloadedarmorbar 0.1.1" (`submit/overloadedarmorbar-0.1.1`, sha `d51bb9d645f6…`). The next unused
version is **0.1.4** (0.1.1 is carried by !1955; 0.1.2/0.1.3 were never published).

**Pipeline: `Tier G skipped (no-repo)`.** `AdLf0208/overloadedarmorbar` answers GitHub REST **404** and
no normalized match exists in the owner's repository list; `gh-slice.sh prepare overloadedarmorbar
--dry-run` → `ERROR: no author repo resolves for overloadedarmorbar (registry source + AdLf0208 lookup
failed); record 'Tier G skipped (no-repo)'`. `gh-slice.sh route … --kind full --dry-run` prints
`ROUTE_BACKEND=github` / `ROUTE_KIND=full` (probe only). No branch was pushed, no run was dispatched and
no repo was created. The in-game legs stay **`blocked(no-author-repo)`**.

**Pin re-cut, reverted.** `repin-port.sh overloadedarmorbar --bump patch --apply` moved the manifest to
0.1.4 / `c666da0` / `4b21053b` and staged `.horizon/sdk` from `ports/_shared/sdk/c666da0/`. With no author
repo there is no hosted run to rebuild the delivered package, and `verify-sdk-package.py` then fails
`package matches the tree  differs: horizon-mod.toml`; the manifest was restored to the delivered 0.1.3 /
`7ec3f5b` state. `.horizon/sdk` keeps the `c666da0` bytes (the shared `7ec3f5b` store is retired); the
hosted workflow regenerates it from the manifest and the next real slice re-cuts anyway.

**No product change.** The delivered package is unchanged: `overloadedarmorbar.hmod`, **20,372 B**,
SHA-256 `2b7013b084ba3751b24ff9aca42ceb43d77eae09b6eb86ee5d446a5e51031507`, 21 tests. The jar census is
unchanged (22,307 B, 32 entries: Java classes plus licence/metadata, no assets or data), so the
`client-ui`/`client` code-only shape holds.

**Coverage rows.**

| Family | Status |
|---|---|
| changed tier colour in the drawn frame | blocked(no-author-repo) — the leg is written in `tools/e2e.sh`, it needs a hosted run |
| `config_reloading` from an external file edit | blocked(no-author-repo) — the poll is content-based at the pin (`native_configs.rs`: `a_change_reloads_once_and_a_touch_without_one_does_not`), no leg edits the file externally yet |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (no author repo resolves for the hosted pipeline, so no offscreen frame can be produced and no local game leg is licensed), no frames, no visual claim

CI: backend=github (route probe ROUTE_BACKEND=github ROUTE_KIND=full; no hosted run was dispatched because no author repo resolves, so no ROUTE_DECISION exists); single backend: no other backend tried

## Next slice

**Family:** the same two legs, once an author repo exists (an owner decision): `gh-slice.sh prepare
overloadedarmorbar` → dispatch → `mirror`, then read-open the `e2e-shots-<runid>` frames. **Exact gap
lines:** the two coverage rows above. **In-game assertions:** (1) after
`/oab config … colorValues=#FFFFFF,#00FF00,…`, `ctl chat "/oab hud"` reports `primary=#00FF00` and the
`armor-green.png` frame reads `green >= 20` with `orange == 0`; `SELFTEST=1` expecting the orange row to
remain must end `EXIT:1`. (2) write `$SCRATCH/game/config/overloadedarmorbar-client.toml` behind the
port's back (no `/oab` call afterwards), wait past the mtime poll, and assert the next `ctl screenshot`'s
`armor_empty` pixel count rises (e.g. 9 → 999) while a control edit with default text does not.


## Slice 6 (2026-12-24) — config colour readback + external client-toml reload: re-cut to ee172b7, blocked(no-author-repo)

**Family:** the drawn-frame proof of the changed tier colour (`/oab config colorValues=…` →
`/oab hud` `primary=#00FF00`, `armor-green.png` `green >= 20` with `orange == 0`, `SELFTEST=1` inverts)
plus the `config_reloading` external-edit leg (write `$SCRATCH/game/config/overloadedarmorbar-client.toml`
behind the port's back, wait past the 1 s poll, assert the `armor_empty` pixel count rises while a
same-text rewrite does not). **Exact gap lines:** the two Slice-5 coverage rows
(`changed tier colour in the drawn frame`, `config_reloading from an external file edit`).

**Re-cut to the campaign pin.** `ports/tools/repin-port.sh overloadedarmorbar --bump patch --apply`
(exit 0): `version` 0.1.3 → **0.1.4**, `[native] game` 26.3 → **26.4.1**, `horizon`
7ec3f5b… → **ee172b7b26ebc080a62d0914363e5e3c4de68c84**, `mixins` e59da909… → **4b21053b…**, `.horizon/sdk/`
restaged from `ports/_shared/sdk/ee172b7/` (`.horizon/sdk/build = ee172b7b26eb…`). `Cargo.toml` version
0.1.4 and the pin comment aligned; README pin line refreshed. The delivered package stays 0.1.3 at
7ec3f5b (20,372 B, sha256 `2b7013b0…`) because no hosted rebuild is possible (below).

**Gate (read-only; `ports/_shared/evidence/overloadedarmorbar/gate-topup-2026-12-24/gate.txt`).**
`licence-gate.py overloadedarmorbar` → `CC0-1.0 status=pending -> dispatchable`, exit 0;
`dispatch-gate.py overloadedarmorbar` → `licence -> CC0-1.0: ok`, `registry -> not on main: a first
publication`, exit 0. Registry (GitHub `horizon-rust/horizon-mods` main): `mods/overloadedarmorbar.toml`
**404**; no open GitHub PR. GitLab open MR still **!1955** `Add overloadedarmorbar 0.1.1`
(`submit/overloadedarmorbar-0.1.1`). Next unused version **0.1.4**. Jar census unchanged (22,307 B,
32 entries, `license = "CC0-1.0"`).

**ee172b7 SDK gate — PASS.** `ConfigHost::config_files` (`host/config.rs:71`), `register_configs` /
`config_loading` / `config_reloading` (`hooks/mod_configs.rs:19,33,45`), `ConfigFiles::{read,write,list,stat}`
(`content/config_files.rs`), `ConfigKind::Client` (`game.rs:255`) all present at ee172b7. Pin reload
semantics re-derived: `native_configs.rs` polls once a second (`CHECK_EVERY = 1 s`), `changed()` fires
only on a content change (`text != tracked.config.text`; `a_change_reloads_once_and_a_touch_without_one_does_not`),
and the config dir is `<game_dir>/config` (`native_hooks/shared.rs:4738`), i.e.
`$SCRATCH/game/config/overloadedarmorbar-client.toml`. So not pin-blocked.

**Pipeline: `Tier G skipped (no-repo)`.** `gh-slice.sh prepare overloadedarmorbar --dry-run` → exit 1:
`gh-slice: ERROR: no author repo resolves for overloadedarmorbar (registry source + AdLf0208 lookup
failed); record 'Tier G skipped (no-repo)' — this helper creates NO repos`. `AdLf0208/overloadedarmorbar`
is GitHub REST **404**; none of the owner's 171 repos normalizes to `overloadedarmorbar`; no repo was
created; no branch pushed; no run dispatched. The in-game legs stay **`blocked(no-author-repo)`**.
`gh-slice.sh route overloadedarmorbar --kind full --dry-run` → `ROUTE_BACKEND=github` (probe only; no
dispatch, so no `ROUTE_DECISION` line).

**Harness — the external client-toml reload leg is now written (unrun in game; `bash -n` exit 0).**
`tools/e2e.sh` gains, after the colour-change leg: a flags-off default-palette baseline write and
`armor-reload-before.png`; a **same-text rewrite control** (rewrite the file with its own text, wait
30 ticks > the 1 s poll, assert `empty=5 emptydraw=0` and the empty pixels did not rise — a touch
without a content change does not reload); the **external edit** (write the flags-on default-palette
text to the game-written `overloadedarmorbar-client.toml` behind the port's back, no `/oab` call, wait
30 ticks, assert `/oab hud` `empty=5 emptydraw=5` and `armor-reload-after.png` empty pixels rose
`> base + 20`, e.g. 9 → 999); the `SELFTEST=1` branch inverts the reload assertion (the real
`emptydraw=5` / pixel rise fails the inverted "flags-off must remain" expectation → `EXIT:1`). The
screenshot is the decisive proof because `health_hud` draws from `config::snapshot()` (the cache
`config_reloading` fills); `/oab hud` re-reads by mtime and is corroboration only. The colour-change
leg (`armor-green.png`, `green >= 20`, `orange == 0`, `primary=#00FF00`) and its `SELFTEST` were
already written in Slice 3/5 and are unchanged.

**Unit rule added.** `runtime::tests::external_reload_text_parses_to_the_flags_on_default_palette`
pins the exact text the harness writes behind the port's back (flags on, the quoted default palette)
to `show_empty && always_show`, `colors == default_colors()`, `empty_icon_count(30)=5`,
`empty_draw_count(30)=5`, and the flags-off `format_config(Config::default())` to `emptydraw=0`.
Existing rules unchanged (21 → **22** tests; not rerun locally — hosted only).

**No hosted run / no new EXIT lines.** No red run and no green run could be dispatched (no author
repo). Delivered 21 passed / 0 failed and the historical `e2e.log` PASS + EXIT:0 / `e2e-selftest.log`
FAIL + EXIT:1 stand. No new `EXIT:` line, no new screenshot, no visual claim.

**Coverage rows.**

| Family | Status |
|---|---|
| changed tier colour in the drawn frame | blocked(no-author-repo) — leg written in `tools/e2e.sh`, needs a hosted run |
| `config_reloading` from an external file edit | blocked(no-author-repo) — the external-edit leg and same-text control are now written in `tools/e2e.sh`, unit-pinned; needs a hosted run |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (blocked(no-author-repo): no author repo resolves for overloadedarmorbar, so no hosted pipeline could be prepared and no in-game leg ran), no frames, no visual claim

CI: backend=github (ROUTE_BACKEND=github from the availability-aware dry-run route probe; no hosted run dispatched because no author repo resolves); single backend: no other backend tried

## Next slice

**Family:** the two legs above once an author repo exists (an owner decision): `gh-slice.sh prepare
overloadedarmorbar` → dispatch → `mirror`, then read-open the `e2e-shots-<runid>` frames. **Exact gap
lines:** the two coverage rows above. **In-game assertions:** (1) after
`/oab config showEmptyArmorIcons=true alwaysShowArmorBar=true colorValues=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF`,
`ctl chat "/oab hud"` reports `primary=#00FF00` and the `armor-green.png` frame reads `green >= 20`
with `orange == 0`; `SELFTEST=1` expecting the orange row to remain must end `EXIT:1`. (2) write
`$SCRATCH/game/config/overloadedarmorbar-client.toml` behind the port's back (flags on, default
palette; no `/oab` call afterwards), wait 30 ticks past the 1 s poll, and assert `/oab hud` reports
`empty=5 emptydraw=5` and the `armor-reload-after.png` `armor_empty` pixel count rose `> base + 20`
(e.g. 9 → 999) while the same-text rewrite control keeps `emptydraw=0` and does not raise it;
`SELFTEST=1` inverts the reload and must end `EXIT:1`.

## Slice 7 (2026-12-25) — config colour readback + external client-toml reload: hosted green (0.1.4, ee172b7)

**Family:** the two legs from the Slice-6 `## Next slice`: (1) the drawn-frame proof of
the changed tier colour — `/oab config colorValues=#FFFFFF,#00FF00,…` → `/oab hud`
`primary=#00FF00`, `armor-green.png` `green >= 20` with `orange == 0`, and `SELFTEST=1`
expecting the orange row to remain ending `EXIT:1`; (2) the `config_reloading`
external-edit leg — write `$SCRATCH/game/config/overloadedarmorbar-client.toml`
behind the port's back (no `/oab` call), wait past the 1 s poll, assert `empty=5
emptydraw=5` and the `armor_empty` pixel count rises 9 → 999 while a same-text
rewrite control does not. **Exact gap lines:** the Slice-6 coverage rows `changed
tier colour in the drawn frame` and `config_reloading from an external file edit`.

**Gate / repo / version.** `licence-gate.py overloadedarmorbar` → `CC0-1.0 status=pending ->
dispatchable` exit 0; `dispatch-gate.py overloadedarmorbar` → `licence -> CC0-1.0: ok`,
`registry -> not on main: a first publication` exit 0. Registry GitHub `main`
`mods/overloadedarmorbar.toml` is 404; no open GitHub PR. Owner created
`AdLf0208/overloadedarmorbar` (empty on 2026-12-25 00:12Z); it was bootstrapped with a
minimal `README.md` on `main` and the adapted `.github/workflows/test-pipeline.yml`
registered on `main` (push trigger scoped to `test/github-actions-overloadedarmorbar`,
no push run), then `gh-slice.sh prepare overloadedarmorbar` pushed the slice bytes.
Manifest/package version **0.1.4**, pin `ee172b7b26ebc080a62d0914363e5e3c4de68c84` +
mixins `4b21053b491513f3991272cca1898e39889de06c`, game 26.4.1.

**Pipeline (Tier G primary, GitHub).** Red run **51693800811**: `fmt` failed `EXIT:1`
on the new Slice-6 unit rule `external_reload_text_parses_to_the_flags_on_default_palette`
(`cargo fmt` diff in `src/runtime.rs`); e2e skipped by `needs: ladder`. The fmt fix was
applied and a green run **51696045216** passed (ladder + e2e, 22/22 tests, package
17,965 B sha256 `2f1fde5a…`, 9 frames). The README was then refreshed (it still said
"delivered package stays 0.1.3 … blocked(no-author-repo)") because README.md is packed
in the `.hmod`; `gh-slice.sh prepare` + `dispatch` (admission `allowed=yes reason=github-ok`)
ran **51707004191** on the refreshed bytes: ladder `fmt` `EXIT:0`, `cargo test`
**22 passed; 0 failed** (`unit.log`), clippy 0 warnings `EXIT:0`, package build ×2
byte-identical (`BUILD_CMP=identical`), `CHECK_EXIT=0`, `FITS_EXIT=0` (`ee172b7  made for`),
default e2e **`PASS` + `EXIT:0`**, inverted `SELFTEST=1` **`EXIT:1`**,
`SHOT_GATE=PASS run=51707004191 mod=overloadedarmorbar frames=9`.

**Product change.** No Rust logic change was needed — `config_reloading` already calls
`config::loaded` and `health_hud` uses `config::snapshot()`; the slice's product change is
the refreshed README in the 0.1.4 package and the proof of the two previously unrun
in-game legs. The Slice-6 unit rule (`external_reload_text_parses_to_the_flags_on_default_palette`)
pins the exact text written behind the port's back to flags on, default palette,
`empty_icon_count(30)=5`, `empty_draw_count(30)=5`, and flags-off default to `emptydraw=0`.

**In-game evidence (run 51707004191, `e2e-human.log` / `e2e-selftest.log`).**
- `color-write`: `colors=#FFFFFF,#00FF00,#FFC747,#27FFE3,#00FF00,#7F00FF`;
  `hud-green`: `primary=#00FF00`; `armor-green`: `orange=0, green=720` (baseline on the
  default palette `green=0`); the frame shows five bright green icons in the HUD row.
- `selftest` colour inversion: `orange gone, green=720` rejected as inverted, `EXIT:1`.
- `reload-baseline-hud`: `empty=5 emptydraw=0`, `armor-reload-before` `empty=9`;
  `reload-same-text-control`: `empty=5 emptydraw=0`, `armor-reload-control` `empty=9`;
  external edit → `reload-external-edit`: `empty=5 emptydraw=5`, `armor-reload-after`
  `empty=999`; `selftest` reload inversion fails on purpose (`emptydraw=5`), `EXIT:1`.
- `control` (unmodded): no `/oab` readback, `orange=0 green=0 empty=0`.
- Frames (9) read-open with the read tool; verdict recorded in
  `ports/_shared/evidence/overloadedarmorbar/visual-verdict-51707004191.txt`; PNGs deleted
  (manifest `ports/_shared/evidence/overloadedarmorbar/shots-51707004191/shots-manifest.txt`).

**Coverage rows moved.**

| Family | Status |
|---|---|
| changed tier colour in the drawn frame | tested — `/oab hud` `primary=#00FF00`, `armor-green.png` green=720 orange=0, `SELFTEST=1` EXIT:1 |
| `config_reloading` from an external file edit | tested — external toml edit raises empty 9 → 999, same-text control keeps 9, `SELFTEST=1` EXIT:1 |

**Package (run 51707004191, deployed to `ports/overloadedarmorbar/overloadedarmorbar.hmod`):**
**18,011 B**, SHA-256 `eac5577d70d2f797f90d3b0c4f8b3eb19844beda91ee8722218abf5c5512f4f1`,
7 entries, no `Cargo.lock`, CC0 source included; two builds byte-identical.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 9 frame(s), sha256 6695937baae96757d9845eb59127ef9b40c80da13e3cfd8456c6a0d3daf9cbe0 fa2ddd27819ee2ad6885f797405381088dae801a842e4142a56a66d8092a6df9 e021fae2b3f79758adc025d1d75517039b14f2508a136ac6ae9adbcc3b2be31d 60bdfd49e677f086496ef4fab3c28cf98db7228f525a18f4215bd8799cdc5394 dbc3aa8469b7e94f055c0edca99fde62a89171f57921bb516f7e520c533c10a0 1ad99396cb81942db632109b24486d65dcac0d9405f11d99b27931bc7751b7cd af68a67d03d6e29d53deaa0753d6ee6b3769e9138de6f6aed98f49120eec2a9e 43f0aa5722a88bd2bc874c260d4df572c4aed9b16b8403de3b043bc549158433 750483d1c4564ba99986bc151a10ef326b7dae1792ab719f7a49a225fc903067, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; run 51707004191); single backend: no other backend tried

CF: PENDING_CF_EVIDENCE

## Next slice

**Family:** the remaining gap is the `Idle`/`Blink` HUD timing (blink/regeneration jitter and air-pop sound were
recorded as deviations in Slice 1) — there is no jar family left unported beyond that recorded platform
deviation. A follow-up slice can prove the HALF-icon pixel split on the drawn frame at armour 25 (unit-tested
only): `armor_plan_with(25)` gives `scale=1`, `icons=FFHNNNNNNN`, where the half icon is drawn in the current
tier's primary colour and its right four pixels in the previous tier's secondary colour. **Exact in-game
assertion:** at armour 25 with `showEmptyArmorIcons=true` and the default palette, `ctl chat "/oab hud"`
reports `icons=FFHNNNNNNN primary=#FF5500 secondary=#FFFFFF`; `ctl screenshot` frame reads second-tier orange
on the two full slots plus the left half of the third slot (about 2.5 icons, not 3) and white/neutral pixels
on the right of the third slot; `SELFTEST=1` expecting three full orange icons must end `EXIT:1`.
