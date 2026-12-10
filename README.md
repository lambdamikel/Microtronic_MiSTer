# Busch Microtronic 2090 for MiSTer

The Busch Microtronic 2090 (1981), a 4-bit educational computer, as a
[MiSTer](https://github.com/MiSTer-devel/Main_MiSTer/wiki) core. It runs the
original TMS1600 firmware ROM; the 2114 program memory, keypad, six-digit display,
inputs, outputs, carry/zero LEDs and the 1 Hz clock are wired as on the real board.

The CPU and board are a port of the
[browser emulator](https://lambdamikel.github.io/microtronic-emulator/)
([source](https://github.com/lambdamikel/microtronic-emulator)), and they are
checked against it instruction by instruction (see *Verification*).

![The core running the clock program from the programmer's guide, with the 1 Hz clock cable on input 4](docs/screenshot.png)

This is version 1.1; the F12 menu shows the version and build date. Version 1.1
loads programs the way the browser emulator does: reset, clear the program memory,
store the file, type `HALT NEXT 0 0`.

Code tour: [docs/CODE-TOUR.md](docs/CODE-TOUR.md), a guided walk through the source.

Demo video on YouTube (click the picture):

[![Demo video: the Busch 2090 Microtronic core on the MiSTer DE10-Nano](https://img.youtube.com/vi/vhijCqyAK6E/maxresdefault.jpg)](https://www.youtube.com/watch?v=vhijCqyAK6E)

## Installation

- Copy `releases/Microtronic_<date>.rbf` to `_Computer/` on the SD card.
- Copy `dist/games/Microtronic/` to `games/Microtronic/`: 37 programs from the
  Busch manuals, the programmer's guide, and Björn Rathje's games.

## Keys

| PC key | Microtronic |
|---|---|
| `0`–`9`, `A`–`F` (and the keypad digits) | hex keys |
| `H` | HALT |
| `N`, `Enter`, `Space` | NEXT |
| `R` | RUN |
| `S`, `T` | STEP |
| `K` | BKP |
| `G` | REG |
| `P` | PGM |
| `Backspace`, `Delete`, `X` | C/CE |
| `,` and `.` | the red keys G and H |
| `F1`–`F4` | switch inputs 1–4 high or low |
| `Esc` | reset |
| `F12` | MiSTer menu |

These are the same keys as in the browser emulator. A key tap is held for at
least 5,000 instruction cycles (60 ms), so the firmware's keypad scan always sees it.

## Menu

- **Load program**: a `.MIC` file. This is the text format of the
  [Busch-2090 software archive](https://github.com/lambdamikel/Busch-2090/tree/master/software):
  `#` or `;` start comments, `@ hh` sets the address, and every three-digit
  hex word is one instruction. Loading does what the browser emulator's
  *Open* does: it resets the CPU, sets all 256 program words to 000, parses the
  file in hardware as it streams in and writes it into the 2114, and 30,000
  instruction cycles later (a third of a second at the original speed) types
  `HALT NEXT 0 0`, so the display shows address 00. Press
  `RUN` (`R`) to start the program. The CPU is held while the file loads, so
  nothing the firmware does can overwrite a loaded word.
- **Speed**: Original (83,333 instruction cycles per second), 4×, 16× or ¼×.
- **1 Hz clock cable to**: plug the clock output into input 1–4.
- **Red key G / H wired to**: which input each red key pulls high (by default G
  goes to input 1 and H to input 2, as in the browser emulator).
- **Piezo buzzer on**: the buzzer block on output 1–4, a 2.4 kHz tone while the
  output is high.
- **Patch cable from / to**: an output-to-input cable.

Every program file that needs wiring says so in its second line, for example
`# MiSTer menu: Piezo buzzer on = Output 1; 1 Hz clock cable to = Input 4`.

## Screen

The picture is drawn at 640×480. It has the I/O strip with the output LEDs
and the input jacks (a yellow plug shows a high input), the 1 Hz LED, the badge
(the lettering traced from a photo of the real one, as in the browser emulator; `tools/mkbadge.py`),
the carry/zero LEDs, and the slanted red six-digit display. Below are the red
keys G/H and the keypad, where held keys light up. Display segments and LEDs show
how long they were on (averaged over 2,048 instruction cycles), so the multiplexed
display and dimmed LEDs look as they do on the real thing.

## Not (yet) included

- The tone circuit (multivibrator) and the PicoRAM 2090 sound extension,
  so the programs that need them are left out of `games/Microtronic`.
- The 2095 cassette interface.
- Saving programs.

## Verification

`sim/` holds a lockstep test. One stimulus script (key presses, input levels,
the clock and patch cables, program loads, warm resets) drives both the
browser emulator's JavaScript core (`jsref.sh`, in headless Chrome) and this
Verilog in Verilator (`tb_lockstep.cpp`). Both chain a hash of the CPU state
after every instruction, and print it along with RAM and 2114 hashes at
checkpoints. All eight scenarios match at every checkpoint, about 6 million
instructions in all: boot, keypad entry, guide programs, inputs with clock and
patch cables, the built-in PGM programs, Blockade and Lunar Lander (`games`),
the edge cases of the arithmetic (`edge`: decimal digits 9, A and B in MULT and
DIV, carries, borrows, compares, shifts, HXDZ/DZHX limits), and a program loaded
over a running one the way the emulator loads (`load`).

`tb_video.cpp` runs the board with the hardware loader and the video. Its run of
`scen_vload.txt`, the `load` scenario with the real loader instead of the
emulator's steps, gives the same checkpoint hashes. `check_loader.py` streams
`.MIC` files through the loader, each on top of another program, and checks that
the 2114 then holds exactly what the browser emulator's parser gives: all 37
files in `dist/` and all 27 in the Busch-2090 archive pass. `lint/tb_collide.sv`
forces a CPU write to the 2114 on every clock of a load and checks that none
lands, and `lint/tb_kbd.sv` tests the PC keyboard path.

The tests need Verilator 5 and Icarus Verilog (the
[OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) has both),
Python 3, Google Chrome for `jsref.sh`, and clones of
[microtronic-emulator](https://github.com/lambdamikel/microtronic-emulator) and
[Busch-2090](https://github.com/lambdamikel/Busch-2090) next to this repository
(or set `MICROTRONIC_EMU` and `BUSCH2090` to their paths). Run everything from
the repository root:

```
git clone https://github.com/lambdamikel/microtronic-emulator ../microtronic-emulator
git clone https://github.com/lambdamikel/Busch-2090 ../Busch-2090

# Microtronic.sv includes build_id.v, which Quartus writes (sys/build_id.tcl); for the
# simulations of Microtronic.sv below, write one by hand
printf '`define BUILD_DATE "000000"\n' > build_id.v

# lockstep: the Verilog against the browser emulator (mkscen.py writes the scen_*.txt
# files into the current directory, hence sim/)
(cd sim && python3 mkscen.py)
verilator --cc --exe --build -Wno-fatal --top-module microtronic -Mdir sim/obj -o tb_lockstep \
  rtl/microtronic.v rtl/tms1600.v sim/tb_lockstep.cpp
for s in boot keys first inout pgm games edge load; do
  sim/obj/tb_lockstep sim/scen_$s.txt > sim/v_$s.txt
  sim/jsref.sh sim/scen_$s.txt > sim/j_$s.txt
  cmp -s sim/v_$s.txt sim/j_$s.txt && echo "$s: match" || echo "$s: DIFFERENT"
done

# board, hardware loader and video
verilator --cc --exe --build -O3 -Wno-fatal --top-module sim_top -Mdir sim/objv -o tb_video \
  sim/sim_top.v rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v rtl/video.v sim/tb_video.cpp
sim/objv/tb_video sim/scen_vload.txt | grep '^chk' | while read l; do
  grep -qxF "$l" sim/v_load.txt && echo "as in lockstep: $l" || echo "DIFFERENT: $l"
done
python3 sim/check_loader.py dist
python3 sim/check_loader.py ../Busch-2090/software
sim/objv/tb_video sim/scen_v1.txt              # writes the frames sim/f1.ppm and sim/f2.ppm

# Icarus Verilog: forced write collisions during a load, the keyboard path (about a minute)
iverilog -g2012 -o sim/lint/tb_collide.out sim/lint/tb_collide.sv rtl/microtronic.v rtl/tms1600.v rtl/mic_loader.v
vvp -n sim/lint/tb_collide.out
iverilog -g2012 -o sim/lint/tb_kbd.out sim/lint/tb_kbd.sv Microtronic.sv rtl/microtronic.v rtl/tms1600.v \
  rtl/mic_loader.v rtl/video.v
vvp -n sim/lint/tb_kbd.out

# lint of the whole core (MiSTer framework modules stubbed)
verilator --lint-only -Wno-fatal --top-module emu sim/lint/stubs.sv Microtronic.sv rtl/microtronic.v \
  rtl/tms1600.v rtl/mic_loader.v rtl/video.v
```

## Building

Quartus Prime Lite 17.0 (as for all MiSTer cores): open `Microtronic.qpf` and
compile, or run `quartus_sh --flow compile Microtronic`; the core is
`output_files/Microtronic.rbf`. The build writes `build_id.v` with the date shown in
the menu. The framework in `sys/` comes from
[Template_MiSTer](https://github.com/MiSTer-devel/Template_MiSTer).

## Credits

- Michael Wessel: the browser emulator this core is ported from, and the ROM dump and Microtronic Phoenix
  ([Busch-2090](https://github.com/lambdamikel/Busch-2090),
  [microtronic-phoenix](https://github.com/lambdamikel/microtronic-phoenix)).
- Jason T. Jacques: the TMS1000-family emulator whose semantics the CPU follows.
- Björn Rathje: Kniffel, Mensch ärgere dich nicht and Monarch, included with his permission.
- The 8×16 font is misc-fixed (public domain).
- Made with Claude Opus 5.5 (Claude Code), together with Michael Wessel.

The core is GPL-3. The MiSTer framework in `sys/` keeps its own licence (GPL-2 or later).
The Microtronic firmware ROM (`rtl/microtronic_rom.hex`) remains
© Busch and is not covered by the licence; neither are Björn Rathje's programs.
