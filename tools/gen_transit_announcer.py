#!/usr/bin/env python3
"""Generate Russian TTS stop announcements for all Barnaul trams, bus #55, and marshrutka #47."""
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

# (voice_id, speaker_label, tts_voice, text, is_cabin_echo)
ANNOUNCEMENTS = [
    # --- Трамвай №1 (Ленинский — расширенный до пр. Космонавтов) ---
    ("tram_stop_kosmonavtov", "ИНФОРМАТОР ТРАМВАЯ №1", "ru-RU-SvetlanaNeural",
     "Остановка — Проспект Космонавтов, Поток-Север. Осторожно, двери закрываются!", True),
    ("tram_stop_sukhova", "ИНФОРМАТОР ТРАМВАЯ №1", "ru-RU-SvetlanaNeural",
     "Остановка — Улица Петра Сухова. Следующая остановка — Площадь Октября.", True),
    # --- Трамвай №7 (Большое Кольцо Барнаула) ---
    ("tram_stop_barnaulmash", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Завод Барнаулмаш. Уважаемые пассажиры, не забывайте свои вещи!", True),
    ("tram_stop_malakhova", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Улица Малахова. Следующая остановка — Район Малахова.", True),
    ("tram_stop_yarche", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Район Малахова, Ярче. Осторожно, двери закрываются!", True),
    ("tram_stop_trakt", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Змеиногорский тракт. Выезд в ленточный бор.", True),
    ("tram_stop_grilnitsa", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Улица Мало-Тобольская, Старый город.", True),
    ("tram_stop_vostok", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Восточный проезд, Промзона. Следующая остановка — Поток.", True),
    ("tram_stop_sto", "ИНФОРМАТОР ТРАМВАЯ №7", "ru-RU-SvetlanaNeural",
     "Остановка — Гаражи Потока, СТО На Коленке. Осторожно, двери закрываются!", True),

    # --- Автобус №55 (Большой городской автобус) ---
    ("bus_stop_oleg", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Автобус номер пятьдесят пять. Остановка — Поток, улица Петра Сухова.", True),
    ("bus_stop_park", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Парк на Потоке. Следующая — Городская больница номер один.", True),
    ("bus_stop_hospital", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Городская больница номер один. Уступайте места старшим.", True),
    ("bus_stop_rechnoy", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Речной вокзал, набережная Оби.", True),
    ("bus_stop_lenta", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Гипермаркет Лента-Верёвка. Следующая — Центр, Семёрочка.", True),
    ("bus_stop_seven", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Центр, улица Анатолия. Осторожно, двери закрываются!", True),
    ("bus_stop_prirechnaya", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — Улица Приречная, Восточные кварталы.", True),
    ("bus_stop_sto", "ИНФОРМАТОР АВТОБУСА №55", "ru-RU-DmitryNeural",
     "Остановка — СТО На Коленке, Поток. Автобус следует по маршруту пятьдесят пять.", True),

    # --- Маршрутка №47 (ГАЗель Next) ---
    ("marsh_stop_malakhova", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "Малахова, выходим! За проезд передаём, не задерживаем!", False),
    ("marsh_stop_potok", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "Колледж сыроделия, Поток! Кто на выход — поближе к двери!", False),
    ("marsh_stop_oktyabrya", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "Площадь Октября, Дом под шпилем! Следующая — Промбаза Востока.", False),
    ("marsh_stop_prombaza", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "Промбаза Востока! Держитесь крепче, поехали дальше.", False),
    ("marsh_stop_prirechnaya", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "Приречная, Восточный! Кто до ЦУМа — садимся быстрее!", False),
    ("marsh_stop_tsum", "ВОДИТЕЛЬ МАРШРУТКИ №47", "ru-RU-DmitryNeural",
     "ЦУМ, центр! Дверью не хлопаем!", False),
]


async def gen_one(vid: str, tts_voice: str, text: str, echo: bool, tmp_dir: Path) -> None:
    out = VOICE_DIR / f"{vid}.mp3"
    if out.exists() and out.stat().st_size > 2000:
        print(f"  [SKIP] {out.name} already exists")
        return
    clean_text = text.replace("—", ",").replace("«", "").replace("»", "")
    raw = tmp_dir / f"{vid}_raw.mp3"
    ok = False
    for attempt in range(2):
        try:
            comm = edge_tts.Communicate(clean_text, voice=tts_voice)
            await asyncio.wait_for(comm.save(str(raw)), timeout=6.0)
            if raw.exists() and raw.stat().st_size > 1000:
                ok = True
                break
        except Exception as e:
            print(f"  [retry {vid} #{attempt+1}] {e}", flush=True)
            await asyncio.sleep(0.4)
    if not ok:
        # Fallback to Windows SAPI5 Russian voice via PowerShell
        wav_fb = tmp_dir / f"{vid}_sapi.wav"
        safe_txt = clean_text.replace("'", "''")
        ps = (
            "Add-Type -AssemblyName System.Speech; "
            "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
            "$ru = $s.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'ru*' } | Select-Object -First 1; "
            "if ($ru) { $s.SelectVoice($ru.VoiceInfo.Name) }; "
            f"$s.SetOutputToWaveFile('{wav_fb}'); $s.Speak('{safe_txt}'); $s.Dispose();"
        )
        subprocess.run(["powershell", "-NoProfile", "-Command", ps], check=True)
        raw = wav_fb
        print(f"  [SAPI fallback] {vid}")

    af = (
        "highpass=f=320,lowpass=f=3600,acompressor=threshold=-18dB:ratio=4,aecho=0.82:0.70:65:0.24,loudnorm=I=-15:TP=-1.0"
        if echo
        else "highpass=f=180,lowpass=f=5200,acompressor=threshold=-16dB:ratio=3,loudnorm=I=-14:TP=-1.0"
    )
    subprocess.run([
        FFMPEG, "-y", "-loglevel", "error", "-i", str(raw),
        "-af", af,
        "-c:a", "libmp3lame", "-b:a", "128k", "-ac", "1", "-ar", "44100",
        str(out),
    ], check=True)
    print(f"  [OK] {out.name} ({out.stat().st_size // 1024} KB)")


async def main() -> None:
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    subs = json.loads(SUBS_PATH.read_text(encoding="utf-8")) if SUBS_PATH.exists() else {}
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for (vid, spk, vname, text, echo) in ANNOUNCEMENTS:
            await gen_one(vid, vname, text, echo, tmp_dir)
            subs[vid] = {"speaker": spk, "text": text, "duration": 4.2}
            await asyncio.sleep(0.35)
    SUBS_PATH.write_text(json.dumps(subs, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"=== All transit announcements done, subtitles total={len(subs)} ===")


if __name__ == "__main__":
    asyncio.run(main())
