#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (c) 2026 Andrew Druchenko
"""Cut the b43 firmware files out of a wl driver module, as b43-fwcutter does for the drivers it
knows (b43-fwcutter has no table for wl 5.110.27).

usage: wl2b43fw.py <wl.ko> <outdir> [<phytypes> <corerevs>]

With phytypes (e.g. "N,HT") and core revisions (e.g. "16,28,29,30"), only the files b43 loads for
those are written (its b43_try_request_fw() choice), as b43-fwsquash.py does for b43-fwcutter's
output; without, all of them.

wl.ko embeds the microcode as d11ucode<rev>[_<phy>] (u32 words, the module's byte order; the
length in the matching ...sz symbol) and the initial values as d11<phy><n>[bs]initvals<rev>
({u16 addr, u16 size, u32 value} records ending at addr 0xffff). b43 wants them as
ucode<rev>[_<phy>].fw ('u', big-endian words) and <phy><n>[bs]initvals<rev>.fw ('i', records of
a be16 offset, bit 15 set for 32-bit values, and the be16/be32 value), each behind its 8-byte
header (type, version 1, two pad bytes, be32 length or record count).
"""
import os
import re
import struct
import sys

from elftools.elf.elffile import ELFFile

UCODE = re.compile(r'^d11(ucode\d+(?:_[a-z]+)?)$')
INITVALS = re.compile(r'^d11([a-z0-9]+(?:bs)?initvals\d+)$')


def b43_wants(phys, revs):
    """File names b43 requests for these PHY types and core revisions (main.c, b43_try_request_fw)"""
    names = set()
    for rev in revs:
        for phy in phys:
            uc = {
                30: {'N': 'ucode30_mimo'}, 29: {'HT': 'ucode29_mimo'}, 26: {'HT': 'ucode26_mimo'},
                28: {'N': 'ucode25_mimo', 'LCN': 'ucode25_lcn'}, 25: {'N': 'ucode25_mimo', 'LCN': 'ucode25_lcn'},
                24: {'LCN': 'ucode24_lcn'}, 23: {'N': 'ucode16_mimo'},
            }.get(rev, {}).get(phy)
            if uc is None and 16 <= rev <= 19:
                uc = {'N': 'ucode16_mimo', 'LP': 'ucode16_lp'}.get(phy)
            if uc is None and rev in (13, 14, 15):
                uc = 'ucode%d' % rev
            if uc is None and rev in (11, 12):
                uc = 'ucode11'
            if uc is None and 5 <= rev <= 10:
                uc = 'ucode5'
            iv = None
            if phy == 'N':
                iv = {30: 'n16initvals30', 28: 'n0initvals25', 25: 'n0initvals25', 24: 'n0initvals24',
                      23: 'n0initvals16', 16: 'n0initvals16', 17: 'n0initvals16', 18: 'n0initvals16',
                      11: 'n0initvals11', 12: 'n0initvals11'}.get(rev)
            elif phy == 'HT':
                iv = {29: 'ht0initvals29', 26: 'ht0initvals26'}.get(rev)
            elif phy == 'LP':
                iv = 'lp0initvals16' if 16 <= rev <= 18 else ('lp0initvals%d' % rev if rev in (13, 14, 15) else None)
            elif phy == 'LCN':
                iv = 'lcn0initvals24' if rev == 24 else None
            elif phy == 'G':
                iv = 'b0g0initvals13' if rev == 13 else ('b0g0initvals5' if 5 <= rev <= 10 else None)
            for n in (uc, iv, iv and iv.replace('initvals', 'bsinitvals')):
                if n:
                    names.add(n + '.fw')
    return names


def header(typ, count):
    return struct.pack('>BBxxI', ord(typ), 1, count)


def main(ko, out, phys=None, revs=None):
    elf = ELFFile(open(ko, 'rb'))
    le = elf.little_endian
    syms = {s.name: s for s in elf.get_section_by_name('.symtab').iter_symbols() if s.name}

    def blob(s):
        sec = elf.get_section(s['st_shndx'])
        return sec.data()[s['st_value']:s['st_value'] + s['st_size']]

    os.makedirs(out, exist_ok=True)
    n = 0
    for name in sorted(syms):
        m = UCODE.match(name)
        if m and name + 'sz' in syms:
            data = blob(syms[name])
            size = struct.unpack('<I' if le else '>I', blob(syms[name + 'sz'])[:4])[0]
            if size < 64 or size > len(data):
                continue        # placeholder for a core rev this build left out
            words = struct.unpack(('<' if le else '>') + '%dI' % (size // 4), data[:size - size % 4])
            payload = struct.pack('>%dI' % len(words), *words)
            open(os.path.join(out, m.group(1) + '.fw'), 'wb').write(header('u', len(payload)) + payload)
            n += 1
            continue
        m = INITVALS.match(name)
        if m:
            data, payload, cnt = blob(syms[name]), b'', 0
            for i in range(0, len(data) - 7, 8):
                addr, size, val = struct.unpack('<HHI' if le else '>HHI', data[i:i + 8])
                if addr == 0xffff:
                    break
                if size == 4:
                    payload += struct.pack('>HI', addr | 0x8000, val)
                elif size == 2:
                    payload += struct.pack('>HH', addr, val & 0xffff)
                else:
                    sys.exit('%s: record %d has size %d' % (name, i // 8, size))
                cnt += 1
            if cnt:
                open(os.path.join(out, m.group(1) + '.fw'), 'wb').write(header('i', cnt) + payload)
                n += 1
    if not n:
        sys.exit('no firmware found in %s' % ko)
    if phys and revs:
        want = b43_wants([p.strip().upper() for p in phys.split(',') if p.strip()],
                         [int(r) for r in revs.split(',') if r.strip()])
        for f in os.listdir(out):
            if f.endswith('.fw') and f not in want:
                os.unlink(os.path.join(out, f))
        n = len([f for f in os.listdir(out) if f.endswith('.fw')])
    print('wl2b43fw: %d files from %s' % (n, os.path.basename(ko)))
    return 0


if __name__ == '__main__':
    if len(sys.argv) not in (3, 5):
        sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
