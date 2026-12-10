#!/usr/bin/env python3
"""Write lockstep scenarios: mkscen.py [name ...]  -> scen_<name>.txt in the current directory (run it in sim/).
Scenario "load" also writes scen_vload.txt, the same stimulus for tb_video with the hardware loader."""
import os, re, sys
# clones of lambdamikel/microtronic-emulator and lambdamikel/Busch-2090, next to this repo by default
REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ROOT = os.path.join(REPO, '..')
EMU = os.environ.get('MICROTRONIC_EMU', os.path.join(ROOT, 'microtronic-emulator')) + '/'
BUSCH = os.environ.get('BUSCH2090', os.path.join(ROOT, 'Busch-2090')) + '/'
def mic(path):
    a, out = 0, []
    for line in open(path):
        line = line.split('#')[0].strip()
        if not line: continue
        if line.startswith('@'): a = int(line[1:].split()[0], 16); continue
        for w in line.split():
            if re.fullmatch(r'[0-9A-Fa-f]{3}', w): out.append((a, w)); a += 1
    blocks, cur = [], None
    for a, w in out:
        if cur and cur[0] + len(cur[1]) == a: cur[1].append(w)
        else: cur = [a, [w]]; blocks.append(cur)
    return ''.join(f"load {a:02x} {' '.join(ws)}\n" for a, ws in blocks)
def keys(s, hold=12000, gap=12000):
    return ''.join(f"down {k}\nrun {hold} 2000\nup {k}\nrun {gap} 2000\n" for k in s.split())
def emload(rel):
    """the emulator's "Open file" (js/ui.js loadText): warm reset, all 256 words 000, the file's words,
    then HALT NEXT 0 0 typed after BOOT = 30000 cycles, each key held HOLD = 8000 and GAP = 8000 apart"""
    return ("reset\nload 00 " + " ".join(["000"] * 256) + "\n" + mic(os.path.join(REPO, rel)) +
            "run 30000 2000\n" + keys("HALT NEXT 0 0", 8000, 8000))
def vload(rel):                                    # the same with rtl/mic_loader.v, which types the keys itself
    return f"mic {rel}\nrun {30000 + 4 * 16000}\n"
# straight-line program for "edge": the decimal-digit checks in MULT and DIV (the firmware's ALEM compares
# a digit with 10: digits 9, A and B), DIV with remainders and by zero, then flag edges of the arithmetic:
# carries at F+1 and 8+8, borrows at 0-1, CMP/CMPI equal and one either side, shifts out of both ends,
# ADC/SUBC with carry, AND/OR to zero and F, HXDZ at 999 and 1000, DZHX with a digit A
EDGE = """
F08 190 F70 F0B   F08 1A0 F0B   F08 1A0 F70 190 F0B   F08 1B0 F0C
F08 170 F70 130 F0C   F08 F70 130 F0C
F08 1F0 111 401  1F0 101 401  180 181 401  110 5F0
100 111 610  110 111 610  100 710  700
150 151 801  161 801  141 801
150 950 940 960  1F0 9F0 900  100 900 9F0
180 FA0  110 F90  1F0 F90
F09 1F0 FB0  F09 100 FC0  F0A 100 FC0
100 F80  1A0 151 201 A01
17D 1EE 13F F03  18D 1EE 13F F03
19D 19E 19F F04  1AD 19E 19F F04
F00
""".split()
S = {}
S['boot'] = "run 300000 1000\n"
S['keys'] = "run 60000 2000\n" + keys("HALT NEXT 0 0 F 1 0 NEXT 1 2 3 NEXT C 0 0 NEXT HALT NEXT 0 0 RUN") + "run 100000 2000\n" + keys("HALT REG 7 5 HALT CCE BKP 0 3 STEP STEP")
S['first'] = "run 60000 2000\n" + mic(EMU + 'programs/guide/G-FIRST.MIC') + keys("HALT NEXT 0 0 RUN") + "run 200000 2000\n"
S['inout'] = ("run 60000 2000\n" + mic(EMU + 'programs/guide/G-INOUT.MIC') + keys("HALT NEXT 0 0 RUN") +
              "run 50000 2000\ndin 5\nrun 50000 2000\ndin 10\nrun 50000 2000\nclock 4\nrun 250000 2000\npatch 0 1\nrun 100000 2000\nunpatch\nclock 0\ndin 0\nrun 30000 2000\n")
S['pgm'] = "run 60000 2000\n" + keys("HALT PGM 7") + "run 200000 2000\n" + keys("1 2 3 NEXT") + "run 300000 2000\nreset\nrun 100000 2000\n" + keys("HALT PGM 1") + "run 100000 2000\n"
S['games'] = ("run 60000 2000\n" + mic(BUSCH + 'software/BLOCKADE.MIC') + keys("HALT NEXT 0 0 RUN") + "run 300000 2000\n"
              + keys("1 3 2 4 6 8") + "run 200000 2000\n" + keys("HALT") + mic(EMU + 'programs/sound/LUNAR-SOUND.MIC') + keys("NEXT 0 0 RUN") + "run 300000 2000\n" + keys("5 0 NEXT 9 9 NEXT") + "run 300000 2000\n")
S['edge'] = "run 60000 2000\nload 00 " + " ".join(EDGE) + "\n" + keys("HALT NEXT 0 0 RUN") + "run 320000 2000\n"
# BLOCKADE loaded and running, then G-FIRST loaded over it: as the emulator loads (S) and as the core does (V)
BLK, GF = 'dist/games/Microtronic/Busch/BLOCKADE.MIC', 'dist/games/Microtronic/Guide/G-FIRST.MIC'
def loadscen(ld):
    return ("run 60000 2000\n" + ld(BLK) + "check\n" + keys("RUN") + "run 200000 2000\n" + keys("1 3 2 4") +
            "run 50000 2000\ncheck\n" + ld(GF) + "check\n" + keys("RUN") + "run 100000 2000\ncheck\n")
S['load'] = loadscen(emload)
V = {'load': loadscen(vload)}
for n in (sys.argv[1:] or S):
    open(f'scen_{n}.txt', 'w').write(S[n]); print(n, S[n].count('\n'), 'lines')
    if n in V: open(f'scen_v{n}.txt', 'w').write(V[n]); print('v' + n, V[n].count('\n'), 'lines')
