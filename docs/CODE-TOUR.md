# Code tour: the Busch Microtronic 2090 core for MiSTer

*Written by Claude Code (Claude Opus 5.5) at Mike's request. It describes the source at commit
[`08a388148610f3e1087f18e18cbf10820e50574e`](https://github.com/lambdamikel/Microtronic_MiSTer/tree/08a388148610f3e1087f18e18cbf10820e50574e)
(December 2026).* It is for anyone who wants to understand or review this core, and in
particular for Michael Wessel (lambdamikel). It assumes you know the Microtronic and digital
logic, but not this Verilog or the MiSTer framework.

Every line link below points at that commit. Numbers come from the code or from commands that
were run for this tour; where something could not be checked, the text says so.

---

## 1. Map of the repository

Only about 930 lines of Verilog are specific to this core. Read them in this order:

| # | File | Lines | What it is |
|---|------|------:|------------|
| 1 | [`Microtronic.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv) | 314 | Top level (`module emu`): OSD menu, PC keyboard, speed, wiring options, buzzer. It instantiates everything else. |
| 2 | [`rtl/tms1600.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v) | 164 | The CPU: ROM, RAM, registers, one instruction per `step`. |
| 3 | [`rtl/microtronic.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v) | 156 | The board: 2114 program RAM, keypad matrix, inputs/outputs, 1 Hz clock, LED brightness. |
| 4 | [`rtl/mic_loader.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/mic_loader.v) | 62 | Parses a `.MIC` text file byte by byte as it streams in. |
| 5 | [`rtl/video.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v) | 230 | Draws the 640×480 console picture. |
| 6 | `sim/` | | Lockstep test against the browser emulator, loader check, frame renderer, keyboard testbench. |
| 7 | `tools/` | | Python generators for `rtl/font.hex`, `rtl/text.hex`, `rtl/badge.hex` and `dist/`. |

What you can skip, and why:

- **`sys/`** is the MiSTer framework. Its git tree is identical (same tree hash) to `sys/` in
  [Template_MiSTer](https://github.com/MiSTer-devel/Template_MiSTer) commit `d6324f2`
  (2026-11-20). Read only the parts the top level uses; they are listed in the glossary.
- **`Microtronic.qsf`, `.srf`, `.sdc`, `clean.bat`** are byte-identical to the template's
  `Template.qsf`, `.srf`, `.sdc` and `clean.bat`. `Microtronic.qpf` names the project.
  [`files.qip`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/files.qip)
  lists the four `rtl/*.v` files, the `.sdc` and `Microtronic.sv`.
- **`rtl/pll.v`, `rtl/pll.qip`, `rtl/pll/`** are Quartus-generated PLL files taken from the
  template. Only one line was changed (see section 5).
- **`rtl/*.hex`** are data, loaded with `$readmemh`:
  - `microtronic_rom.hex`: the 4096-byte firmware. It is byte-identical to the ROM in the browser
    emulator's `js/rom.js` (checked).
  - `font.hex`, `text.hex`, `badge.hex`: the font, the label layer and the badge picture.
    `tools/mklayout.py` and `tools/mkbadge.py` regenerate all three byte-identically (checked).
- **`dist/games/Microtronic/`** holds 37 `.MIC` programs. `tools/export-programs.py` regenerates
  all of them byte-identically from the emulator's `js/programs.js` (checked).
- **`releases/`** holds the built `.rbf`. **`docs/screenshot.png`** is a frame from `sim/tb_video`.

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
  LDR["mic_loader<br/>NORMAL / COMMENT / ADDRESS"]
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
  LDR -->|"ld_we, ld_addr, ld_word"| SRAM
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
[`sys/emu_ports.vh`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/emu_ports.vh),
included at
[L17-L20](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L17-L20).
`sys_top.v` in the framework instantiates it.

- **Tie-offs**
  ([L22-L39](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L22-L39)),
  as in the template. SDRAM, DDR3, SD-SPI, UART and ADC are unused. `LED_DISK`/`LED_POWER` =
  `2'b00` leaves those LEDs to the system.
- **Aspect ratio** (L44-L46) and **`CONF_STR`** (L58-L79): section 9.
- **`hps_io`**
  ([L91-L112](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L91-L112)).
  This is the framework's link to the ARM side. The core uses `status` (menu options),
  `buttons`, `ps2_key` (keyboard) and the `ioctl_*` download signals. `ioctl_wait` is tied to 0,
  because the loader takes each byte in one clock.
- **`pll`**
  ([L116-L121](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L116-L121)):
  50 MHz in, `clk_sys` = 50 MHz out.

**Keyboard**
([L125-L201](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L125-L201)).
`hps_io` delivers each key event as `ps2_key[10:0]`: bits [7:0] are the PS/2 set-2 scan code,
[8] means extended (E0 prefix), [9] means pressed, and [10] toggles on every event.

- An `always @*` block
  ([L142-L177](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L142-L177))
  maps scan codes to a keypad index `kidx` = column×4 + row, where 24 means none.
  - The digits 0-9 accept both the main row and the numeric keypad; A-F are letter keys only.
  - Extended codes are excluded from the digit table, so the arrow keys (E0 75 and so on) are not
    taken as keypad digits.
- The clocked block
  ([L179-L201](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L179-L201))
  detects a new event when `ps2_key[10]` differs from `old_stb`.
  - **Press:** sets the bit in `keys` and clears `held`.
  - **Release:** if `held` (the number of instruction cycles since the last press, counted on
    `executed`) is at least 5000, the bit is cleared. Otherwise the release waits in `pend`.
    Pending releases are applied once `held` reaches 5000 (L183). This is the "minimum hold of
    60 ms" from the README; the browser UI does the same (`js/ui.js`, `downAt[k] + 5000`).
  - **Comma and period** set `redkeys[0]` (G) and `redkeys[1]` (H) while held.
  - **F1 to F4** toggle the four input switches `sw[3:0]`.
  - **Esc** pulses `kbd_reset` for one clock.

**Reset**
([L205](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L205)):
`RESET | status[0] | buttons[1] | kbd_reset`. These are the framework reset, the OSD "Reset"
entry, the I/O board's user button and Esc.

**Speed**
([L207-L216](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L207-L216)):
a fractional accumulator that produces the one-clock `step` pulse (section 4).

**Wiring**
([L218-L228](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L218-L228)).

- `din` is the switches ORed with the red keys, each on the input chosen in the menu.
- `patch` is a 16-bit one-hot vector: bit `o*4+i` means "output o drives input i". The menu
  allows one cable, so at most one bit is set.

**Instances.** `mic_loader` (L234-L241) is enabled only when `ioctl_index[5:0] == 1`, the
`F1` menu entry. The board `microtronic` follows (L248-L265), then `video` (L272-L283).
`CLK_VIDEO` is `clk_sys` and `CE_PIXEL` is the video module's `ce_pix` (L285-L292).

**Sound and LED**
([L296-L312](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L296-L312)):
the buzzer (section 7). `LED_USER` follows the 1 Hz clock, so the MiSTer's user LED blinks
with it.

### 3.2 `rtl/tms1600.v`: the CPU

The ports
([L13-L23](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L13-L23))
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
([L76-L162](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L76-L162)).
Section 6 covers it in detail.

### 3.3 `rtl/microtronic.v`: the board

The header comment
([L1-L11](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L1-L11))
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
([L50-L83](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L50-L83)).

- It is modelled as four banks of 256 nibbles. `sb = {R5, R4}` picks the bank and
  `sa = {R3..R0, O3..O0}` is the address in the bank.
- A Microtronic word is stored as three nibbles at the same `sa`: bank 0 holds the opcode
  nibble, bank 2 the middle nibble and bank 1 the last nibble. Bank 3 is never written by the
  loader.
- Cells hold inverted data, as in the emulator. Initialising every cell to `F`
  ([L54-L56](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L54-L56))
  therefore reads back as `000`.
- **Reads** are registered, one clock after `sa` changes (L62-L66).
- **CPU writes** happen when `ostrobe && r[13]`, that is in the clock after any instruction
  that changed O or R while R13 is high. The data is `~{R10..R7}`. This mirrors the emulator's
  `_pins()`, which runs after every TDO, SETR and RSTR.
- **Loader writes** (`ld_we`) write banks 0, 2 and 1 in one clock and take priority over the
  CPU (L68-L83).

**1 Hz clock and `executed`**
([L85-L99](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L85-L99)).

- `cacc` adds 3 per instruction and wraps at 125,000. `cbit` toggles on each wrap.
- The count is taken on `fetch`, before the instruction executes, to match the emulator, which
  increments `cycles` before it executes.
- A reset does not stop or clear it.
- `executed` is `fetch` delayed by two clocks. It is high in the clock after EXEC, when `o`
  and `r` already hold their new values.

**K inputs**
([L101-L122](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L101-L122)).

- `dout = ~R[10:7]`.
- `dpatch` is `din`, ORed with every output that is patched to an input and high, and with the
  1 Hz clock on its chosen input. It is exported as `inputs`, which the picture uses.
- `kmux` ORs the key rows of every column whose R line is high, plus `dpatch` when R6 is high.
- `k = R11 ? sram_q : kmux`.

**Light integration**
([L124-L154](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L124-L154)).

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
| `clk_sys` | 50 MHz | [`rtl/pll/pll_0002.v` L22](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/pll/pll_0002.v#L22): `output_clock_frequency0("50.000000 MHz")` from the 50 MHz `CLK_50M` |
| Original instruction rate | 83,333.3 /s (12 µs each) | Add `sinc` = 4 per clock and emit `step` when the sum reaches 2400: 50 MHz × 4 / 2400 ([L207-L216](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L207-L216)) |
| 4× | 333,333 /s | `sinc` = 16, one step every 150 clocks |
| 16× | 1,333,333 /s | `sinc` = 64, one step every 37.5 clocks (alternately 37 and 38) |
| ¼× | 20,833 /s | `sinc` = 1, one step every 2400 clocks |
| CPU ceiling | 16.7 M/s | 3 clocks per instruction (IDLE, FETCH, EXEC) |
| 1 Hz clock | toggles every 41,666⅔ instructions | `cacc` += 3, wraps at 125,000 ([microtronic.v L93](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L93)). A full period is 83,333⅓ instructions = 1.000 s at Original speed. |
| Minimum key hold | 5000 instructions = 60 ms at Original | [Microtronic.sv L183](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L183) |
| Light window | 2048 instructions = 24.6 ms at Original | [microtronic.v L136](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/microtronic.v#L136) |
| Pixel clock enable | 25 MHz | `ce_pix` toggles every clock ([video.v L23](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L23)) |
| Line / frame rate | 31.25 kHz / 59.52 Hz | 800 pixels × 525 lines per frame |
| Buzzer tone | 2399.9 Hz | `bdiv` counts 0..10416 (10,417 clocks per half period), so the period is 20,834 clocks ([L297-L302](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L297-L302)) |

Notes:

- **Where 83,333 comes from.** The browser emulator sets `cps = 500000 / 6` with the comment
  "500 kHz RC osc", i.e. a 500 kHz oscillator and six oscillator periods per instruction cycle.
  The core takes that rate.
- **Why 4/2400 rather than a divide-by-600 counter.** The accumulator makes all four speeds
  whole-number increments: 1, 4, 16, 64.
- **All machine-time quantities follow the speed setting.** The 1 Hz clock, the key hold time
  and the light window are counted in instructions, not in real time. At 4× the "1 Hz" clock
  runs at 4 Hz real time, so the clock program also runs four times as fast. This matches the
  emulator, whose clock is derived from `cycles`.
- **Measured in simulation (exercise C).** In 24,000 clocks the core executes 39, 160, 640 and
  10 instructions at Original, 4×, 16× and ¼×. Expected is 40, 160, 640 and 10; the 40th
  instruction's `executed` pulse falls 3 clocks past the end of the window.

---

## 5. The PLL

The template's Readme says the framework requires a `pll` in `rtl/`. This core uses the
template's PLL files with one change: `rtl/pll/pll_0002.v` line 22 asks for 50 MHz instead of
the template's 20 MHz.

The wizard metadata were not regenerated. `rtl/pll.v`
([L69](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/pll.v#L69))
and the base64 parameters in `rtl/pll.qip` still say 20 MHz. Synthesis compiles
`pll/pll_0002.v` (listed in `rtl/pll.qip` line 332), so the built core gets 50 MHz. But opening
the PLL in Quartus' IP editor and regenerating it would bring back 20 MHz without any warning.
A reviewer may notice this (see section 11).

---

## 6. The CPU (`rtl/tms1600.v`)

### Organisation

- **ROM**
  ([L25-L27](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L25-L27),
  [L50](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L50)).
  4096 × 8 bits, addressed `{ca[1:0], pa[3:0], pc[5:0]}`: 4 chapters × 16 pages × 64 bytes.
  It is read synchronously into `inst` on every clock, which lets synthesis use block RAM. The
  address only changes in EXEC, so `inst` is valid by the next FETCH.
- **Program counter**
  ([L52-L54](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L52-L54)).
  A 6-bit LFSR: `pcn = {pc[4:0], fb}`, where `fb` is 1 at 0x1F, 0 at 0x3F, and otherwise
  `pc[5] XNOR pc[4]`. From 00 the sequence runs 00 01 03 07 0F 1F 3F 3E …. PC values in a trace
  are LFSR states, not logical addresses; the emulator has a `LOGICAL[]` table for converting.
- **RAM**
  ([L29-L32](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L29-L32),
  [L71-L72](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L71-L72)).
  128 × 4 bits: 8 files (X = 0..7) × 16 nibbles (Y). The address is `{x, y}`. It is read
  combinationally as `m`. It is set to zero only at FPGA configuration, by the `initial` loop.
- **Registers**
  ([L34-L44](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L34-L44)):
  - A and Y: 4 bits each; X: 3 bits.
  - S (status) and SL (status latch).
  - PA/PB: page address and page buffer, 4 bits each. CA/CB: chapter address and chapter
    buffer, 2 bits each.
  - A 3-level subroutine stack: `sr*` (PC), `psr*` (page), `csr*` (chapter), `cl*` (call
    latches).
- **Output PLA**
  ([L60-L69](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L60-L69)).
  `opla(SL, A)`: with SL=0, O gets the raw nibble (it serves as a 2114 address); with SL=1, a
  seven-segment glyph (O0=a … O6=g, O7=dp). Same table as the emulator's `OPLA`.

### Execution

- **Reset** ([L79-L84](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L79-L84))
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

**Two details to check against TMS1000-family documentation.** The lockstep test proves that
this code equals the JavaScript model. It cannot catch a mistake that both share. I did not
check the following against a data sheet:

1. A CALL with S=0 copies PA to PB and CA to CB
   ([L98](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L98)).
   A BR with S=0 does not.
2. RETN with no call latch set changes nothing but S
   ([L119-L127](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/tms1600.v#L119-L127)).

Both come from the emulator, which follows Jason T. Jacques' TMS1000-family emulator. The
firmware and all the test programs run correctly with them.

---

## 7. Video and audio

### Timing

[`video.v` L21-L29](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L21-L29)
and
[L222-L228](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L222-L228)
generate standard 640×480 VGA timing, but with a 25.000 MHz pixel rate instead of 25.175 MHz:

| | Visible | Front porch | Sync | Back porch | Total |
|-|--------:|------------:|-----:|-----------:|------:|
| Horizontal (pixels) | 640 | 16 | 96 (656-751) | 48 | 800 |
| Vertical (lines) | 480 | 10 | 2 (490-491) | 33 | 525 |

- `h0`/`v0` advance when `ce_pix` is 1.
- Sync is active high. The framework's `sync_fix`
  ([sys_top.v L1897](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/sys_top.v#L1897))
  measures the polarity, so that is fine.
- `VGA_DE` is `~(HBlank | VBlank)`.
- R, G, B, the sync signals and the blanks are all registered on the same `ce_pix` from the
  same delayed coordinates (`h2`, `v2`), so they stay aligned.

### Pipeline

The pipeline
([L47-L67](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L47-L67))
has two stages of memory reads, then one big combinational `always @*` that computes the
pixel colour `px`
([L141-L220](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L141-L220)),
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
   ([L161-L166](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L161-L166)):
   120×64 pixels at (120, 136). Each entry of `badge.hex` is a 4-bit ink coverage, stored 128
   per row and addressed `{y[5:0], x[6:0]}`. The plate colour blends from light at the top to
   darker at the bottom; ink is mixed in by coverage.
4. **Carry/zero LEDs** at y = 216.
5. **Display**
   ([L172-L195](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L172-L195)):
   - Six digits, 40 pixels apart, from x = 62, each 56 lines high from y = 242.
   - The slant: `lxs = lx − (55 − ly)/8` shifts the top of each digit up to 6 pixels to the
     right.
   - Segments are rectangles in the slanted coordinates. Brightness is
     `seg_level[{5−d, segment, 000} +: 8]`, because the leftmost digit is on R5. It is mixed
     from dark red `3C0808` towards `FF3A28`.
6. **Red keys** G and H, lighter while held.
7. **Keypad**
   ([L199-L208](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L199-L208)):
   32×32-pixel bevelled keys, 40 pixels apart and rows 80 apart; hex columns from x = 356,
   function columns from x = 532. A held key (`keys[col*4 + 3 − row]`) is drawn dark red.
8. **Text layer on top**
   ([L209-L219](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/video.v#L209-L219)):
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

[`Microtronic.sv` L296-L310](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L296-L310):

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
  ([`sys/audio_out.sv` L169](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/audio_out.sv#L169)).

---

## 8. The loader: from the OSD to the 2114

1. The OSD entry `F1,MIC,Load program;` lets the user pick a `*.MIC` file. Main_MiSTer (on the
   ARM) streams it through `hps_io`:
   - `ioctl_download` is high for the whole transfer.
   - `ioctl_index` carries the menu index. The core compares only the low six bits with 1,
     the usual MiSTer idiom.
   - Each byte arrives in `ioctl_dout` with a one-clock `ioctl_wr` pulse
     ([`hps_io.sv` L743-L752](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/hps_io.sv#L743-L752)).
   - `ioctl_addr` is not used, and `ioctl_wait` is 0.
2. `mic_loader`
   ([whole file](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/rtl/mic_loader.v))
   parses the text in hardware, one byte per `wr`:
   - **States** NORMAL, COMMENT, ADDRESS. `acc` is a 12-bit shift register of hex digits. `nd`
     counts the digits (it saturates at 7). `next` is the 8-bit address of the next word.
   - **Start of a download** (rising edge of `download`, L37): everything is cleared, and the
     address goes to 00.
   - **Hex digits** (L28-L32, L45-L48): `0-9`, `A-F`, `a-f`, plus the OCR fixes `O o Q` → 0
     and `I l` → 1. Each one is shifted into `acc`.
   - **Any other byte** ends a token (L49-L58):
     - In ADDRESS state, a token with digits sets `next = acc[7:0]` (its last two digits).
     - In NORMAL state, a token of exactly 3 digits is emitted as one word: a one-clock `we`
       with `addr = next` and `word = acc`, then `next` increments. Tokens of any other length
       are dropped.
     - Then `#` or `;` switches to COMMENT, which lasts until LF (0x0A), and `@` switches to
       ADDRESS.
   - **End of download** (falling edge of `download`, L38-L40): a last word without a trailing
     newline is still stored.
3. In `microtronic.v`, `ld_we` writes `~word[11:8]` to bank 0, `~word[7:4]` to bank 2 and
   `~word[3:0]` to bank 1, all at `ld_addr`. This is the same layout as the emulator's
   `writeWord`. If the CPU writes the 2114 in the same clock, the loader wins and the CPU write
   is lost. Bank 3 is blocked rather than written to the wrong address.

**Checked:** for all 37 files in `dist/` and all 27 in the Busch-2090 archive, the 2114 ends up
exactly as the browser emulator's `parseMIC` + `writeWord` would leave it (section 10).

**Differences from the browser emulator's "Load" button** (`js/ui.js` `loadText`):

- The emulator resets the machine, writes `000` to all 256 words, loads, and types
  `HALT NEXT 0 0`. The core does none of these:
  - It does not reset.
  - It does not clear old words. Loading `G-FIRST.MIC` (3 words) after `BLOCKADE.MIC` leaves
    BLOCKADE's words from address 03 onward in place. The 2114 hash was `107b6809` instead of
    `f828ca95` for G-FIRST alone; checked with `tb_video`.
  - It does not type any keys.
- The emulator rejects a file with an unreadable token, or with more than 256 words. The
  hardware treats every non-hex byte as a separator, drops digit groups that are not three long,
  and wraps the address after FF.

---

## 9. The OSD menu (`CONF_STR`)

The OSD menu is defined in
[`Microtronic.sv` L59-L79](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L59-L79).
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
| `-,Version 1.0 - build …;` | | | an information line |
| `V,v1.0-<date>` | | | the version string |

Notes:

- **`-;` lines** are separators.
- **`BUILD_DATE`** comes from `build_id.v`, which `sys/build_id.tcl` writes at compile time
  (`yymmdd`). It is not in git.
- **Red key H** lists Input 2 first, so that the all-zero default wires H to input 2, as in the
  browser emulator. `hsel` maps menu value 3 back to input 1
  ([L220](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/Microtronic.sv#L220)).
- **Aspect ratio** is the template's code.
  - Value 0 gives 4:3.
  - Value 1 gives ARX = ARY = 0, which the framework treats as full screen.
  - Values 2 and 3 give ARY = 0 with ARX = 1 or 2, which select the user's ARC1/ARC2 settings
    ([sys_top.v L912-L933](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/sys_top.v#L912-L933)).
- **Unused hooks.** `status_menumask` is 0, so no entry is hidden. Bits 20-120 and 123-127 are
  free. There is no `v,<n>;` config-version entry; the template suggests one when options
  change incompatibly.

---

## 10. Testing (`sim/`)

### Files

| File | Role |
|------|------|
| [`tb_lockstep.cpp`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/tb_lockstep.cpp) | Verilator driver for `microtronic` (CPU + board). Reads a scenario script and pulses `step` once every 5 clocks. |
| [`lockstep.js`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/lockstep.js) | The same script interpreter and hashes, on the emulator's `Microtronic` class. |
| [`jsref.sh`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/jsref.sh) | Builds a temporary HTML page (`js/rom.js`, `js/tms1600.js`, `lockstep.js`, the scenario) and runs it in headless Chrome. |
| [`mkscen.py`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/mkscen.py) | Writes `scen_*.txt` into the current directory. |
| `scen_*.txt` | Six lockstep scenarios, plus `scen_v1.txt` for `tb_video` |
| [`sim_top.v`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/sim_top.v) + [`tb_video.cpp`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/tb_video.cpp) | Loader + board + video without the framework. Adds the ops `mic`, `frame`, `red`, `speed` and `sramhash`. By default it steps every 6 clocks, 100× the original speed. |
| [`check_loader.py`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/check_loader.py) | A Python port of the emulator's `parseMIC`. Streams every `.MIC` through `tb_video` and compares 2114 hashes. |
| [`lint/stubs.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/lint/stubs.sv) | Empty `hps_io` and `pll`, so Verilator can lint the whole `emu` |
| [`lint/tb_kbd.sv`](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sim/lint/tb_kbd.sv) | Icarus testbench for the keyboard path. It has its own `hps_io`/`pll` stubs, with `status` and `ps2_key` as registers it can drive. |

### What the lockstep test compares

- After every instruction, both sides fold 13 values into a chained 32-bit FNV-1a hash: PC, PA,
  PB, CA, CB, X, Y, A, S, SL, O, R[7:0] and R[15:8].
- At each checkpoint they print the step count, that chain hash, a hash of the 128 RAM nibbles
  and a hash of all 1024 2114 cells.
- Any single difference in those registers changes every later chain value.
- The scenarios cover:
  - boot;
  - keypad entry, REG, BKP and STEP;
  - G-FIRST;
  - G-INOUT with switches, the clock cable and a patch cable;
  - PGM 7 and PGM 1 with a warm reset;
  - BLOCKADE and LUNAR-SOUND with key input.
- In total: 5,006,000 instructions and 2,659 checkpoints.

Not covered by the lockstep test:

- The stack registers are not hashed directly (only through the PCs they produce).
- `step` generation, the keyboard decoder, the loader, the light integration and the video. The
  loader and keyboard have their own tests; the video is checked by looking at frames.

### Commands that were run for this tour

These were run from the repository root, with Verilator 5.055 and Icarus Verilog 14.0 (devel)
from OSS CAD Suite on the `PATH`, Python 3, and Google Chrome. Sibling clones
`../microtronic-emulator` and `../Busch-2090` are expected; only `Busch-2090/software/` is used,
so a sparse clone of that folder is enough. Set `MICROTRONIC_EMU` / `BUSCH2090` to use other
paths.

```sh
# 0. Microtronic.sv includes build_id.v, which Quartus normally generates (git-ignored)
printf '`define BUILD_DATE "261210"' > build_id.v

# 1. Scenarios: regenerating them reproduces the committed files exactly (0.04 s).
#    Run mkscen.py inside sim/: it writes into the current directory.
(cd sim && python3 mkscen.py)

# 2. Lockstep, Verilog side: build (about 8 s); -Wno-fatal is needed for one width warning
verilator --cc --exe --build -Wno-fatal --top-module microtronic -Mdir sim/obj -o tb_lockstep \
    rtl/microtronic.v rtl/tms1600.v sim/tb_lockstep.cpp

# 3. Both sides for all six scenarios, and compare (about 7 s for all six)
for s in boot keys first inout pgm games; do
  sim/obj/tb_lockstep sim/scen_$s.txt > sim/v_$s.txt
  sim/jsref.sh        sim/scen_$s.txt > sim/j_$s.txt
  diff -q sim/v_$s.txt sim/j_$s.txt > /dev/null && echo "$s: match" || echo "$s: DIFFERENT"
done
```

Result: all six match. Checkpoint counts: boot 301, keys 465, first 191, inout 356, pgm 501,
games 845. The final line of `keys` is `chk 928000 616e6d50 e0fb7d49 aef422a3` on both sides.
The Verilog side alone takes 0.3 to 1.6 s per scenario.

```sh
# 4. Loader and video testbench (build about 16 s)
verilator --cc --exe --build -O3 -Wno-fatal --top-module sim_top -Mdir sim/objv -o tb_video \
    sim/sim_top.v rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v rtl/video.v sim/tb_video.cpp

python3 sim/check_loader.py dist                    # 0.3 s: "37 of 37 files load identically"
python3 sim/check_loader.py ../Busch-2090/software  # 0.2 s: "27 of 27 files load identically"

# 5. Frames: writes sim/f1.ppm and sim/f2.ppm (1.7 s)
sim/objv/tb_video sim/scen_v1.txt
```

`scen_v1.txt` prints two 2114 hashes:

- `878e51c5` for the empty 2114, the same as every 2114 hash in the boot scenario.
- `f828ca95` after streaming `G-FIRST.MIC` through the hardware loader. This equals the final
  2114 hash of the lockstep `first` scenario, which writes the same program directly.

`f1.ppm` shows G-FIRST's "5", inputs 1, 3 and 4 high, red key G and key 7 held. Open PPM files
with any image viewer, or convert them with Pillow.

```sh
# 6. Keyboard path (Icarus): compile 0.15 s, run about 72 s
iverilog -g2012 -o sim/lint/tb_kbd.out sim/lint/tb_kbd.sv Microtronic.sv \
    rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v rtl/video.v
vvp -n sim/lint/tb_kbd.out

# 7. Lint of the whole emu with stubs (0.2 s): width and latch warnings only, no errors
verilator --lint-only -Wno-fatal --top-module emu sim/lint/stubs.sv Microtronic.sv \
    rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v rtl/video.v
```

Every line of `tb_kbd` prints the expected value except the last: "Esc: kbd_reset pulse
seen=0". The pulse does happen. A copy of the testbench that latches `kbd_reset` on every
clock saw it. The test samples `dut.reset` two clocks after the one-clock pulse has already
ended.

The Verilator warnings are of two kinds:

- **WIDTHTRUNC/WIDTHEXPAND** in `Microtronic.sv`, `microtronic.v` and `video.v`.
- **LATCH** on nine temporaries in `video.v`'s `always @*` block. Eight of them are assigned on
  every path before use. The ninth, `plate`, is assigned and read only inside the badge branch.

No Quartus report is in the repository, so I could not see what Quartus itself warns about.

---

## 11. Questions a reviewer might ask

**Is `sys/` modified?** No. Its git tree hash equals that of `sys/` in Template_MiSTer
`d6324f2` (2026-11-20). The `.qsf`, `.srf`, `.sdc` and `clean.bat` are also the template's.
The only framework-adjacent change is the PLL frequency (section 5).

**What clock domains are there, and does it meet timing?**

- There is one domain, `clk_sys` at 50 MHz. The CPU step, the pixel enable and the buzzer are
  clock enables or counters.
- `CLK_VIDEO = clk_sys` with `CE_PIXEL`. `hps_io` runs on `clk_sys`, as it must.
- Audio crosses into the framework's audio clock through `audio_out.sv`'s synchronizer.
- `RESET` from the framework is ORed in directly, as in the template.
- Commit `23ccbbf` ("First Quartus build") says "Timing is met on all clocks". There is no
  timing report in the repository, and Quartus was not available to re-check, so ask Mike for
  the report.
- `Microtronic.sdc` has only `derive_pll_clocks` and `derive_clock_uncertainty`, with no
  multicycle constraints. The video's output register updates every other clock, but it is
  constrained, conservatively, as a full-speed 50 MHz path.

**Why a 50 MHz → 50 MHz PLL, and why do `pll.v`/`pll.qip` say 20 MHz?** See section 5.
Regenerating the PLL in the IP editor at 50 MHz would make the files consistent.

**Why this CPU implementation?**

- It is a line-by-line port of the browser emulator's `step()`. Compare `rtl/tms1600.v` with
  `js/tms1600.js` side by side: the case labels match one to one.
- That makes a lockstep comparison possible against a model that already runs the original
  firmware and the Busch programs.
- It works at instruction level because the board model, here and in the emulator, only looks
  at O, R and K between instructions.

**How was correctness established?**

- Lockstep against the emulator: 6 scenarios, 5,006,000 instructions, every instruction
  hashed.
- The hardware loader against the emulator's parser: 64 files.
- A keyboard testbench.
- Frames rendered from the RTL.
- The core running on a DE10-Nano (the demo video).
- The ROM is byte-identical to the emulator's.
- Limits: coverage is only what the scenarios execute (exercise B shows a change to ALEM that
  no scenario catches), and both sides could share a semantic error (section 6).

**What is not emulated?**

- The tone circuit (multivibrator), PicoRAM sound, the 2095 cassette interface, and saving
  programs (README).
- Only one patch cable at a time; the emulator allows several.
- The buzzer is a fixed 2.4 kHz tone gated by the output level.
- Instruction-level, not cycle-phase, timing.
- RAM always powers up as zero.

**What happens on reset?** CPU registers, O and R are cleared. CPU RAM, the 2114 (so a typed
or loaded program survives) and the 1 Hz clock are kept. The four reset sources are in 3.1.

**How much of the FPGA does it use?**

- No Quartus fitter report is in the repository.
- From the declarations, the memories total 152,064 bits:
  - ROM: 32,768
  - CPU RAM: 512
  - 2114: 4,096
  - text: 49,152
  - font: 32,768
  - badge: 32,768
- No SDRAM or DDR3 is used. An attempt to estimate logic with Yosys failed on a Yosys
  limitation ("Conflicting initialization values for \i", from the shared `integer i` in
  `microtronic.v`), so there is no logic estimate here.

**Why does the 1 Hz clock speed up at 4×?** It is counted in instruction cycles, like
everything else in machine time (section 4). This matches the emulator.

---

## 12. Hands-on exercises

Each exercise below was run once for this tour, with the results shown, and then reverted. Do
them on a scratch branch, and run `git checkout -- .` afterwards. All commands run from the
repository root, after steps 0 and 2 of section 10.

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

1. Run section 10 step 3 once, so `sim/j_*.txt` hold the emulator's output.
2. In `rtl/tms1600.v` line 108 (DYN), change `s <= (y >= 1)` to `s <= (y > 1)`. Rebuild with
   step 2 (about 9 s).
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
   all six scenarios. **None of them differs.** ALEM occurs 3 times in the ROM, but no scenario
   runs it with A = M. The lockstep test is only as good as its scenarios.
6. Revert (`git checkout rtl/tms1600.v`), rebuild with step 2, and delete `sim/scen_fine.txt`.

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
3. In `Microtronic.sv`, change `1/4x` to `1/2x` in the `O[2:1]` line, and the last `7'd1` on
   line 211 to `7'd2`. Re-run: the last line becomes `status[2:1] = 3: 20 instructions`.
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
4. Run the lint command (section 10 step 7) to see that the new code still elaborates.
5. The menu entry itself can only be seen on a MiSTer, after a Quartus build.
6. Revert, and delete `tb_buzz.sv`.

---

## 13. Glossary of MiSTer terms used here

- **`emu`**: the core's top module. The framework's `sys_top.v` instantiates it
  ([L1765](https://github.com/lambdamikel/Microtronic_MiSTer/blob/08a388148610f3e1087f18e18cbf10820e50574e/sys/sys_top.v#L1765))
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
- **`status[127:0]`**: the option bits from the OSD. Main_MiSTer normally saves them in the
  core's config file.
- **`status_menumask`**: input to `hps_io` for hiding or disabling menu entries (0 here).
- **`buttons[1:0]`**: the I/O board's buttons as seen by the core: [1] user, [0] OSD.
- **`ps2_key[10:0]`**: one keyboard event: scan code, extended flag, pressed flag, and a toggle
  bit for each new event.
- **`ioctl_download / ioctl_index / ioctl_wr / ioctl_addr / ioctl_dout / ioctl_wait`**: the
  ARM-to-FPGA file transfer. The download flag is high for the whole transfer; there is one
  `wr` pulse per byte. `ioctl_wait` lets the core stall it (unused here).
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
