#!/usr/bin/env python3
"""
Downloads extra ambient nature/city loops, GTA-style bass Wasted boom,
and mission start/step SFX from Wikimedia Commons (CC / Public Domain),
processes them via ffmpeg into assets/audio/sfx/, and appends to AUDIO_CREDITS.txt.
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
UA = "BarnaulSmenaOkonchena/1.0 (https://commons.wikimedia.org; game audio downloader)"

SOURCES = [
    (
        "ambience_birds_park.wav",
        "File:Early morning Birdsong Leersum.wav",
        ["-ss", "4", "-t", "16", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=180,lowpass=f=4800,loudnorm=I=-25:TP=-2.5,afade=t=in:st=0:d=0.8,afade=t=out:st=15.2:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_night_crickets.wav",
        "File:Field cricket unedited.ogg",
        ["-ss", "0", "-t", "10", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=220,loudnorm=I=-23:TP=-2.0,afade=t=in:st=0:d=0.5,afade=t=out:st=9.5:d=0.5",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_wind_storm.wav",
        "File:Howling wind.ogg",
        ["-ss", "1", "-t", "12", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=45,lowpass=f=2400,loudnorm=I=-20:TP=-2.0,afade=t=in:st=0:d=0.6,afade=t=out:st=11.4:d=0.6",
         "-c:a", "pcm_s16le"],
    ),
    (
        "ambience_traffic_distant.wav",
        "File:WWS TheStationTunnelOfTheTampereStation.ogg",
        ["-ss", "2", "-t", "12", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=50,lowpass=f=1800,loudnorm=I=-22:TP=-2.0,afade=t=in:st=0:d=0.6,afade=t=out:st=11.4:d=0.6",
         "-c:a", "pcm_s16le"],
    ),
    (
        "wasted_boom.wav",
        "File:Gong or bell vibrant.ogg",
        # Deep pitched-down GTA-style cinematic bass impact + dark resonant tail
        ["-ss", "0", "-t", "3.4", "-ac", "1", "-ar", "44100",
         "-af", "asetrate=44100*0.42,aresample=44100,lowpass=f=260,bass=g=14:f=62:w=0.8,aecho=0.8:0.75:90:0.45,loudnorm=I=-11:TP=-0.5,afade=t=in:st=0:d=0.03,afade=t=out:st=2.6:d=0.8",
         "-c:a", "pcm_s16le"],
    ),
    (
        "mission_start.wav",
        "File:Gong or bell vibrant.ogg",
        ["-ss", "0", "-t", "1.9", "-ac", "1", "-ar", "44100",
         "-af", "asetrate=44100*0.75,aresample=44100,lowpass=f=3200,bass=g=6:f=95,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.02,afade=t=out:st=1.2:d=0.7",
         "-c:a", "pcm_s16le"],
    ),
    (
        "mission_step.wav",
        "File:Melody chime of Funabashi city at 1630.opus",
        ["-ss", "0", "-t", "1.15", "-ac", "1", "-ar", "44100",
         "-af", "highpass=f=160,loudnorm=I=-15:TP=-1.0,afade=t=in:st=0:d=0.02,afade=t=out:st=0.8:d=0.35",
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
    extra_credits = []
    cache: dict[str, Path] = {}
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for out_name, wiki_title, ff_args in SOURCES:
            file_url, lic = resolve_commons(wiki_title)
            if wiki_title not in cache:
                raw_path = tmp_dir / f"{len(cache)}_{Path(urllib.parse.urlparse(file_url).path).name}"
                print(f"  [DL] {wiki_title} ({lic})")
                req = urllib.request.Request(file_url, headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=60) as resp, open(raw_path, "wb") as f:
                    shutil.copyfileobj(resp, f)
                cache[wiki_title] = raw_path
            out_path = SFX_DIR / out_name
            cmd = [FFMPEG, "-y", "-loglevel", "error", "-i", str(cache[wiki_title])] + ff_args + [str(out_path)]
            subprocess.run(cmd, check=True)
            print(f"  [OK] {out_path.relative_to(ROOT)} ({out_path.stat().st_size // 1024} KB)")
            extra_credits.append(f"- assets/audio/sfx/{out_name}: {wiki_title} ({lic}) — {file_url}")

    existing = CREDITS_FILE.read_text(encoding="utf-8") if CREDITS_FILE.exists() else ""
    new_lines = [l for l in extra_credits if l not in existing]
    if new_lines:
        with open(CREDITS_FILE, "a", encoding="utf-8") as f:
            f.write("\n" + "\n".join(new_lines) + "\n")
    print("=== Extra Ambience & SFX Complete ===")


if __name__ == "__main__":
    main()
