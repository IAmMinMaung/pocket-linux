#!/usr/bin/env python3
"""Turn the OnePlus 13's own aw882xx_acf.bin (Android: /odm/firmware/) into the register tables the mainline
aw882308 speaker-amplifier driver loads: aw882308-34.bin, aw882308-35.bin and the two -receiver.bin files.

    aw882xx-acf-to-tables.py aw882xx_acf.bin OUTDIR

File layout, read off the phone's file (1792 bytes): 64-byte entries from offset 0x50, one per amplifier and
profile (device index u16 at +0x14, profile u16 at +0x1a: 0 speaker, 10 receiver, size and offset u32 at
+0x20/+0x24). Each entry points at a block with the register count (u32 at +0x3c) and little-endian u16
(register, value) pairs from +0x40, which is the driver's table format as it stands. The output is device
firmware: never commit it.
"""
import os, struct, sys

def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    d = open(sys.argv[1], "rb").read()
    os.makedirs(sys.argv[2], exist_ok=True)
    if d[0x1c:0x22] != b"awinic":
        sys.exit("not an Awinic ACF file")
    seen = set()
    for i in range(4):
        e = d[0x50 + i * 0x40:0x90 + i * 0x40]
        if len(e) < 0x28 or not e[4:11].lower().startswith(b"aw88"):
            sys.exit(f"entry {i}: unexpected layout")
        dev, = struct.unpack_from("<H", e, 0x14)
        prof, = struct.unpack_from("<H", e, 0x1a)
        size, off = struct.unpack_from("<II", e, 0x20)
        blob = d[off:off + size]
        if dev > 1 or prof not in (0, 10) or len(blob) != size or size < 0x44:
            sys.exit(f"entry {i}: unexpected values (device {dev}, profile {prof}, size {size})")
        n, = struct.unpack_from("<I", blob, 0x3c)
        tab = blob[0x40:0x40 + n * 4]
        if len(tab) != n * 4 or n < 16:
            sys.exit(f"entry {i}: table is cut short")
        regs = [struct.unpack_from("<H", tab, k * 4)[0] for k in range(n)]
        if regs[:3] != [3, 4, 5]:
            sys.exit(f"entry {i}: does not start with registers 3, 4, 5")
        name = "aw882308-%02x%s.bin" % (0x34 + dev, "-receiver" if prof else "")
        if name in seen:
            sys.exit(f"entry {i}: second table for {name}")
        seen.add(name)
        open(os.path.join(sys.argv[2], name), "wb").write(tab)
        print(f"{name}: {n} registers, {len(tab)} bytes")
    if len(seen) != 4:
        sys.exit("expected four tables")

main()
