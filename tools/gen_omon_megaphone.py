#!/usr/bin/env python3
import asyncio
import json
import shutil
import subprocess
import tempfile
from pathlib import Path
import edge_tts

ROOT = Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "assets" / "audio" / "voice"
SUBS_PATH = VOICE_DIR / "subtitles.json"
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"

TEXT = "Внимание! Здание окружено! Работает ОМОН! Бросить оружие и выходить с поднятыми руками!"


async def main() -> None:
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "raw.mp3"
        ok = False
        for attempt in range(4):
            try:
                comm = edge_tts.Communicate(TEXT, voice="ru-RU-DmitryNeural")
                await comm.save(str(raw))
                if raw.exists() and raw.stat().st_size > 1000:
                    ok = True
                    break
            except Exception as e:
                print(f"  [retry {attempt+1}] {e}")
                await asyncio.sleep(1.5)
        if not ok:
            raise RuntimeError("edge-tts failed after retries")
        out = VOICE_DIR / "omon_megaphone_lenta.mp3"
        # Мегафонный громкоговоритель с лёгким хрипом и уличным эхом по парковке!
        subprocess.run([
            FFMPEG, "-y", "-loglevel", "error", "-i", str(raw),
            "-af", "asetrate=44100*0.95,aresample=44100,highpass=f=420,lowpass=f=2850,acompressor=threshold=-16dB:ratio=6,acrusher=bits=9:mix=0.22,aecho=0.88:0.78:155|330:0.46|0.24,loudnorm=I=-11:TP=-0.5",
            "-c:a", "libmp3lame", "-b:a", "128k", "-ac", "1", "-ar", "44100",
            str(out),
        ], check=True)
        print(f"MEGAPHONE VOICE SAVED: {out} ({out.stat().st_size // 1024} KB)")

    subs = json.loads(SUBS_PATH.read_text(encoding="utf-8")) if SUBS_PATH.exists() else {}
    subs["omon_megaphone_lenta"] = {"speaker": "ОМОН (МЕГАФОН)", "text": TEXT, "duration": 6.0}
    SUBS_PATH.write_text(json.dumps(subs, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"subtitles.json updated, total={len(subs)}")


if __name__ == "__main__":
    asyncio.run(main())
