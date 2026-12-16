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

ANNOUNCEMENTS = [
    ("tram_stop_stary", "Остановка — Старый город. Осторожно, двери закрываются!"),
    ("tram_stop_tsum", "Остановка — ЦУМ. Следующая остановка — Площадь Октября."),
    ("tram_stop_oktyabrya", "Остановка — Площадь Октября. Осторожно, двери закрываются!"),
    ("tram_stop_lenina", "Остановка — Проспект Ленина. Следующая остановка — Речной вокзал."),
    ("tram_stop_rechnoy", "Остановка — Речной вокзал. Трамвай следует по проспекту Ленина."),
]


async def gen_one(vid: str, text: str, tmp_dir: Path) -> None:
    raw = tmp_dir / f"{vid}_raw.mp3"
    ok = False
    for attempt in range(4):
        try:
            comm = edge_tts.Communicate(text, voice="ru-RU-SvetlanaNeural")
            await comm.save(str(raw))
            if raw.exists() and raw.stat().st_size > 1000:
                ok = True
                break
        except Exception as e:
            print(f"  [retry {vid} #{attempt+1}] {e}")
            await asyncio.sleep(1.2)
    if not ok:
        raise RuntimeError(f"Failed TTS for {vid}")
    out = VOICE_DIR / f"{vid}.mp3"
    # Мягкий салонный динамик трамвая с лёгким эхом вагона
    subprocess.run([
        FFMPEG, "-y", "-loglevel", "error", "-i", str(raw),
        "-af", "highpass=f=320,lowpass=f=3500,acompressor=threshold=-18dB:ratio=4,aecho=0.82:0.72:75:0.28,loudnorm=I=-15:TP=-1.0",
        "-c:a", "libmp3lame", "-b:a", "128k", "-ac", "1", "-ar", "44100",
        str(out),
    ], check=True)
    print(f"  [OK] {out.name} ({out.stat().st_size // 1024} KB)")


async def main() -> None:
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    subs = json.loads(SUBS_PATH.read_text(encoding="utf-8")) if SUBS_PATH.exists() else {}
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for vid, text in ANNOUNCEMENTS:
            await gen_one(vid, text, tmp_dir)
            subs[vid] = {"speaker": "ИНФОРМАТОР ТРАМВАЯ", "text": text, "duration": 4.2}
    SUBS_PATH.write_text(json.dumps(subs, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"=== Tram announcements done, subtitles total={len(subs)} ===")


if __name__ == "__main__":
    asyncio.run(main())
