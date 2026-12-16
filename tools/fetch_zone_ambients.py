#!/usr/bin/env python3
"""
Downloads 5 calm, high-quality zone/weather ambient loops from Wikimedia Commons
(CC / Public Domain), masters them via ffmpeg into assets/audio/sfx/, and updates AUDIO_CREDITS.txt.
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
CREDITS_FILE = ROOT / "assets" / "audio" / "AUDIO_CREDITS.txt"
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
UA = "BarnaulSmenaOkonchena/1.0 (https://commons.wikimedia.org; ambient downloader)"

SOURCES = [
    (
        "ambience_river_ob.wav",
        "File:433589 jackthemurray stream-river-water-up-close.wav",
        ["-ss", "2", "-t", "14", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=80,lowpass=f=4200,loudnorm=I=-24:TP=-2.5,afade=t=in:st=0:d=0.8,afade=t=out:st=13.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_industrial_hum.wav",
        "File:WWS 8220Kessel8221sharpeningmachine.ogg",
        ["-ss", "2", "-t", "14", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=45,lowpass=f=1400,loudnorm=I=-24:TP=-2.5,afade=t=in:st=0:d=0.8,afade=t=out:st=13.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_rain_heavy.wav",
        "File:Rain in Rome 25.ogg",
        ["-ss", "2", "-t", "14", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=70,lowpass=f=4800,loudnorm=I=-21:TP=-2.0,afade=t=in:st=0:d=0.8,afade=t=out:st=13.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_park_wind.wav",
        "File:Bourne woods Birdsong and rain 2020-06-17 0742.mp3",
        ["-ss", "5", "-t", "15", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=120,lowpass=f=4000,loudnorm=I=-25:TP=-2.5,afade=t=in:st=0:d=0.8,afade=t=out:st=14.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_city_day.wav",
        "File:Rain in Rome 27.ogg",
        ["-ss", "3", "-t", "14", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=60,lowpass=f=2200,loudnorm=I=-24:TP=-2.5,afade=t=in:st=0:d=0.8,afade=t=out:st=13.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
]


def resolve_commons(title: str) -> tuple[str, str]:
    url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode({
        "action": "query", "titles": title, "prop": "imageinfo",
        "iiprop": "url|extmetadata", "format": "json",
    })
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    for _pid, pinfo in data.get("query", {}).get("pages", {}).items():
        infos = pinfo.get("imageinfo", [])
        if infos:
            info = infos[0]
            lic = info.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "CC / PD")
            return info.get("url", ""), lic
    raise RuntimeError(f"Missing Commons URL for {title}")


def main() -> None:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    credits = []
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for out_name, wiki_title, ff_args in SOURCES:
            url, lic = resolve_commons(wiki_title)
            raw = tmp_dir / f"{out_name}.raw"
            print(f"  [DL] {out_name} <- {wiki_title} ({lic})")
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as resp, open(raw, "wb") as f:
                shutil.copyfileobj(resp, f)
            out_path = SFX_DIR / out_name
            subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", str(raw)] + ff_args + [str(out_path)], check=True)
            print(f"  [OK] {out_name} ({out_path.stat().st_size // 1024} KB)")
            credits.append(f"- assets/audio/sfx/{out_name}: {wiki_title} ({lic}) — {url}")

    existing = CREDITS_FILE.read_text(encoding="utf-8") if CREDITS_FILE.exists() else ""
    new_lines = [l for l in credits if l not in existing]
    if new_lines:
        with open(CREDITS_FILE, "a", encoding="utf-8") as f:
            f.write("\n" + "\n".join(new_lines) + "\n")
    print("=== Zone Ambients Complete ===")


if __name__ == "__main__":
    main()
