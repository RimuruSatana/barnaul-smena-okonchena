#!/usr/bin/env python3
"""
Downloads genuine Creative Commons / Public Domain audio assets from Wikimedia Commons
for Phase 8 of «Барнаул: Смена окончена», transcodes & normalizes them via ffmpeg,
and installs them into assets/audio/sfx/ and assets/audio/music/.
"""

import json
import shutil
import subprocess
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
CREDITS_FILE = ROOT / "assets" / "audio" / "AUDIO_CREDITS.txt"

FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
UA = "BarnaulSmenaOkonchena/1.0 (https://commons.wikimedia.org; game audio asset downloader)"

SFX_SOURCES = [
    (
        "tram_ride_loop.wav",
        "File:Tatra RT6N1 Engine Sound.ogg",
        # Take a steady middle segment (8s) with smooth fade-in/out for looping
        ["-ss", "2", "-t", "8", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=35,loudnorm=I=-18:TP=-1.5,afade=t=in:st=0:d=0.18,afade=t=out:st=7.82:d=0.18",
         "-c:a", "pcm_s16le"],
    ),
    (
        "factory_horn.wav",
        "File:WWS Foghorn.ogg",
        ["-ss", "0", "-t", "4.2", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=40,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.08,afade=t=out:st=3.6:d=0.6",
         "-c:a", "pcm_s16le"],
    ),
    (
        "car_start.wav",
        "File:Starting a car and driving.ogg",
        ["-ss", "0", "-t", "3.0", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=35,loudnorm=I=-15:TP=-1.0,afade=t=in:st=0:d=0.05,afade=t=out:st=2.6:d=0.4",
         "-c:a", "pcm_s16le"],
    ),
]

MUSIC_SOURCES = [
    (
        "menu_theme.mp3",
        "File:WhiteWhyne - current (Phonk x Synthwave Instrumental, Dark & Atmospheric Beats).opus",
        75,
        -16,
    ),
    (
        "intro_theme.mp3",
        "File:Alex-Productions - Deep (Dark Ambient Background music).oga",
        75,
        -17,
    ),
    (
        "chase_theme.mp3",
        "File:Alexi Action - I Am a Robot (Dark Synthwave).ogg",
        75,
        -15,
    ),
    (
        "combat_theme.mp3",
        "File:Hyde – Untitled (Pendulum-inspired D&B rock-pop instrumental).opus",
        75,
        -15,
    ),
    (
        "finale_theme.mp3",
        "File:Terminus Void - Inception (Dystopian Cyberpunk Space Ambient Music similar to Blade Runner soundtrack music).opus",
        75,
        -15,
    ),
]


def resolve_commons_file(title: str) -> tuple[str, str]:
    """Returns (direct_url, license_short_name) from Wikimedia Commons API."""
    url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode({
        "action": "query",
        "titles": title,
        "prop": "imageinfo",
        "iiprop": "url|extmetadata",
        "format": "json",
    })
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    pages = data.get("query", {}).get("pages", {})
    for _pid, pinfo in pages.items():
        infos = pinfo.get("imageinfo", [])
        if infos:
            info = infos[0]
            file_url = info.get("url", "")
            meta = info.get("extmetadata", {})
            lic = meta.get("LicenseShortName", {}).get("value", "CC / Public Domain")
            return file_url, lic
    raise RuntimeError(f"Could not resolve Commons URL for {title}")


def download_file(url: str, dest: Path) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as resp, open(dest, "wb") as f:
        shutil.copyfileobj(resp, f)


def main() -> None:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    MUSIC_DIR.mkdir(parents=True, exist_ok=True)
    credits_lines = [
        "Audio Credits (Wikimedia Commons — CC / Public Domain)",
        "======================================================",
        "",
    ]

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)

        print("=== Downloading & Processing Phase 8 SFX ===")
        for out_name, wiki_title, ff_args in SFX_SOURCES:
            file_url, lic = resolve_commons_file(wiki_title)
            raw_path = tmp_dir / Path(urllib.parse.urlparse(file_url).path).name
            print(f"  [DL] {out_name} <- {wiki_title} ({lic})")
            download_file(file_url, raw_path)
            out_path = SFX_DIR / out_name
            cmd = [FFMPEG, "-y", "-loglevel", "error", "-i", str(raw_path)] + ff_args + [str(out_path)]
            subprocess.run(cmd, check=True)
            kb = out_path.stat().st_size // 1024
            print(f"  [OK] {out_path.relative_to(ROOT)} ({kb} KB)")
            credits_lines.append(f"- assets/audio/sfx/{out_name}: {wiki_title} ({lic}) — {file_url}")

        print("=== Downloading & Processing Phase 8 Music ===")
        for out_name, wiki_title, max_dur, lufs in MUSIC_SOURCES:
            file_url, lic = resolve_commons_file(wiki_title)
            raw_path = tmp_dir / Path(urllib.parse.urlparse(file_url).path).name
            print(f"  [DL] {out_name} <- {wiki_title} ({lic})")
            download_file(file_url, raw_path)
            out_path = MUSIC_DIR / out_name
            fade_out_st = max(5, max_dur - 2)
            cmd = [
                FFMPEG, "-y", "-loglevel", "error",
                "-i", str(raw_path),
                "-t", str(max_dur),
                "-ac", "2", "-ar", "44100",
                "-af", f"loudnorm=I={lufs}:TP=-1.0,afade=t=in:st=0:d=1.2,afade=t=out:st={fade_out_st}:d=2.0",
                "-c:a", "libmp3lame", "-b:a", "160k",
                str(out_path),
            ]
            subprocess.run(cmd, check=True)
            kb = out_path.stat().st_size // 1024
            print(f"  [OK] {out_path.relative_to(ROOT)} ({kb} KB)")
            credits_lines.append(f"- assets/audio/music/{out_name}: {wiki_title} ({lic}) — {file_url}")

    CREDITS_FILE.write_text("\n".join(credits_lines) + "\n", encoding="utf-8")
    print(f"=== Credits saved to {CREDITS_FILE.relative_to(ROOT)} ===")


if __name__ == "__main__":
    main()
