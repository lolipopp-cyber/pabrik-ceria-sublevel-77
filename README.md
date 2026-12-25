# Pabrik Ceria Abadi: Sub-Level 77

Horor maskot 3D orang pertama. Kamu teknisi yang diminta turun 77 lantai untuk mematikan satu sakelar, dan 4.096 maskot berusaha menghentikanmu.

![16 jenis maskot](docs/maskot.jpg)

Unduh APK Android dan EXE Windows di [Releases](../../releases/latest).

## Kontrol

| Aksi | PC | Android |
|---|---|---|
| Gerak / lihat | WASD / mouse | jempol kiri / geser kanan |
| Grab-Tool | klik kiri atau E | TARIK |
| Senter UV | klik kanan atau F | UV |
| Lari | Shift | LARI |
| Tablet bestiary | Tab | TABLET |
| Jeda | Esc | JEDA |

Tarik semua tuas, bawa kabel dari generator ke soket lift, lalu setrum panelnya. Mulai lantai 3 urutan tuas ditulis dengan cat yang hanya terlihat di bawah Senter UV.

## Membangun dari sumber

Butuh Godot 4.4.1 dan Python 3 dengan `pillow`, `numpy`, `scikit-image`, dan `fast-simplification`.

```
python3 tools/sculpt_parts.py
python3 tools/prepare_3d_assets.py
python3 tools/generate_4000_monsters.py
python3 tools/generate_3d_audio.py
godot --headless --import --path .
bash tests/run.sh
```

Setelah export Windows, pasang ikonnya dengan `python3 tools/patch_exe_icon.py build/PabrikCeria77.exe` (butuh `pefile`).

Semua maskot dirakit saat dimainkan oleh `scripts/MascotFactory.gd` dari `data/monsters_4000.json` dan bagian tubuh pahatan di `data/parts.bin`. Ikon dirender dari model game dengan `tools/render_icon.gd`.
