#!/usr/bin/env python3
"""Memasang ikon Si Otan ke EXE hasil export, tanpa rcedit/Wine.
Slot ikon template Godot ditimpa di tempat, jadi ukuran berkas dan offset PCK tetap.
Slot 128 dan 256 digabung untuk satu ikon 256 px; Windows mengecilkannya sendiri untuk 128.
Pakai: python3 tools/patch_exe_icon.py build/PabrikCeria77.exe   (butuh pillow, pefile)"""
import io
import struct
import sys
from pathlib import Path
import pefile
from PIL import Image, ImageDraw, ImageFilter

RAW = Image.open(Path(__file__).resolve().parent.parent / "assets/raw/icon_raw.png").convert("RGB")
FACE = RAW.crop((160, 95, 645, 580))   # ukuran kecil: wajah saja
BUST = RAW.crop((0, 69, 864, 933))


def rounded(im, size):
    m = Image.new("L", (1024, 1024))
    ImageDraw.Draw(m).rounded_rectangle((0, 0, 1023, 1023), 200, fill=255)
    im = im.convert("RGBA")
    im.putalpha(m.resize((size, size), Image.LANCZOS))
    return im


def dib(size):
    im = rounded(FACE.resize((size, size), Image.LANCZOS), size)
    px = im.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
    mask = bytes((size + 31) // 32 * 4 * size)
    return struct.pack("<IiiHHIIiiII", 40, size, size * 2, 1, 32, 0, len(px) + len(mask), 0, 0, 0, 0) + px + mask


def png(size, limit):
    im = BUST.resize((size, size), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
    for colors in (256, 192, 128, 96):
        b = io.BytesIO()
        rounded(im.quantize(colors, dither=Image.Dither.NONE), size).save(b, "PNG", optimize=True)
        if b.tell() <= limit:
            print(f"ikon {size}px: {colors} warna, {b.tell()} dari {limit} byte")
            return b.getvalue()
    raise SystemExit(f"ikon {size} tidak muat")


def main(path):
    pe = pefile.PE(path, fast_load=True)
    pe.parse_data_directories([pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_RESOURCE"]])
    res = {t.id: t.directory.entries for t in pe.DIRECTORY_ENTRY_RESOURCE.entries}
    icons = {e.id: e.directory.entries[0].data.struct for e in res[3]}
    grp = res[14][0].directory.entries[0].data.struct
    goff = pe.get_offset_from_rva(grp.OffsetToData)
    with open(path, "rb") as f:
        f.seek(goff)
        g = f.read(grp.Size)
    if struct.unpack_from("<H", g, 4)[0] != 6:
        raise SystemExit("bukan template Godot asli (atau ikon sudah dipasang)")
    slots = [struct.unpack_from("<H", g, 18 + i * 14)[0] for i in range(6)]
    a, b = icons[slots[4]], icons[slots[5]]
    assert 0 <= b.OffsetToData - (a.OffsetToData + a.Size) < 16, "slot 128/256 tidak bersebelahan"
    room = b.OffsetToData + b.Size - a.OffsetToData
    group, writes = struct.pack("<HHH", 0, 1, 5), []
    for size, iid in zip((16, 32, 48, 64, 256), slots):
        s = icons[iid]
        cap = room if size == 256 else s.Size
        data = png(size, cap) if size == 256 else dib(size)
        assert len(data) <= cap
        writes.append((pe.get_offset_from_rva(s.OffsetToData), data + bytes(cap - len(data))))
        writes.append((s.get_file_offset() + 4, struct.pack("<I", len(data))))
        group += struct.pack("<BBBBHHIH", size % 256, size % 256, 0, 0, 1, 32, len(data), iid)
    writes.append((goff, group + bytes(grp.Size - len(group))))
    writes.append((grp.get_file_offset() + 4, struct.pack("<I", len(group))))
    writes.append((pe.OPTIONAL_HEADER.get_file_offset() + 64, bytes(4)))  # checksum 0 = tidak dipakai
    pe.close()
    with open(path, "r+b") as f:
        for off, data in writes:
            f.seek(off)
            f.write(data)
    print("ikon terpasang:", path)


if __name__ == "__main__":
    main(sys.argv[1])
