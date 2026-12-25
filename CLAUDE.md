# CLAUDE.md - PABRIK CERIA ABADI: SUB-LEVEL 77 (4.096 Maskot Monster 3D)

## 1. ATURAN EFISIENSI KHUSUS OPUS 5.6 (MODE SEDANG / MEDIUM)
- **Irit Token & Cepat:** Tulis kode GDScript modular & padat (maksimal 3-4 file per giliran). Jangan membaca ulang file yang baru dibuat dan jangan `ls -R` folder `assets/`.
- **Tanpa Buka GUI Game di VNC:** Validasi error cukup lewat CLI background `godot --headless --quit --path .`.
- **Folder Terisolasi:** Kerjakan seluruhnya di `~/GameMascot3D`.
- **Auto-Release & Auto-Upload GitHub:** Ekspor otomatis ke `build/PabrikCeria77.apk` (Android) dan `build/PabrikCeria77.exe` (Windows Desktop), lalu unggah ke repo GitHub publik baru `pabrik-ceria-sublevel-77` lewat `gh release create v1.0.0`.

## 2. ASET GAMBAR YANG SUDAH TERSEDIA DI `assets/raw/`
- `assets/raw/icon_raw.png`: Ikon 3D Si Otan untuk dikonversi menjadi `assets/icon_512.png` dan `assets/icon_1024.png`.
- `assets/raw/mascot_otan_ref.png`, `mascot_kuntibot_ref.png`, `mascot_funny_tv_ref.png`: Referensi desain 3D maskot seram, horor, dan lucu.
- `assets/raw/tex_rust_factory.png`: Tekstur seamless dinding/lantai pabrik berkarat untuk material 3D PBR.
- `assets/raw/uv_clues_sheet.png`: Simbol cat rahasia UV tersembunyi (potong menjadi 4 sprite UV clue).

## 3. ARSITEKTUR 4.096 MASKOT MONSTER 3D (RINGAN DI HP & PC)
- **DILARANG** membuat 4.096 file `.tscn` terpisah.
- **WAJIB** menggunakan sistem **Procedural Modular 3D Mascot Assembler (`MascotFactory.gd` + `data/monsters_4000.json`)**:
  1. Buat `tools/generate_4000_monsters.py` menghasilkan `data/monsters_4000.json` berisi **4.096 monster unik** (Seram/Horor, Lucu/Konyol, Unik/Aneh) dengan nama Indonesia, lantai kemunculan (`1-77` + `Abyss`), tipe AI (`Stalker`, `Freeze-on-UV`, `Mimic`, `Prankster`, `Charger`, `Ceiling-Lurker`), kombinasi mesh modular (`head`, `body`, `limbs`, `accessory`), ukuran (`0.6m`-`6.5m`), dan shader karat/retakan.
  2. Bangun **1 Scene Universal (`scenes/ModularMascot3D.tscn`)** yang merakit komponen mesh 3D dasar + custom grime/rust shader secara instan saat di-spawn.
  3. Tambahkan **Buku Ensiklopedia Monster ("Bestiary 4.096")** di tablet pemain yang mencatat setiap monster yang disorot Senter UV.

## 4. GAMEPLAY 3D FIRST-PERSON, SENTER UV & GRAB-TOOL
- First-person exploration di 77 Lantai Bawah Tanah + Mode Abyss Tanpa Batas yang gelap, berkarat, kotor, dan penuh kabut (`WorldEnvironment` Fog).
- Alat tangan pertama: Senter UV (`SpotLight3D`) + Grab-Tool penembak kabel listrik 3D fisik untuk menarik tuas, menyambung aliran listrik, dan menyetrum panel.
- Cerita penuh plot twist berlapis (`data/story_77_floors.json`), kontrol PC (WASD + Mouse) & Android (Dual-Thumb Virtual Controls), UI monitor CRT industrial tua (anti-AI-slop), dan Auto-Save (`user://pabrik77_save.json`).
