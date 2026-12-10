# Code tour: the Busch Microtronic 2090 core for MiSTer

*Written by Claude Code (Claude Opus 5.5) at Mike's request. It describes version 1.1, the source
at commit
[`9c75551`](https://github.com/lambdamikel/Microtronic_MiSTer/tree/9c75551427f52a10e19b5e31952c63cf9a47f404)
(December 2026).* The first edition described version 1.0 (commit `08a3881`); the findings it
listed are fixed in 1.1 or are still open in section 11. It is for anyone who wants to understand
or review this core, and in particular for Michael Wessel (lambdamikel). It assumes you know the Microtronic and digital
logic, but not this Verilog or the MiSTer framework.

Every line link below points at that commit. Numbers come from the code or from commands that
were run for this tour; where something could not be checked, the text says so.

---

## 1. Map of the repository

Only about 990 lines of Verilog are specific to this core. Read them in this order:

| # | File | Lines | What it is |
|---|------|------:|------------|
| 1 | [`Microtronic.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv) | 322 | Top level (`module emu`): OSD menu, PC keyboard, speed, wiring options, buzzer. It instantiates everything else. |
| 2 | [`rtl/tms1600.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v) | 164 | The CPU: ROM, RAM, registers, one instruction per `step`. |
| 3 | [`rtl/microtronic.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v) | 160 | The board: 2114 program RAM, keypad matrix, inputs/outputs, 1 Hz clock, LED brightness. |
| 4 | [`rtl/mic_loader.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v) | 109 | Loads a `.MIC` file as the browser emulator does: holds the CPU, clears the program, parses the text byte by byte as it streams in, then types `HALT NEXT 0 0`. |
| 5 | [`rtl/video.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v) | 231 | Draws the 640×480 console picture. |
| 6 | `sim/` | | Lockstep test against the browser emulator, loader checks, frame renderer, collision and keyboard testbenches. |
| 7 | `tools/` | | Python generators for `rtl/font.hex`, `rtl/text.hex`, `rtl/badge.hex` and `dist/`. |

What you can skip, and why:

- **`sys/`** is the MiSTer framework. Its git tree is identical (same tree hash) to `sys/` in
  [Template_MiSTer](https://github.com/MiSTer-devel/Template_MiSTer) commit `d6324f2`
  (2026-11-20). Read only the parts the top level uses; they are listed in the glossary.
- **`Microtronic.qsf`, `.srf`, `.sdc`, `clean.bat`** are byte-identical to the template's
  `Template.qsf`, `.srf`, `.sdc` and `clean.bat`. `Microtronic.qpf` names the project.
  [`files.qip`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/files.qip)
  lists the four `rtl/*.v` files, the `.sdc` and `Microtronic.sv`.
- **`rtl/pll.v`, `rtl/pll.qip`, `rtl/pll/`** are the template's Quartus-generated PLL files,
  changed from 20 to 50 MHz in all three as Quartus 17.0 regenerates them (section 5).
- **`rtl/*.hex`** are data, loaded with `$readmemh`:
  - `microtronic_rom.hex`: the 4096-byte firmware. It is byte-identical to the ROM in the browser
    emulator's `js/rom.js` (checked).
  - `font.hex`, `text.hex`, `badge.hex`: the font, the label layer and the badge picture.
    `tools/mklayout.py` and `tools/mkbadge.py` regenerate all three byte-identically (checked).
- **`dist/games/Microtronic/`** holds 37 `.MIC` programs. `tools/export-programs.py` regenerates
  all of them byte-identically from the emulator's `js/programs.js` (checked).
- **`releases/`** holds the built `.rbf` files: `Microtronic_20261120.rbf` (1.0) and
  `Microtronic_20261210.rbf` (1.1). **`docs/screenshot.png`** is a frame from `sim/tb_video`.

---

## 2. Block diagram

```mermaid
flowchart LR
  subgraph FW["MiSTer framework (sys/, unmodified)"]
    HPS["hps_io<br/>OSD, keyboard, SD card"]
    PLL["pll<br/>CLK_50M to clk_sys = 50 MHz"]
  end
  subgraph TOP["emu (Microtronic.sv)"]
    KBD["keyboard decoder<br/>keys[23:0], redkeys, sw, kbd_reset"]
    SPD["speed accumulator<br/>sacc, step"]
    WIRE["wiring from status bits<br/>din, patch, clock_in"]
    BUZ["buzzer<br/>bdiv, bsq, snd"]
  end
  LDR["mic_loader<br/>clear, parse, type keys"]
  subgraph BRD["microtronic (rtl/microtronic.v)"]
    CPU["tms1600 cpu<br/>ROM 4096x8, RAM 128x4"]
    SRAM["2114: bank0..bank3<br/>4 x 256 x 4 bits"]
    KIN["K inputs<br/>kmux, dpatch, sram_q"]
    CLK1["1 Hz clock<br/>cacc, cbit"]
    LIGHT["light integration<br/>scnt, lcnt"]
  end
  VID["video (rtl/video.v)<br/>640x480, ce_pix = 25 MHz"]

  PLL -.->|"clk_sys"| TOP
  HPS -->|"ps2_key"| KBD
  HPS -->|"status[2:1]"| SPD
  HPS -->|"status[19:3]"| WIRE
  HPS -->|"status[14:12]"| BUZ
  HPS -->|"ioctl_download, ioctl_wr, ioctl_dout"| LDR
  LDR -->|"ld_wait = ioctl_wait"| HPS
  LDR -->|"ld_we, ld_addr, ld_word"| SRAM
  LDR -->|"ld_busy: CPU held, its 2114 writes blocked"| CPU
  LDR -->|"ld_keys: HALT NEXT 0 0"| KIN
  CPU -->|"executed"| LDR
  KBD -->|"redkeys, sw"| WIRE
  KBD -->|"keys"| KIN
  WIRE -->|"din, patch, clock_in"| KIN
  SPD -->|"step"| CPU
  CPU -->|"o[7:0], r[15:0], ostrobe"| SRAM
  CPU -->|"r, o"| KIN
  SRAM -->|"sram_q"| KIN
  CLK1 -->|"cbit"| KIN
  KIN -->|"k[3:0]"| CPU
  CPU -->|"r, o, executed"| LIGHT
  LIGHT -->|"seg_level[383:0], led_level[55:0]"| VID
  KBD -->|"keys, redkeys"| VID
  LDR -->|"ld_keys"| VID
  KIN -->|"inputs"| VID
  CPU -->|"dout = ~r[10:7]"| BUZ
  VID -->|"VGA_R/G/B, VGA_HS/VS, VGA_DE, CE_PIXEL"| VOUT["HDMI / analog video"]
  BUZ -->|"AUDIO_L, AUDIO_R"| AOUT["audio"]
  CLK1 -->|"clk1hz"| LED["LED_USER"]
```

Everything runs on one clock, `clk_sys` (50 MHz). Slower rates (instruction cycles, pixels,
the buzzer) are clock enables or counters, not separate clocks.

---

## 3. Walkthrough in reading order

### 3.1 `Microtronic.sv`: the `emu` module

Every MiSTer core provides a module named `emu`. Its ports come from
[`sys/emu_ports.vh`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/emu_ports.vh),
included at
[L17-L20](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L17-L20).
`sys_top.v` in the framework instantiates it.

- **Tie-offs**
  ([L22-L39](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L22-L39)),
  as in the template. SDRAM, DDR3, SD-SPI, UART and ADC are unused. `LED_DISK`/`LED_POWER` =
  `2'b00` leaves those LEDs to the system.
- **Aspect ratio** (L44-L46) and **`CONF_STR`** (L59-L81): section 9.
- **`hps_io`**
  ([L94-L115](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L94-L115)).
  This is the framework's link to the ARM side. The core uses `status` (menu options),
  `buttons`, `ps2_key` (keyboard) and the `ioctl_*` download signals. `ioctl_wait` comes from
  the loader, which holds the transfer off for the 256 clocks it takes to clear the program
  memory (section 8).
- **`pll`**
  ([L119-L124](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L119-L124)):
  50 MHz in, `clk_sys` = 50 MHz out.

**Keyboard**
([L128-L204](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L128-L204)).
`hps_io` delivers each key event as `ps2_key[10:0]`: bits [7:0] are the PS/2 set-2 scan code,
[8] means extended (E0 prefix), [9] means pressed, and [10] toggles on every event.

- An `always @*` block
  ([L145-L180](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L145-L180))
  maps scan codes to a keypad index `kidx` = column×4 + row, where 24 means none.
  - The digits 0-9 accept both the main row and the numeric keypad; A-F are letter keys only.
  - Extended codes are excluded from the digit table, so the arrow keys (E0 75 and so on) are not
    taken as keypad digits.
- The clocked block
  ([L182-L204](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L182-L204))
  detects a new event when `ps2_key[10]` differs from `old_stb`.
  - **Press:** sets the bit in `keys` and clears `held`.
  - **Release:** if `held` (the number of instruction cycles since the last press, counted on
    `executed`) is at least 5000, the bit is cleared. Otherwise the release waits in `pend`.
    Pending releases are applied once `held` reaches 5000 (L186). This is the "minimum hold of
    60 ms" from the README; the browser UI does the same (`js/ui.js`, `downAt[k] + 5000`).
  - **Comma and period** set `redkeys[0]` (G) and `redkeys[1]` (H) while held.
  - **F1 to F4** toggle the four input switches `sw[3:0]`.
  - **Esc** pulses `kbd_reset` for one clock.

**Reset**
([L208](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L208)):
`RESET | status[0] | buttons[1] | kbd_reset`. These are the framework reset, the OSD "Reset"
entry, the I/O board's user button and Esc.

**Speed**
([L210-L219](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L210-L219)):
a fractional accumulator that produces the one-clock `step` pulse (section 4).

**Wiring**
([L221-L231](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L221-L231)).

- `din` is the switches ORed with the red keys, each on the input chosen in the menu.
- `patch` is a 16-bit one-hot vector: bit `o*4+i` means "output o drives input i". The menu
  allows one cable, so at most one bit is set.

**Instances.** `mic_loader`
([L233-L249](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L233-L249))
is enabled only when `ioctl_index[5:0] == 1`, the `F1` menu entry. Besides the words for the
2114 it returns `ld_busy`, `ld_wait` and `ld_keys`; `allkeys = keys | ld_keys` goes to the
board and to the picture, so the keys the loader types light up like typed ones. The board
`microtronic` follows (L256-L273), then `video` (L280-L291). `CLK_VIDEO` is `clk_sys` and
`CE_PIXEL` is the video module's `ce_pix` (L293-L300).

**Sound and LED**
([L304-L320](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L304-L320)):
the buzzer (section 7). `LED_USER` follows the 1 Hz clock, so the MiSTer's user LED blinks
with it.

### 3.2 `rtl/tms1600.v`: the CPU

The ports
([L13-L23](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L13-L23))
are:

| Port | Direction | Meaning |
|------|-----------|---------|
| `clk`, `reset` | in | 50 MHz clock; synchronous reset |
| `step` | in | execute one instruction |
| `k[3:0]` | in | K inputs |
| `o[7:0]` | out | O outputs |
| `r[15:0]` | out | R outputs |
| `ostrobe` | out | one-clock pulse after an instruction that changed O or R |
| `fetch` | out | high in the FETCH clock |

Each instruction takes three clocks: IDLE (wait for `step`), FETCH, EXEC. All of the
semantics live in one `always` block
([L76-L162](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L76-L162)).
Section 6 covers it in detail.

### 3.3 `rtl/microtronic.v`: the board

The header comment
([L1-L11](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L1-L11))
is the wiring summary. The R lines do several jobs at once:

| Signal | Use |
|--------|-----|
| R0..R5 | keypad columns; display digit select (R5 = leftmost digit); R0..R3 are also 2114 A4..A7, R4/R5 are A8/A9 |
| R6 | puts inputs 1-4 on K |
| R7..R10 | 2114 write data (inverted); outputs 1-4 (output high while the R line is low) |
| R11 | puts 2114 read data on K, instead of keys and inputs |
| R12 | display enable |
| R13 | 2114 write enable |
| R14, R15 | carry and zero LEDs |
| O0..O3 | 2114 A0..A3 |
| O0..O7 | display segments a..g and dp |

**2114**
([L52-L86](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L52-L86)).

- It is modelled as four banks of 256 nibbles. `sb = {R5, R4}` picks the bank and
  `sa = {R3..R0, O3..O0}` is the address in the bank.
- A Microtronic word is stored as three nibbles at the same `sa`: bank 0 holds the opcode
  nibble, bank 2 the middle nibble and bank 1 the last nibble. Bank 3 is never written by the
  loader (nor by the emulator's `writeWord`).
- Cells hold inverted data, as in the emulator. Initialising every cell to `F`
  ([L56-L58](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L56-L58))
  therefore reads back as `000`.
- **Reads** are registered, one clock after `sa` changes (L64-L68).
- **CPU writes** happen when `ostrobe && r[13]`, that is in the clock after any instruction
  that changed O or R while R13 is high. The data is `~{R10..R7}`. This mirrors the emulator's
  `_pins()`, which runs after every TDO, SETR and RSTR.
- **Loader writes** (`ld_we`) write banks 0, 2 and 1 in one clock (L70-L86). While the loader
  is busy (`ld_busy`), the CPU is held in reset
  ([L48](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L48))
  and its write enable is forced off
  ([L72](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L72)),
  so a CPU write can neither collide with a loaded word nor overwrite one later.

**1 Hz clock and `executed`**
([L88-L102](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L88-L102)).

- `cacc` adds 3 per instruction and wraps at 125,000. `cbit` toggles on each wrap.
- The count is taken on `fetch`, before the instruction executes, to match the emulator, which
  increments `cycles` before it executes.
- A reset does not stop or clear it.
- `executed` is `fetch` delayed by two clocks. It is high in the clock after EXEC, when `o`
  and `r` already hold their new values.

**K inputs**
([L104-L126](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L104-L126)).

- `dout = ~R[10:7]`.
- `dpatch` is `din`, ORed with every output that is patched to an input and high, and with the
  1 Hz clock on its chosen input. It is exported as `inputs`, which the picture uses.
- `kmux` ORs the key rows of every column whose R line is high, plus `dpatch` when R6 is high.
- `k = R11 ? sram_q : kmux`.

**Light integration**
([L128-L158](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L128-L158)).

- On every `executed` pulse, 48 segment counters `scnt` count how often digit *d*, segment *b*
  was lit (R12 and Rd and Ob). Seven LED counters `lcnt` do the same for outputs 1-4, carry,
  zero and the 1 Hz LED.
- Every 2048 instructions, each counter becomes a brightness `level(n) = min(255, n*3/4)` and
  is cleared. A digit that is lit 1/6 of the time reaches 2048/6 × 3/4 ≈ 256, i.e. full
  brightness.
- The browser UI scales by 9 instead of 6 (`js/ui.js`, "lit ~1/7 of the time"). That only
  changes how bright the picture looks.

### 3.4 The rest

`rtl/mic_loader.v` is covered in section 8, `rtl/video.v` in section 7 and `sim/` in section
10. In `tools/`:

- `mklayout.py` builds `font.hex` from the Linux console font `Lat15-Fixed16.psf.gz`
  (misc-fixed 8×16), and `text.hex` from the label positions.
- `mkbadge.py` rasterises the badge SVG in the emulator's `index.html` with 8×8 samples per
  pixel.
- `export-programs.py` writes `dist/` from the emulator's program library. Programs that need
  wiring get a "MiSTer menu:" line that says which; 13 of the 37 files have one.

---

## 4. Clocks and timing

| Quantity | Value | How it is derived |
|----------|-------|-------------------|
| `clk_sys` | 50 MHz | [`rtl/pll/pll_0002.v` L22](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/pll/pll_0002.v#L22): `output_clock_frequency0("50.000000 MHz")` from the 50 MHz `CLK_50M` |
| Original instruction rate | 83,333.3 /s (12 µs each) | Add `sinc` = 4 per clock and emit `step` when the sum reaches 2400: 50 MHz × 4 / 2400 ([L210-L219](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L210-L219)) |
| 4× | 333,333 /s | `sinc` = 16, one step every 150 clocks |
| 16× | 1,333,333 /s | `sinc` = 64, one step every 37.5 clocks (alternately 37 and 38) |
| ¼× | 20,833 /s | `sinc` = 1, one step every 2400 clocks |
| CPU ceiling | 16.7 M/s | 3 clocks per instruction (IDLE, FETCH, EXEC) |
| 1 Hz clock | toggles every 41,666⅔ instructions | `cacc` += 3, wraps at 125,000 ([microtronic.v L96](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L96)). A full period is 83,333⅓ instructions = 1.000 s at Original speed. |
| Minimum key hold | 5000 instructions = 60 ms at Original | [Microtronic.sv L186](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L186) |
| Light window | 2048 instructions = 24.6 ms at Original | [microtronic.v L140](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/microtronic.v#L140) |
| Pixel clock enable | 25 MHz | `ce_pix` toggles every clock ([video.v L23](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L23)) |
| Line / frame rate | 31.25 kHz / 59.52 Hz | 800 pixels × 525 lines per frame |
| Buzzer tone | 2399.9 Hz | `bdiv` counts 0..10416 (10,417 clocks per half period), so the period is 20,834 clocks ([L305-L310](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L305-L310)) |

Notes:

- **Where 83,333 comes from.** The browser emulator sets `cps = 500000 / 6` with the comment
  "500 kHz RC osc", i.e. a 500 kHz oscillator and six oscillator periods per instruction cycle.
  The core takes that rate.
- **Why 4/2400 rather than a divide-by-600 counter.** The accumulator makes all four speeds
  whole-number increments: 1, 4, 16, 64.
- **All machine-time quantities follow the speed setting.** The 1 Hz clock, the key hold time,
  the light window and the loader's `HALT NEXT 0 0` timing are counted in instructions, not in
  real time. At 4× the "1 Hz" clock runs at 4 Hz real time, so the clock program also runs four
  times as fast. This matches the emulator, whose clock is derived from `cycles`, and it is a
  deliberate choice: a program sees the same machine at every speed.
- **Measured in simulation (exercise C).** In 24,000 clocks the core executes 39, 160, 640 and
  10 instructions at Original, 4×, 16× and ¼×. Expected is 40, 160, 640 and 10; the 40th
  instruction's `executed` pulse falls 3 clocks past the end of the window.

---

## 5. The PLL

The template's Readme says the framework requires a `pll` in `rtl/`. This core uses the
template's PLL files, changed from the template's 20 MHz to 50 MHz:
[`rtl/pll/pll_0002.v` L22](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/pll/pll_0002.v#L22),
the wizard's retrieval information in
[`rtl/pll.v` L69](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/pll.v#L69),
and four base64 parameters in `rtl/pll.qip`.

These lines are what Quartus 17.0 itself writes. The template's `pll.v` was regenerated twice
with `qmegawiz -silent pll.v`, once as it is (20 MHz) and once with the desired frequency set to
50.0, and the two outputs were compared. They differ in exactly these lines:

| File | Parameter | 20 MHz | 50 MHz |
|------|-----------|--------|--------|
| `pll.v` | `gui_output_clock_frequency0` | 20.0 | 50.0 |
| `pll.qip` | `gui_output_clock_frequency0` (desired) | 20.0 | 50.0 |
| `pll.qip` | `gui_actual_divide_factor0` | 15 | 6 |
| `pll.qip` | `output_clock_frequency0` | 20.000000 MHz | 50.000000 MHz |
| `pll.qip` | `gui_parameter_values` (counter settings) | C0 high/low 8/7, odd division on | C0 high/low 3/3, odd division off |
| `pll/pll_0002.v` | `output_clock_frequency0` | 20.000000 MHz | 50.000000 MHz |

So the only functional difference is the output divider: the VCO stays at 300 MHz (50 MHz × 6)
and C0 divides by 6 instead of 15. Quartus' timing analysis confirms it
(`create_generated_clock ... -divide_by 6` on the PLL output). The committed files are the
template's with just those lines replaced, so they keep the template's line ends, device
name and tool build number, which a regeneration outside the template project would change
(LF instead of CRLF, device "Unknown", build 595 instead of 602). The `pll_0002.v` that was
edited by hand in 1.0 was already identical to the regenerated one, apart from line ends.

---

## 6. The CPU (`rtl/tms1600.v`)

### Organisation

- **ROM**
  ([L25-L27](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L25-L27),
  [L50](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L50)).
  4096 × 8 bits, addressed `{ca[1:0], pa[3:0], pc[5:0]}`: 4 chapters × 16 pages × 64 bytes.
  It is read synchronously into `inst` on every clock, which lets synthesis use block RAM. The
  address only changes in EXEC, so `inst` is valid by the next FETCH.
- **Program counter**
  ([L52-L54](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L52-L54)).
  A 6-bit LFSR: `pcn = {pc[4:0], fb}`, where `fb` is 1 at 0x1F, 0 at 0x3F, and otherwise
  `pc[5] XNOR pc[4]`. From 00 the sequence runs 00 01 03 07 0F 1F 3F 3E …. PC values in a trace
  are LFSR states, not logical addresses; the emulator has a `LOGICAL[]` table for converting.
- **RAM**
  ([L29-L32](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L29-L32),
  [L71-L72](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L71-L72)).
  128 × 4 bits: 8 files (X = 0..7) × 16 nibbles (Y). The address is `{x, y}`. It is read
  combinationally as `m`. It is set to zero only at FPGA configuration, by the `initial` loop.
- **Registers**
  ([L34-L44](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L34-L44)):
  - A and Y: 4 bits each; X: 3 bits.
  - S (status) and SL (status latch).
  - PA/PB: page address and page buffer, 4 bits each. CA/CB: chapter address and chapter
    buffer, 2 bits each.
  - A 3-level subroutine stack: `sr*` (PC), `psr*` (page), `csr*` (chapter), `cl*` (call
    latches).
- **Output PLA**
  ([L60-L69](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L60-L69)).
  `opla(SL, A)`: with SL=0, O gets the raw nibble (it serves as a 2114 address); with SL=1, a
  seven-segment glyph (O0=a … O6=g, O7=dp). Same table as the emulator's `OPLA`.

### Execution

- **Reset** ([L79-L84](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L79-L84))
  sets PC = 0, PA = PB = F and CA = CB = 0, and clears A, X, Y, S, SL, the stack, O and R.
  RAM is kept. Execution therefore starts at chapter 0, page F, PC 00. There the ROM holds
  `10` (LDP 0) and `80` (BR 00), which jump to page 0 (exercise A shows this).
- **Default next PC.** EXEC first sets `pc <= pcn`; branches and calls override it.
- **Non-blocking assignments.** All assignments in the block use `<=`, so every right-hand side
  sees the values from before the clock edge. That is why XMA can swap A and M with two plain
  assignments and no temporary (L107).
- **Decoding.** EXEC first tests the top two bits: `11` is CALL, `10` is BR. Otherwise it
  switches on the high nibble, and within that on the low nibble.
- **Bit-reversed operands.** The 4-, 3- and 2-bit operands are bit-reversed (`rev4`, `rev3`,
  `rev2`), as TMS1000 opcodes store them.

The instruction set as implemented (M = RAM[X,Y]; "S=1" means the instruction leaves S set):

| Opcode | Name in code | Effect in this code |
|--------|-------------|---------------------|
| 00 | MNEA | S = (M ≠ A) |
| 01 | ALEM | S = (A ≤ M) |
| 02 | YNEA | S = SL = (Y ≠ A) |
| 03 | XMA | swap M and A; S=1 |
| 04 | DYN | S = (Y ≥ 1); Y = Y−1 |
| 05 | IYC | S = (Y = 15); Y = Y+1 |
| 06 | AMAAC | A = A+M; S = carry |
| 07 | DMAN | A = M−1; S = (M ≥ 1) |
| 08 | TKA | A = K; S=1 |
| 09 | COMX | X = X xor 4 (flip the MSB of X); S=1 |
| 0A | TDO | O = PLA(SL, A); `ostrobe`; S=1 |
| 0B | TPC | CB = PB[1:0]; S=1 |
| 0C / 0D | RSTR / SETR | R[Y] = 0 / 1; `ostrobe`; S=1 |
| 0E | KNEZ | S = (K ≠ 0) |
| 0F | RETN | if CL0: PC, PA and PB, CA and CB come from the top of the stack, which shifts up; S=1 |
| 1x | LDP | PB = rev4(x); S=1 |
| 20 / 21 / 22 / 23 | TAY / TMA / TMY / TYA | Y=A / A=M / Y=M / A=Y; S=1 |
| 24 | (none) | not decoded: only S=1. The opcode does not occur in the ROM (checked). |
| 25 | TAMIYC | M = A; S = (Y = 15); Y = Y+1 |
| 26 / 27 | TAMZA / TAM | M = A, then A = 0 / M = A; S=1 |
| 28-2F | LDX | X = rev3(x); S=1 |
| 30-33 / 34-37 / 38-3B | SBIT / RBIT / TBIT | set bit rev2(n) of M, S=1 / clear it, S=1 / S = that bit |
| 3C | SAMAN | A = M−A; S = (A ≤ M) |
| 3D | CPAIZ | A = −A; S = (A = 0) |
| 3E | IMAC | A = M+1; S = (M = 15) |
| 3F | MNEZ | S = (M ≠ 0) |
| 4x | TCY | Y = rev4(x); S=1 |
| 5x | YNEC | S = (Y ≠ rev4(x)) |
| 6x | TCMIY | M = rev4(x); Y = Y+1; S=1 |
| 70-7E | ACxAC | A = A + rev4(x) + 1; S = carry |
| 7F | CLA | A = 0; S=1 |
| 80-BF | BR | if S: PA=PB, CA=CB, PC=low 6 bits; else S=1 |
| C0-FF | CALL | if S: push (next LFSR PC, PA, CA, CL=1), PC=low 6 bits, PA=PB, CA=CB; else PB=PA, CB=CA, S=1 |

**What goes beyond the plain TMS1000.** The emulator calls its target "TMS1600". The baseline
here (1 KB ROM, 64 nibbles of RAM, one subroutine level, 11 R lines) is from general knowledge,
not checked against a data sheet for this tour. Compared with it, the code has:

- 2-bit chapter registers and TPC, giving a 4 KB ROM.
- A 3-level stack with a call latch per level. A fourth nested CALL drops the oldest entry.
- 128 nibbles of RAM with a 3-bit X; COMX flips X's top bit.
- 16 R lines.

**Deliberately simplified or left out:**

- **Instruction-level timing.** Each instruction is atomic. K is sampled in the EXEC clock; O/R
  change at the end of EXEC. There are no sub-cycle phases and no oscillator.
- **Fixed decode.** The instruction decode and the O PLA are hard-wired; there are no mask
  options.
- **Reset.** It is synchronous and keeps RAM (the code's comment compares it to INIT). RAM
  power-up contents are always zero.
- **Opcode 0x24** is a no-op that sets S. The emulator throws an error on it instead, but it
  never occurs in the ROM.

**Checked against MAME.** The lockstep test proves that this code equals the JavaScript model;
it cannot catch a mistake that both share. So the two details that looked unusual were checked
against MAME's TMS1000-family core (`src/devices/cpu/tms1000/`, read-only). MAME's TMS1600 is
its TMS1400 with more pins (`tms1400.cpp`): 3 stack levels, so it uses the multi-level
`op_calln`/`op_brn`/`op_retnn` in `tms1k_base.cpp`.

1. **A CALL with S=0 copies PA to PB and CA to CB**
   ([L98](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L98)),
   a BR with S=0 does not. MAME's `op_calln` has the same `else { m_pb = m_pa; m_cb = m_ca; }`,
   and `op_brn` does nothing when S is 0.
2. **RETN with no call latch set changes nothing but S**
   ([L119-L127](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/tms1600.v#L119-L127)).
   MAME's `op_retnn` acts only `if (m_clatch & 1)`, and then loads PA and PB, CA and CB from
   the stack as here. In MAME, S is set to 1 after every instruction that has no compare or
   carry micro-instruction (`execute_one`, `status = 1`), so RETN and a failed CALL or BR leave
   S = 1, as here.

The reset values (PA = PB = F, PC = CA = 0) and the TMS1400 decode differences (`0x09` COMX
flips only X's top bit, `0x0B` is TPC) also agree. `rtl/microtronic_rom.hex` has the CRC32
(`dcd56aa0`) and SHA-1 that MAME's ROM entry for the Microtronic lists (`hh_tms1k.cpp`,
`tms1600nll7574`).
The browser emulator's `js/tms1600.js` implements both details the same way (its CALL branch
`else { this.cb = this.ca; this.pb = this.pa; this.s = 1; }`, its RETN `if (this.cl[0])`), so
nothing in the core or the emulator needed changing.

**The output PLA.** MAME's `mt2090_output_pla` is marked "not decapped, this was made by hand".
It agrees with this core and the emulator on B = `0xFC`, the glyph with the decimal point lit
(MAME's comment: "digit b has DP segment"). It differs on 9: MAME has `0x67`, a 9 without the
bottom segment, where the core and the emulator have `0x6F`. Mike checked a real Microtronic: its
9 has the bottom bar, so `0x6F` is right. His open MAME pull request
[#16964](https://github.com/mamedev/mame/pull/16964) changes MAME's table to `0x6F` as well.

---

## 7. Video and audio

### Timing

[`video.v` L21-L29](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L21-L29)
and
[L223-L229](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L223-L229)
generate standard 640×480 VGA timing, but with a 25.000 MHz pixel rate instead of 25.175 MHz:

| | Visible | Front porch | Sync | Back porch | Total |
|-|--------:|------------:|-----:|-----------:|------:|
| Horizontal (pixels) | 640 | 16 | 96 (656-751) | 48 | 800 |
| Vertical (lines) | 480 | 10 | 2 (490-491) | 33 | 525 |

- `h0`/`v0` advance when `ce_pix` is 1.
- Sync is active high. The framework's `sync_fix`
  ([sys_top.v L1897](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/sys_top.v#L1897))
  measures the polarity, so that is fine.
- `VGA_DE` is `~(HBlank | VBlank)`.
- R, G, B, the sync signals and the blanks are all registered on the same `ce_pix` from the
  same delayed coordinates (`h2`, `v2`), so they stay aligned.

### Pipeline

The pipeline
([L47-L67](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L47-L67))
has two stages of memory reads, then one big combinational `always @*` that computes the
pixel colour `px`
([L142-L221](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L142-L221)),
then the output register.

1. **Stage 1**, from `h0`/`v0`, reads two text cells:
   - `text[taddr]`, the cell under the pixel. The address is `row*80 + col`; `row*80` is built
     as `row<<6 + row<<4`.
   - `text[taddrb]`, the cell 4 pixels to the left.
2. **Stage 2**, from `h1`/`v1`, reads the font row for each cell (`font[{char, v[3:0]}]`) and
   the badge pixel.

### What is drawn

The picture is painted in back-to-front order: later `if`s overwrite `px`.

1. **I/O strip** (y 16-111): LEDs for outputs 1-4 and the 1 Hz clock at y = 56, eleven
   sockets at y = 88 (x from text columns, `colx(c) = 8c + 4`), and a yellow plug in each input
   jack whose level is high.
2. The dark console (y 128-463).
3. **Badge**
   ([L163-L168](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L163-L168)):
   120×64 pixels at (120, 136). Each entry of `badge.hex` is a 4-bit ink coverage, stored 128
   per row and addressed `{y[5:0], x[6:0]}`. The plate colour blends from light at the top to
   darker at the bottom; ink is mixed in by coverage.
4. **Carry/zero LEDs** at y = 216.
5. **Display**
   ([L174-L196](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L174-L196)):
   - Six digits, 40 pixels apart, from x = 62, each 56 lines high from y = 242.
   - The slant: `lxs = lx − (55 − ly)/8` shifts the top of each digit up to 6 pixels to the
     right.
   - Segments are rectangles in the slanted coordinates. Brightness is
     `seg_level[{5−d, segment, 000} +: 8]`, because the leftmost digit is on R5. It is mixed
     from dark red `3C0808` towards `FF3A28`.
6. **Red keys** G and H, lighter while held.
7. **Keypad**
   ([L200-L209](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L200-L209)):
   32×32-pixel bevelled keys, 40 pixels apart and rows 80 apart; hex columns from x = 356,
   function columns from x = 532. A held key (`keys[col*4 + 3 − row]`) is drawn dark red.
8. **Text layer on top**
   ([L210-L220](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/video.v#L210-L220)):
   - A cell is `{shift, colour[2:0], char[7:0]}`. A cell with the shift bit is drawn 4 pixels
     to the right, which centres labels with an even number of characters.
   - Five colours are used.

LED colours (`ledrgb`) are computed in a separate clocked block (L125-L127), to keep the
`mix()` multipliers out of the pixel path.

### ROMs

| Memory | Size | Bits | Content |
|--------|------|-----:|---------|
| `text` | 4096 × 12 | 49,152 | 80×30 cells used. The rest is spaces, so the blanking rows read blanks. Two read ports (`taddr`, `taddrb`). |
| `font` | 4096 × 8 | 32,768 | 256 glyphs × 16 rows, misc-fixed 8×16 |
| `badge` | 8192 × 4 | 32,768 | 64 rows × 128 entries, 120 used per row |

### Audio

[`Microtronic.sv` L304-L318](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L304-L318):

- `bsq` is a free-running 2.4 kHz square wave.
- `buzz` is true when the menu puts the buzzer on output *n* and that output is high. The
  index `psel[1:0] − 1` is a 2-bit expression, so `psel` = 4 wraps to index 3 = output 4.
- The sample is ±0x1000 (±4096 of ±32768, signed, `AUDIO_S = 1`), the same on both channels,
  with `AUDIO_MIX = 0`.
- The tone frequency does not depend on what the program does with the output. A program that
  toggles an output quickly gates the fixed 2.4 kHz tone on and off; it does not produce its
  own pitch.
- The framework brings the samples into its audio clock domain through a two-flop
  synchronizer
  ([`sys/audio_out.sv` L169](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/audio_out.sv#L169)).

---

## 8. The loader: from the OSD to the 2114

A load does what the browser emulator's *Open file* does (`js/ui.js`, `loadText` with
`run = false`): `doReset()` (a warm reset of the CPU; the emulator's `reset(false)` keeps the
TMS1600 RAM and the cycle count), `writeWord(a, 0)` for all 256 addresses, `writeWord` for each
word of the file, and `typeKeys(["HALT", "NEXT", "0", "0"], BOOT)`: the first key 30,000
instruction cycles after the reset, each held 8,000 and followed by a gap of 8,000.

1. The OSD entry `F1,MIC,Load program;` lets the user pick a `*.MIC` file. Main_MiSTer (on the
   ARM) streams it through `hps_io`:
   - `ioctl_download` is high for the whole transfer.
   - `ioctl_index` carries the menu index. The core compares only the low six bits with 1,
     the usual MiSTer idiom.
   - Each byte arrives in `ioctl_dout` with a one-clock `ioctl_wr` pulse
     ([`hps_io.sv` L743-L752](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/hps_io.sv#L743-L752)).
   - `ioctl_addr` is not used.
   - `ioctl_wait` (`HPS_BUS[37]`) stalls the transfer: `sys_top.v` holds back the
     acknowledge of the word in flight while it is high
     ([L258-L263](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/sys_top.v#L258-L263)), so the ARM sends nothing more.
2. `mic_loader`
   ([whole file](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v))
   runs three phases:
   - **Clear** (rising edge of `download`, [L59-L64](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v#L59-L64)): the parser state is
     reset, the address goes to 00, and in the next 256 clocks `we` writes `000` to every
     address. `waitreq` = `start || clr` ([L48](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v#L48)) is `ioctl_wait`, high from
     the first clock of the download, so no byte can arrive before the clear is done (5 µs).
   - **Parse**, one byte per `wr` ([L68-L86](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v#L68-L86)):
     - **States** NORMAL, COMMENT, ADDRESS. `acc` is a 12-bit shift register of hex digits.
       `nd` counts the digits (it saturates at 7). `next` is the 8-bit address of the next word.
     - **Hex digits** (L50-L54, L72-L75): `0-9`, `A-F`, `a-f`, plus the OCR fixes `O o Q` → 0
       and `I l` → 1. Each one is shifted into `acc`.
     - **Any other byte** ends a token (L76-L85):
       - In ADDRESS state, a token with digits sets `next = acc[7:0]` (its last two digits).
       - In NORMAL state, a token of exactly 3 digits is emitted as one word: a one-clock `we`
         with `addr = next` and `word = acc`, then `next` increments. Tokens of any other
         length are dropped.
       - Then `#` or `;` switches to COMMENT, which lasts until LF (0x0A), and `@` switches to
         ADDRESS.
     - **End of download** (falling edge of `download`, L65-L67): a last word without a
       trailing newline is still stored.
   - **Type `HALT NEXT 0 0`** ([L89-L107](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v#L89-L107)): when `busy` falls, phase 1
     counts 30,000 `executed` pulses, then the phases 2-9 hold HALT, NEXT, 0 and 0 for 8,000
     instructions each, with 8,000-instruction gaps. `keys` is ORed into the keypad. A reset
     (Esc, the OSD, the user button) cancels the typing, as `doReset()` clears the emulator's
     queue.
3. **`busy`** = `download || dl || clr || we` ([L47](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/rtl/mic_loader.v#L47)) covers the whole
   load, up to and including the last word's write. In `microtronic.v` it holds the CPU in
   reset (`reset || ld_busy`) and gates the CPU's write enable (`cpu_we = ostrobe && r[13] &&
   !ld_busy`). So no CPU write can land while a load is in progress: neither in the same clock
   as a loader write nor between two of them.
4. In `microtronic.v`, `ld_we` writes `~word[11:8]` to bank 0, `~word[7:4]` to bank 2 and
   `~word[3:0]` to bank 1, all at `ld_addr`. This is the same layout as the emulator's
   `writeWord`. Bank 3 is not written, as in the emulator.

**Checked** (section 10):

- The lockstep scenario `load` does the emulator's steps by hand on both the Verilog board and
  the JavaScript core: BLOCKADE loaded and running with key input, then G-FIRST loaded over it.
  `tb_video` runs the same stimulus with the real loader (`scen_vload.txt`, `mic` instead of the
  steps). All four of its checkpoints, at 154,000, 524,000, 618,000 and 742,000 instructions, have
  the same chain, RAM and 2114 hashes as the lockstep run. That covers the reset, the clear and
  the timing of every typed key, instruction for instruction.
- After G-FIRST over BLOCKADE the 2114 hash is `f828ca95`, the same as G-FIRST loaded alone
  (1.0 left BLOCKADE's words in place: `107b6809`).
- For all 37 files in `dist/` and all 27 in the Busch-2090 archive, each loaded on top of
  another program, the 2114 ends up exactly as the emulator's `parseMIC` + `writeWord` leave an
  empty memory.
- `sim/lint/tb_collide.sv` forces the CPU's 2114 write strobe high on every clock of a load,
  aimed at each of the 1,024 cells in turn. It does this twice, once with data 0 and once with
  data F; a cell cannot hold both, so in one of the two runs every cell gets a forced write that
  would change it. Both runs leave the 2114 exactly as the clean load. With the `!ld_busy` gate
  removed from `cpu_we`, both fail (`0b213454` and `57c1965c` instead of `f828ca95`).

**Still different from the browser emulator:**

- The emulator rejects a file with an unreadable token or with more than 256 words, and then
  leaves the machine alone. The hardware cannot know that before the end of the file: it treats
  every non-hex byte as a separator, drops digit groups that are not three long, and wraps the
  address after FF, and it has already reset and cleared the machine.
- The emulator's library also has *Load & run* and wires up the menu settings a program needs;
  the core's `dist/` files say in a comment line which settings to choose.

---

## 9. The OSD menu (`CONF_STR`)

The OSD menu is defined in
[`Microtronic.sv` L59-L81](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L59-L81).
Main_MiSTer reads this string and draws the menu (F12). The chosen options come back in
`status[127:0]`. All status bits start at 0, so the first option of every entry is the default.

| Entry | Status bits | Values (0, 1, …) | Drives |
|-------|-------------|------------------|--------|
| `Microtronic;;` | | | core name, menu title |
| `F1,MIC,Load program;` | | file browser for `*.MIC`, index 1 | `mic_loader` via `ioctl_*` |
| `O[2:1],Speed,…` | 2:1 | Original, 4x, 16x, 1/4x | `sinc` = 4, 16, 64, 1 → `step` |
| `O[5:3],1 Hz clock cable to,…` | 5:3 | Not plugged, Input 1-4 | `clock_in` (values above 4 are forced to 0) |
| `O[8:6],Red key G wired to,…` | 8:6 | Input 1-4, Not wired | `gsel`; 4 = not wired |
| `O[11:9],Red key H wired to,…` | 11:9 | Input 2, 3, 4, Input 1, Not wired | `hsel` (remapped, see below) |
| `O[14:12],Piezo buzzer on,…` | 14:12 | Not wired, Output 1-4 | `psel` → `buzz` |
| `O[17:15],Patch cable from,…` | 17:15 | Not plugged, Output 1-4 | `patch` (with 19:18) |
| `O[19:18],Patch cable to,…` | 19:18 | Input 1-4 | `patch` |
| `O[122:121],Aspect ratio,…` | 122:121 | Original, Full Screen, [ARC1], [ARC2] | `VIDEO_ARX/ARY` |
| `R[0],Reset;` | 0 | pulse | `reset` |
| `-,Version 1.1 - build …;` | | | an information line |
| `v,0;` | | | settings version (see below) |
| `V,v1.1-<date>` | | | the version string |

Notes:

- **`-;` lines** are separators.
- **`BUILD_DATE`** comes from `build_id.v`, which `sys/build_id.tcl` writes at compile time
  (`yymmdd`). It is not in git.
- **Red key H** lists Input 2 first, so that the all-zero default wires H to input 2, as in the
  browser emulator. `hsel` maps menu value 3 back to input 1
  ([L223](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/Microtronic.sv#L223)).
- **Aspect ratio** is the template's code.
  - Value 0 gives 4:3.
  - Value 1 gives ARX = ARY = 0, which the framework treats as full screen.
  - Values 2 and 3 give ARY = 0 with ARX = 1 or 2, which select the user's ARC1/ARC2 settings
    ([sys_top.v L912-L933](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/sys_top.v#L912-L933)).
- **Settings version.** Main_MiSTer saves `status` in a file named after the core. With
  `v,<n>;` and n ≥ 1 it appends `_v<n>` to the name (`user_io.cpp`, `config_ver`), so all
  options fall back to their defaults once, for everybody. `v,0;` adds nothing to the name:
  `Microtronic.CFG` stays, and existing settings are kept. It is there so that a later version
  that changes the status bits incompatibly only has to raise the number.
- **Unused hooks.** `status_menumask` is 0, so no entry is hidden. Bits 20-120 and 123-127 are
  free.

---

## 10. Testing (`sim/`)

### Files

| File | Role |
|------|------|
| [`tb_lockstep.cpp`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/tb_lockstep.cpp) | Verilator driver for `microtronic` (CPU + board). Reads a scenario script and pulses `step` once every 5 clocks. |
| [`lockstep.js`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/lockstep.js) | The same script interpreter and hashes, on the emulator's `Microtronic` class. |
| [`jsref.sh`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/jsref.sh) | Builds a temporary HTML page (`js/rom.js`, `js/tms1600.js`, `lockstep.js`, the scenario) and runs it in headless Chrome. |
| [`mkscen.py`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/mkscen.py) | Writes `scen_*.txt` into the current directory (run it in `sim/`). |
| `scen_*.txt` | Eight lockstep scenarios; `scen_vload.txt`, the `load` scenario for `tb_video`; `scen_v1.txt`, frames for `tb_video` |
| [`sim_top.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/sim_top.v) + [`tb_video.cpp`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/tb_video.cpp) | Loader + board + video, wired as in `Microtronic.sv`, without the framework. Adds the ops `mic` (honouring the loader's wait), `frame`, `red`, `speed`, `sramhash`, `reset`, `check` (the lockstep's checkpoint line) and `keylog`. By default it steps every 6 clocks, 100× the original speed. |
| [`check_loader.py`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/check_loader.py) | A Python port of the emulator's `parseMIC`. Streams every `.MIC` through `tb_video` on top of another program and compares 2114 hashes. |
| [`lint/stubs.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/lint/stubs.sv) | Empty `hps_io` and `pll`, so Verilator can lint the whole `emu` |
| [`lint/tb_collide.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/lint/tb_collide.sv) | Icarus testbench: loads with a CPU write forced on every clock (section 8). |
| [`lint/tb_kbd.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sim/lint/tb_kbd.sv) | Icarus testbench for the keyboard path. It has its own `hps_io`/`pll` stubs, with `status` and `ps2_key` as registers it can drive. |

### What the lockstep test compares

- After every instruction, both sides fold 13 values into a chained 32-bit FNV-1a hash: PC, PA,
  PB, CA, CB, X, Y, A, S, SL, O, R[7:0] and R[15:8].
- At each checkpoint they print the step count, that chain hash, a hash of the 128 RAM nibbles
  and a hash of all 1024 2114 cells.
- Any single difference in those registers changes every later chain value.
- The scenarios cover:
  - `boot`;
  - `keys`: keypad entry, REG, BKP and STEP;
  - `first`: G-FIRST;
  - `inout`: G-INOUT with switches, the clock cable and a patch cable;
  - `pgm`: PGM 7 and PGM 1 with a warm reset;
  - `games`: BLOCKADE and LUNAR-SOUND with key input;
  - `edge`: a straight-line program of edge cases. MULT and DIV with the decimal digits 9, A
    and B in the working and the memory registers, DIV with remainders and by zero; carries at
    F+1 and 8+8, borrows at 0−1, CMP and CMPI equal and one either side, shifts out of both
    ends, ADC and SUBC with carry, AND and OR giving 0 and F, HXDZ at 999 and 1000, DZHX with a
    digit A;
  - `load`: two programs loaded the way the emulator loads (section 8).
- In total: 6,248,000 instructions and 3,286 checkpoints.

**How much the scenarios catch.** Fourteen one-line changes to compares and operand decoding
in `rtl/tms1600.v` were each built and run against all eight scenarios:

| Change | First caught by |
|--------|-----------------|
| ALEM `a <= m` → `a < m` | `edge` only (instruction 186,000: MULT with a working digit A) |
| AMAAC carry `mpa[4]` → `mpa >= 15` | `edge` only |
| SAMAN `a <= m` → `a < m` | `games`, `edge`, `load` |
| IYC `y == 15` → `y >= 14` | `games`, `edge` |
| CPAIZ `a == 0` → `a <= 1` | `games`, `edge`, `load` |
| MNEZ `m != 0` → `m > 1` | `keys`, `first`, `inout`, `games`, `edge`, `load` |
| MNEA `m != a` → `m > a` | `keys` only |
| DYN, DMAN, IMAC, TAMIYC, ACxAC, YNEC (no `rev4`), TBIT (no `rev2`) | every scenario |

The firmware runs ALEM in three places. Two (ROM `0xAFC`, `0xAFE`) check in MULT and DIV
whether a register holds a decimal digit: A = 10 against the digit, so the boundary is a digit
A. The third (`0xBCD`, in DIV) saw only A = 0, M = 1 in every division tried, so its boundary is
not reached.

Not covered by the lockstep test:

- The stack registers are not hashed directly (only through the PCs they produce).
- `step` generation, the keyboard decoder, the light integration and the video. The keyboard
  has its own test; the video is checked by looking at frames. The loader is covered through
  `scen_vload.txt` and its own tests (section 8).

### Commands that were run for this tour

The README's *Verification* section lists every command. They were run from the repository
root, with Verilator 5.055 and Icarus Verilog 14.0 (devel) from OSS CAD Suite on the `PATH`,
Python 3, and Google Chrome, with sibling clones `../microtronic-emulator` and `../Busch-2090`
(only `Busch-2090/software/` is used, so a sparse clone of that folder is enough). Results:

- **Scenarios.** `(cd sim && python3 mkscen.py)` reproduces the committed `scen_*.txt` exactly.
- **Lockstep.** All eight match. Checkpoint counts: boot 301, keys 465, first 191, inout 356,
  pgm 501, games 845, edge 251, load 376. The final line of `keys` is
  `chk 928000 616e6d50 e0fb7d49 aef422a3` on both sides, as in version 1.0: the six old
  scenarios give the same results as before. All eight take about 7 s.
- **Loader.** `tb_video` on `scen_vload.txt` prints `ldkeys` and `chk` lines with `keylog`;
  HALT goes down 30,000 instructions after the load and the last 0 is released 56,000 later,
  and the four `chk` lines occur in `v_load.txt`. `check_loader.py` reports "37 of 37" and
  "27 of 27 files load identically". `tb_collide` prints `PASS`.
- **Frames.** `scen_v1.txt` prints the 2114 hashes `878e51c5` (empty, as in every 2114 hash of
  the boot scenario) and `f828ca95` (after G-FIRST), and writes `f1.ppm` (G-FIRST's "5",
  inputs 1, 3 and 4 high, red key G and key 7 held) and `f2.ppm`. Open PPM files with any image
  viewer, or convert them with Pillow.
- **Keyboard.** `tb_kbd` (about 62 s) prints the expected value on every line, ending with
  "Esc: kbd_reset pulse seen=1 (1)". (In 1.0 it sampled `dut.reset` after the one-clock pulse
  had ended and printed 0; it now latches the pulse.)
- **Lint.** Verilator reports only the template's own aspect-ratio lines (`Microtronic.sv`
  L45-L46, kept identical to Template_MiSTer). The width and latch warnings of 1.0 in
  `video.v`, `microtronic.v` and the speed accumulator are gone, and Quartus too reports no
  width or latch warning in the core's files (only "no driver" notes for the ROMs that
  `$readmemh` fills, which are normal for inferred ROMs). For `video.v` the change was
  checked by rendering eight frames (boot, G-FIRST with keys, red keys, inputs and the clock,
  BLOCKADE running) before and after: all eight are byte-identical.

---

## 11. Questions a reviewer might ask

**Is `sys/` modified?** No. Its git tree hash equals that of `sys/` in Template_MiSTer
`d6324f2` (2026-11-20). The `.qsf`, `.srf`, `.sdc` and `clean.bat` are also the template's.
The only framework-adjacent change is the PLL frequency, now consistent in all three PLL files
(section 5).

**What clock domains are there, and does it meet timing?**

- There is one domain, `clk_sys` at 50 MHz. The CPU step, the pixel enable and the buzzer are
  clock enables or counters.
- `CLK_VIDEO = clk_sys` with `CE_PIXEL`. `hps_io` runs on `clk_sys`, as it must.
- Audio crosses into the framework's audio clock through `audio_out.sv`'s synchronizer.
- `RESET` from the framework is ORed in directly, as in the template.
- Timing is met. The 1.1 core (`releases/Microtronic_20261210.rbf`) was built with Quartus
  Prime Lite 17.0 (`quartus_sh --flow compile Microtronic`). Every clock meets setup, hold,
  recovery and removal, and the total negative slack is 0. The core's clock (`clk_sys`, the PLL
  output) has 3.363 ns of setup slack at 50 MHz (Fmax 60.1 MHz) and 0.254 ns of hold slack. The
  worst setup slack in the design, 0.165 ns, is on the framework's HDMI clock. As in the
  template, `Microtronic.qsf` turns multicorner analysis off, so these are the numbers for the
  slow model (1100 mV, 100 °C). The reports are not in git (`*.rpt` is ignored).
- `Microtronic.sdc` has only `derive_pll_clocks` and `derive_clock_uncertainty`, with no
  multicycle constraints. The video's output register updates every other clock, but it is
  constrained, conservatively, as a full-speed 50 MHz path.

**Why a 50 MHz → 50 MHz PLL?** The framework expects a `pll` module, and `clk_sys` should come
from a PLL output. All three PLL files say 50 MHz (section 5), so regenerating the PLL in the IP
editor gives the same core.

**Why this CPU implementation?**

- It is a line-by-line port of the browser emulator's `step()`. Compare `rtl/tms1600.v` with
  `js/tms1600.js` side by side: the case labels match one to one.
- That makes a lockstep comparison possible against a model that already runs the original
  firmware and the Busch programs.
- It works at instruction level because the board model, here and in the emulator, only looks
  at O, R and K between instructions.

**How was correctness established?**

- Lockstep against the emulator: 8 scenarios, 6,248,000 instructions, every instruction
  hashed, including the edge cases of the arithmetic.
- The hardware loader against the emulator's load: the same hashes as the emulator's steps
  (`scen_vload.txt`), and against its parser: 64 files, each loaded over another program.
- A forced-collision test of the loader, a keyboard testbench.
- Frames rendered from the RTL.
- The core running on a DE10-Nano (the demo video).
- The ROM is byte-identical to the emulator's and has MAME's checksums.
- The two unusual CPU details agree with MAME (section 6).
- Limits: coverage is only what the scenarios execute (one of the 14 changes in section 10 is
  caught by a single scenario; the third ALEM's boundary is never reached), and the emulator
  and MAME could share an error that no Microtronic program exposes.

**What is not emulated, and what is deliberately different?**

- The tone circuit (multivibrator), PicoRAM sound, the 2095 cassette interface, and saving
  programs (README).
- Instruction-level, not cycle-phase, timing.
- RAM always powers up as zero.

These are design choices, kept in 1.1:

- **One patch cable.** The menu offers one output-to-input cable; the emulator allows several.
  No program in `dist/` needs more than one.
- **The 1 Hz clock follows the speed setting**, like everything counted in instructions
  (section 4), as in the emulator.
- **A fixed buzzer tone.** The piezo is a 2.4 kHz tone gated by the output level, not a tone
  made by the program toggling the output.
- **LED brightness.** A segment lit 1/6 of the time is full brightness; the emulator scales by
  1/7 (section 3.3). It only changes how bright the picture looks.

**What happens on reset?** CPU registers, O and R are cleared. CPU RAM, the 2114 (so a typed
or loaded program survives) and the 1 Hz clock are kept. The four reset sources are in 3.1.
Loading a program also resets, and clears the 2114 first (section 8).

**How much of the FPGA does it use?** From the 1.1 build's fitter report: the whole design, most of it the
framework, uses 10,063 of 41,910 ALMs (24%), 13,811 registers, 90 of 553 M10K blocks (16%) and
82 of 112 DSP blocks (73%). The core itself (`emu`) takes 3,305 ALMs, 3,091 registers, 33 M10Ks
and 49 DSP blocks. Of that, the board needs 1,110 ALMs (172 of them the CPU), the video 1,534,
`hps_io` 479 and the loader 59. The 49 DSP blocks are the video's multipliers: the colour
mixing in `mix` and the squares in the circle test.
The core's own memories total 152,064 bits: ROM 32,768, CPU RAM 512, 2114 4,096, text 49,152,
font 32,768, badge 32,768. The video reads the text and font ROMs at two addresses per pixel, so
Quartus keeps two copies of each, and the fitter counts 233,984 bits for the core. No SDRAM or
DDR3 is used.

**What is still open?**

- The loader cannot reject a malformed file the way the emulator does (section 8).
- The third ALEM (DIV, ROM `0xBCD`) is never run at its boundary (section 10).
- MNEA's compare is caught by only one scenario (`keys`, section 10).

**Why does the 1 Hz clock speed up at 4×?** It is counted in instruction cycles, like
everything else in machine time (section 4). This matches the emulator.

---

## 12. Hands-on exercises

Each exercise below was run once for this tour, with the results shown, and then reverted. Do
them on a scratch branch, and run `git checkout -- .` afterwards. All commands run from the
repository root, after writing `build_id.v` and building `tb_lockstep` as in the README's
*Verification* section.

### A. Trace the first instructions after reset (Verilator)

1. In `rtl/tms1600.v`, add these lines right after `EXEC: begin` (line 88):

   ```verilog
   `ifdef TRACE
   		$display("%0d.%h.%02h  %02h  A=%h X=%h Y=%h S=%b", ca, pa, pc, inst, a, x, y, s);
   `endif
   ```

2. Build a separate binary, in a git-ignored folder (about 9 s):

   ```sh
   verilator --cc --exe --build -Wno-fatal +define+TRACE --top-module microtronic \
       -Mdir sim/obj/trace -o tb_trace rtl/microtronic.v rtl/tms1600.v sim/tb_lockstep.cpp
   sim/obj/trace/tb_trace sim/scen_boot.txt | head -12
   ```

3. The output starts:

   ```
   0.f.00  10  A=0 X=0 Y=0 S=0
   0.f.01  80  A=0 X=0 Y=0 S=1
   0.0.00  4f  A=0 X=0 Y=0 S=1
   0.0.01  0c  A=0 X=0 Y=f S=1
   0.0.03  04  A=0 X=0 Y=f S=1
   0.0.07  81  A=0 X=0 Y=e S=1
   0.0.01  0c  A=0 X=0 Y=e S=1
   ```

   - The first two lines are LDP 0 and BR 00, which jump from chapter 0, page F to page 0.
   - Then TCY 15, and a loop of RSTR / DYN / BR 01 that clears R15 down to R0.
   - The PC column steps 00, 01, 03, 07: LFSR order.
   - `$display` shows the values before the instruction executes, because the block uses
     non-blocking assignments.

4. The format is `chapter.page.pc`, so you can `grep` for one page, or compare a stretch with
   your firmware disassembly. Revert with `git checkout rtl/tms1600.v`.

### B. Break an instruction and let the lockstep test find it

1. Run the README's lockstep loop once, so `sim/j_*.txt` hold the emulator's output.
2. In `rtl/tms1600.v` line 108 (DYN), change `s <= (y >= 1)` to `s <= (y > 1)`. Rebuild
   `tb_lockstep` (about 9 s).
3. Run `sim/obj/tb_lockstep sim/scen_boot.txt > sim/v_bug.txt` and
   `diff sim/j_boot.txt sim/v_bug.txt`. All 301 checkpoints differ; for `keys`, all 465 do.
4. Pinpoint the first divergent instruction with a checkpoint after every instruction:

   ```sh
   echo "run 200 1" > sim/scen_fine.txt
   sim/obj/tb_lockstep sim/scen_fine.txt > sim/v_fine.txt
   sim/jsref.sh        sim/scen_fine.txt > sim/j_fine.txt
   diff sim/j_fine.txt sim/v_fine.txt | head -3
   ```

   The first difference is at checkpoint 47. That is the DYN executed with Y = 1: instructions
   1-3 are LDP, BR and TCY, then each pass of the RSTR/DYN/BR loop is 3 instructions.
5. Now revert DYN, and instead change ALEM (line 105) from `a <= m` to `a < m`. Rebuild and run
   all eight scenarios. Only `edge` differs, from checkpoint 186000 on: there MULT checks a
   working register that holds A, which runs ALEM with A = M = 10. In 1.0, with the first six
   scenarios only, nothing caught this change. The lockstep test is only as good as its
   scenarios.
6. Revert (`git checkout rtl/tms1600.v`), rebuild `tb_lockstep`, and delete `sim/scen_fine.txt`.

### C. Change a speed option (Icarus)

1. Save this as `sim/lint/tb_speed.sv`. It reuses the `hps_io`/`pll` stand-ins in `tb_kbd.sv`:

   ```verilog
   module tb_speed;
   	reg clk = 0; always #10 clk = ~clk;              // 50 MHz
   	wire [45:0] hps;
   	emu dut(.CLK_50M(clk), .RESET(1'b0), .HPS_BUS(hps));
   	integer n = 0, sp;
   	always @(posedge clk) if (dut.executed) n = n + 1;
   	initial begin
   		for (sp = 0; sp < 4; sp = sp + 1) begin
   			dut.hps_io.status[2:1] = sp;
   			n = 0;
   			repeat (24000) @(posedge clk);
   			$display("status[2:1] = %0d: %0d instructions in 24000 clocks", sp, n);
   		end
   		$finish;
   	end
   endmodule
   ```

2. Compile and run (about 14 s). `-s tb_speed` selects the top, so `tb_kbd`'s own test does not
   run:

   ```sh
   iverilog -g2012 -s tb_speed -o sim/lint/tb_speed.out sim/lint/tb_speed.sv sim/lint/tb_kbd.sv \
       Microtronic.sv rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v rtl/video.v
   vvp -n sim/lint/tb_speed.out
   ```

   The result is 39, 160, 640 and 10 (see section 4 for why it is 39 and not 40).
3. In `Microtronic.sv`, change `1/4x` to `1/2x` in the `O[2:1]` line, and the last `12'd1` on
   line 214 to `12'd2`. Re-run: the last line becomes `status[2:1] = 3: 20 instructions`.
4. Revert, and delete `tb_speed.sv`.

### D. Add an OSD entry: buzzer pitch (Icarus)

1. Add a line to `CONF_STR` after the piezo entry, using the free status bit 20:
   `"O[20],Buzzer pitch,2.4 kHz,1.2 kHz;",`.
2. In the sound block, change the divider:
   - `reg [14:0] bdiv`: 20,832 does not fit in 14 bits.
   - `if (bdiv >= (status[20] ? 15'd20832 : 15'd10416))`. Use `>=` rather than `==`: if the
     option is switched while `bdiv` is above 10,416, `==` would let it run on to 32,767 and
     wrap.
3. Measure it with this testbench, saved as `sim/lint/tb_buzz.sv`:

   ```verilog
   module tb_buzz;
   	reg clk = 0; always #10 clk = ~clk;              // one clock = 20 time units
   	wire [45:0] hps;
   	emu dut(.CLK_50M(clk), .RESET(1'b0), .HPS_BUS(hps));
   	integer k, t0, clocks;
   	initial begin
   		for (k = 0; k < 2; k = k + 1) begin
   			dut.hps_io.status[20] = k;
   			@(posedge dut.bsq); @(posedge dut.bsq); t0 = $time;
   			@(posedge dut.bsq); clocks = ($time - t0) / 20;
   			$display("status[20] = %0d: period %0d clocks = %0d Hz", k, clocks, 50000000 / clocks);
   		end
   		$finish;
   	end
   endmodule
   ```

   Compile it like `tb_speed`, with `-s tb_buzz`. Before the change, both lines say
   `20834 clocks = 2399 Hz`. After it, the second says `41666 clocks = 1200 Hz`. The run takes
   about 20-26 s.
4. Run the lint command from the README to see that the new code still elaborates.
5. The menu entry itself can only be seen on a MiSTer, after a Quartus build.
6. Revert, and delete `tb_buzz.sv`.

---

## 13. Glossary of MiSTer terms used here

- **`emu`**: the core's top module. The framework's `sys_top.v` instantiates it
  ([L1765](https://github.com/lambdamikel/Microtronic_MiSTer/blob/9c75551427f52a10e19b5e31952c63cf9a47f404/sys/sys_top.v#L1765))
  and connects video, audio, LEDs and `HPS_BUS`.
- **`emu_ports.vh`**: the port list of `emu`, shared by all cores.
- **`HPS_BUS`**: the bundle between `sys_top` and `hps_io`; the core passes it through without
  looking at it.
- **`hps_io`**: the framework module that talks to Main_MiSTer on the ARM (HPS). It delivers the
  OSD status, keyboard events, buttons and file downloads in `clk_sys`'s domain.
- **OSD**: the on-screen menu that Main_MiSTer draws (F12).
- **`CONF_STR`**: the menu description string. Main_MiSTer reads it from the core.
  - `O[a:b]` is an option stored in status bits a..b.
  - `F<n>,EXT,label` is a file loader with index n.
  - `R[n]` pulses bit n and closes the menu.
  - `-` is a separator or a text line.
  - `V,` is the version.
  - `v,` is the settings version (section 9).
- **`status[127:0]`**: the option bits from the OSD. Main_MiSTer normally saves them in the
  core's config file.
- **`status_menumask`**: input to `hps_io` for hiding or disabling menu entries (0 here).
- **`buttons[1:0]`**: the I/O board's buttons as seen by the core: [1] user, [0] OSD.
- **`ps2_key[10:0]`**: one keyboard event: scan code, extended flag, pressed flag, and a toggle
  bit for each new event.
- **`ioctl_download / ioctl_index / ioctl_wr / ioctl_addr / ioctl_dout / ioctl_wait`**: the
  ARM-to-FPGA file transfer. The download flag is high for the whole transfer; there is one
  `wr` pulse per byte. `ioctl_wait` lets the core stall it; the loader does while it clears
  the program memory.
- **`clk_sys`**: by convention, the core's main clock, and the clock given to `hps_io`.
- **Clock enable (CE)**: a one-clock pulse that lets logic advance at a lower rate on the same
  clock (`step`, `ce_pix`). `CE_PIXEL` is the one the framework uses: it takes a pixel on each
  `CLK_VIDEO` clock where it is high.
- **`VGA_DE`, `VGA_HS`, `VGA_VS`**: data enable (not blanking) and syncs from the core. The
  framework fixes the sync polarity.
- **`VIDEO_ARX`/`VIDEO_ARY`**: the display aspect ratio for the scaler. 0/0 means full screen;
  ARY = 0 with ARX = 1 or 2 selects the user's ARC1/ARC2.
- **`forced_scandoubler`**: set when `MiSTer.ini` forces a scandoubler on the analog output.
  15 kHz cores use it to switch on their own scandoubler. Not used here; the core's video is
  already 31 kHz.
- **`AUDIO_L/R`, `AUDIO_S`, `AUDIO_MIX`**: 16-bit samples, the signed flag, and the stereo mix.
- **`LED_USER`**: the user LED on the I/O board. **`RESET`**: the framework's reset into `emu`.
- **`build_id.v`, `` `BUILD_DATE ``**: generated by `sys/build_id.tcl` when Quartus compiles;
  the date as `yymmdd`.
- **`.rbf`**: the FPGA bitstream that MiSTer loads. Cores go to `_Computer/` on the SD card.
- **`files.qip`, `sys/sys.qip`, `sys/sys.tcl`**: the Quartus file and pin lists.
- **Template_MiSTer**: the reference project that cores start from and take `sys/` from.
- **ARC1/ARC2**: custom aspect ratios from `MiSTer.ini`.
