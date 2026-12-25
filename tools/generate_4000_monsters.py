#!/usr/bin/env python3
"""4.096 monster = 64 karakter x 64 julukan. Nama dan kombinasi tubuh dijamin unik."""
import json
import random
from pathlib import Path

R = random.Random(774096)
OUT = Path(__file__).resolve().parent.parent / "data/monsters_4000.json"

HEADS = {
    "monyet": ["Otan", "Kera Kliwon", "Lutung", "Bekantan"],
    "kunti": ["Kuntibot", "Mbak Melati", "Neng Kunti", "Nyai Kabel"],
    "tv": ["Teve", "Pak Siaran", "Mas Antena", "Bang Tabung"],
    "beruang": ["Beruang Madu", "Bruno", "Om Gembul", "Boni"],
    "kelinci": ["Kelinci Cici", "Lompat", "Kuping", "Wortel"],
    "badut": ["Badut Bimbim", "Cak Lucu", "Kang Tawa", "Pipit"],
    "kucing": ["Kucing Oyen", "Meong", "Si Belang", "Mpus"],
    "robot": ["Robi", "Mesin Tujuh", "Kaleng", "Unit Baut"],
    "pocong": ["Pocbot", "Cong", "Lontong", "Guling"],
    "ayam": ["Ayam Jago", "Kukuruyuk", "Petok", "Pitik"],
    "kodok": ["Kodok Ngorek", "Bangkong", "Precil", "Katak Kawat"],
    "jam": ["Jam Dinding", "Tik Tok", "Pak Waktu", "Mbah Detik"],
    "lampu": ["Bohlam", "Petromaks", "Neon", "Teplok"],
    "boneka": ["Boneka Susi", "Dek Manis", "Unyil Besi", "Putri Porselen"],
    "gajah": ["Gajah Bona", "Belalai", "Gading", "Tante Gajah"],
    "tengkorak": ["Jerangkong", "Tulang", "Mbah Tengkor", "Rangka"],
}
EPITHET = {
    "seram": ["Karatan", "Haus Tawa", "Tanpa Mata", "Penunggu Lift", "Berdarah Oli", "Sobek", "Pembisik",
              "Malam Jumat", "Gosong", "Patah Leher", "Kelaparan", "Tak Pernah Tidur", "Penyeret Rantai",
              "dari Tungku", "Pemakan Senter", "Berkulit Retak", "Terkubur", "Bergigi Paku", "Pengintai",
              "Terakhir", "Tanpa Nama", "Bersuara Ibu"],
    "lucu": ["Kebelet Pipis", "Salah Kostum", "Tukang Ngutang", "Doyan Seblak", "Kesemutan", "Joget Koplo",
             "Lupa Sarapan", "Masuk Angin", "Anti Mandi", "Tukang Ngorok", "Keseleo", "Baperan", "Kurang Piknik",
             "Kang Parkir", "Hobi Karaoke", "Telat Gajian", "Takut Cicak", "Salah Alamat", "Ketawa Sendiri",
             "Kepedesan", "Jomblo Abadi"],
    "unik": ["Berkepala Dingin", "Setengah Jadi", "Prototipe Nol", "Terbalik", "Bermagnet", "Penghafal Pi",
             "Beraroma Kopi", "Pengumpul Kancing", "Dua Bayangan", "Pemimpi", "Transparan", "Berdetak Mundur",
             "Penjual Hujan", "Berbahasa Morse", "Kiriman Pos", "Tanpa Bayangan", "Berlumut", "Pemakan Warna",
             "Penghitung Paku", "Dari Besok", "Tukar Badan"],
}
BODIES = ["tong", "pir", "kotak", "ramping", "pegas", "bola", "kodok_monyet", "gaun"]
LIMBS = ["pipa", "pegas", "ruas", "cakar", "buntet", "laba", "palu", "campur"]
ACCS = ["polos", "helm", "topi_pesta", "peci", "dasi", "syal", "kunci_putar", "balon", "sayap", "cerobong",
        "tanduk", "antena", "ransel", "celemek", "rantai", "payung"]
AIS = ["Stalker", "Freeze-on-UV", "Mimic", "Prankster", "Charger", "Ceiling-Lurker"]
W = {"seram": [5, 5, 3, 0, 4, 4], "lucu": [1, 2, 3, 8, 2, 1], "unik": [3, 3, 5, 2, 2, 3]}
# Palet mainan pudar pilihan tangan: utama, kedua, aksen. Maks. tiga warna per maskot.
PAL = {
    "seram": [("5b4a3e", "b9a68a", "7d2a26"), ("3c4a4c", "a59a80", "8c3b2a"), ("6d2f2c", "c7b08a", "2f3536"), ("8a8068", "4b3a35", "6b2328"),
              ("2e3138", "8e8574", "a34a2c"), ("565c45", "b7a57e", "3a2a2c"), ("77543a", "cdb892", "35434a"), ("4a3448", "a99a86", "8f7a35")],
    "lucu": [("c8962e", "e2d2a4", "37596b"), ("b65a3c", "e4cfa0", "3f6e66"), ("5f8f86", "e3d6b0", "c0573a"), ("c98a93", "efe0c4", "6a3b4c"),
             ("8a9a4c", "e8d9a6", "a8472f"), ("5a7ea0", "e6d8b4", "c98f2e"), ("d0a04a", "7a3f34", "4a6f6a"), ("a8624a", "d9b26a", "2f4858")],
    "unik": [("6a5a86", "d2c096", "b4862e"), ("3f7a72", "d8b46a", "7a2f3c"), ("a8853f", "4c5a66", "9c3f34"), ("7f8d8c", "c4553c", "2f3a44"),
             ("5c6b3e", "d6a08a", "4b3550"), ("94505e", "c9c2a0", "2f5a5e"), ("44617c", "cf9a4c", "8d3a3a"), ("b7a98c", "5a7a6a", "93402e")],
}
EYES = {"seram": ["ffe9a0", "ff3b1f", "f4f4e0", "ff8a1f"], "lucu": ["fff4c0", "9dffb0", "ffd34a"],
        "unik": ["7dfff0", "c58aff", "b8ff4a", "ffffff"]}

ASAL = ["Dirakit di Lini {l} tahun {y}", "Ditemukan utuh di Gudang {l} tahun {y}", "Dipesan untuk ulang tahun {y}, tak pernah diambil",
        "Gagal uji mutu {y} sebanyak {l} kali", "Dulu penyambut tamu di Gerbang {l}", "Disalin dari gambar anak karyawan tahun {y}",
        "Hilang dari inventaris {y}, muncul lagi sendiri", "Dibuat dari sisa {l} maskot lain"]
SIFAT = {
    "seram": ["Menirukan napas orang di belakangnya.", "Tersenyum lebih lebar setiap lampu mati.", "Mengetuk dinding tiga kali sebelum datang.",
              "Rekaman suaranya bukan milik siapa pun di pabrik.", "Selalu menghadap ke pintu, walau sudah diputar.", "Meninggalkan jejak oli yang masih hangat.",
              "Masih bertugas. Tidak ada yang tahu tugasnya apa.", "Memanggil teknisi dengan nama lengkap."],
    "lucu": ["Tertawa dulu, baru cari leluconnya.", "Pernah mogok kerja karena bannya kurang musik.", "Mengira semua orang adalah tukang bakso.",
             "Kalau kaget, bautnya copot satu.", "Bangga sekali pada tariannya yang buruk.", "Minta tolong difoto, lalu lupa bergaya.",
             "Menyimpan 41 kaus kaki, semuanya kiri.", "Selalu kalah main petak umpet melawan tembok."],
    "unik": ["Suhunya selalu tepat 17 derajat.", "Bayangannya terlambat dua detik.", "Hanya bergerak pada menit ganjil.",
             "Beratnya berubah sesuai jumlah orang di ruangan.", "Berdengung di nada yang sama dengan lift.", "Menulis angka 77 pada setiap benda datar.",
             "Tak pernah muncul di kamera pengawas.", "Isinya kosong, tetapi terdengar penuh."],
}
KIAT = {
    "Stalker": "Berhenti bila ditatap.", "Freeze-on-UV": "Beku hanya di bawah Senter UV.", "Mimic": "Menyamar jadi peti; UV membongkarnya.",
    "Prankster": "Tidak melukai, tapi menguras baterai.", "Charger": "Ambil ancang-ancang, lalu menyeruduk lurus.",
    "Ceiling-Lurker": "Menunggu di langit-langit; usir dengan UV.",
}


def main():
    pairs = [(h, n, t, e) for h, ns in HEADS.items() for n in ns for t, es in EPITHET.items() for e in es]
    assert len(pairs) == 4096
    first = next(p for p in pairs if p[1] == "Otan" and p[3] == "Karatan")
    pairs.remove(first)
    R.shuffle(pairs)
    pairs.insert(0, first)
    # 50 per lantai x 77 = 3850; sisanya 246 khusus Abyss
    floors = [f for f in range(1, 78) for _ in range(50)] + ["Abyss"] * 246
    out, combos = [], set()
    for i, ((head, nama, tipe, jul), fl) in enumerate(zip(pairs, floors)):
        while True:
            c = (head, R.choice(BODIES), R.choice(LIMBS), R.choice(ACCS))
            if i == 0:
                c = ("monyet", "kodok_monyet", "ruas", "polos")
            if c not in combos:
                combos.add(c)
                break
        depth = 78 if fl == "Abyss" else fl
        top = 2.4 + 4.1 * depth / 78
        size = min(6.5, 0.6 + (top - 0.6) * R.random() ** 1.5)
        ai = R.choices(AIS, W[tipe])[0]
        pal = list(R.choice(PAL[tipe]))
        if i == 0:
            size, ai, pal = 1.9, "Stalker", ["6b4630", "d8bf94", "3d5a70"]
        lore = f"{R.choice(ASAL).format(l=R.randint(2, 12), y=R.randint(1971, 1987))}. {R.choice(SIFAT[tipe])} {KIAT[ai]}"
        out.append({"id": i + 1, "nama": f"{nama} {jul}", "tipe": tipe, "lantai": fl, "ai": ai, "head": c[0], "body": c[1],
                    "limbs": c[2], "accessory": c[3], "ukuran": round(size, 2), "warna": pal, "mata": R.choice(EYES[tipe]),
                    "karat": round(R.uniform(0.25, 0.9), 2), "retak": round(R.uniform(0.1, 1), 2), "lore": lore})
    out[0].update(karat=0.35, retak=0.6, mata="ffe9a0")
    out[-1]["ukuran"], out[1]["ukuran"] = 6.5, 0.6
    assert len({m["nama"] for m in out}) == len(combos) == 4096
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text("[\n" + ",\n".join(json.dumps(m, ensure_ascii=False, separators=(",", ":")) for m in out) + "\n]\n", encoding="utf-8")
    print("monster:", len(out), "| ukuran", min(m["ukuran"] for m in out), "-", max(m["ukuran"] for m in out),
          "|", {a: sum(m["ai"] == a for m in out) for a in AIS})


if __name__ == "__main__":
    main()
