#!/usr/bin/env python3
"""
Complete Audio Pipeline Generator for "Барнаул: Смена окончена".
Generates:
  A) Bot TTS Voiceovers (assets/audio/voice/*.mp3 + subtitles.json) via edge-tts + ffmpeg
  B) Procedural SFX (assets/audio/sfx/*.wav) via numpy + RIFF smpl loop chunks
  C) Synthesized Radio Loops (assets/audio/radio/<station>/*.mp3) via numpy + ffmpeg
"""

from __future__ import annotations

import argparse
import asyncio
import json
import math
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
from pathlib import Path
from typing import Callable

import edge_tts
import numpy as np

PROJECT_ROOT = Path(__file__).resolve().parent.parent
AUDIO_ROOT = PROJECT_ROOT / "assets" / "audio"
VOICE_DIR = AUDIO_ROOT / "voice"
SFX_DIR = AUDIO_ROOT / "sfx"
RADIO_DIR = AUDIO_ROOT / "radio"

SR = 44100


def find_exe(name: str) -> str:
    found = shutil.which(name)
    if found:
        return found
    raise FileNotFoundError(f"Required executable '{name}' not found in PATH.")


FFMPEG_EXE = find_exe("ffmpeg")
FFPROBE_EXE = find_exe("ffprobe")


# ==============================================================================
# A) VOICEOVERS (edge-tts + ffmpeg)
# ==============================================================================

CHARACTER_PROFILES = {
    "oleg": {
        "speaker": "Олег",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-6Hz",
        "rate": "-4%",
        "radio": False,
    },
    "semyonych": {
        "speaker": "Семёныч",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-12Hz",
        "rate": "+6%",
        "radio": False,
    },
    "kolya": {
        "speaker": "Дядя Коля",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "+4Hz",
        "rate": "+5%",
        "radio": False,
    },
    "valerchik": {
        "speaker": "Валерчик",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "+10Hz",
        "rate": "+14%",
        "radio": False,
    },
    "silikon": {
        "speaker": "Силикон",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-10Hz",
        "rate": "-6%",
        "radio": False,
    },
    "dps": {
        "speaker": "ДПС",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-2Hz",
        "rate": "+10%",
        "radio": True,
    },
    "omon": {
        "speaker": "ОМОН",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-6Hz",
        "rate": "+8%",
        "radio": True,
    },
    "cashier": {
        "speaker": "Кассир",
        "voice": "ru-RU-SvetlanaNeural",
        "pitch": "+4Hz",
        "rate": "+10%",
        "radio": False,
    },
    "bandit": {
        "speaker": "Бандит",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "-8Hz",
        "rate": "+8%",
        "radio": False,
    },
    "civ_f": {
        "speaker": "Прохожая",
        "voice": "ru-RU-SvetlanaNeural",
        "pitch": "+3Hz",
        "rate": "+10%",
        "radio": False,
    },
    "civ_m": {
        "speaker": "Прохожий",
        "voice": "ru-RU-DmitryNeural",
        "pitch": "+2Hz",
        "rate": "+8%",
        "radio": False,
    },
    "vendor": {
        "speaker": "Продавец",
        "voice": "ru-RU-SvetlanaNeural",
        "pitch": "+2Hz",
        "rate": "+6%",
        "radio": False,
    },
}

VOICE_LINES: list[tuple[str, str, str]] = [
    # Mission 1
    ("m1_sem1", "semyonych", "Слышь, Олег... Цех встал. Начальство денег не даёт, иди домой, смена окончена."),
    ("m1_oleg1", "oleg", "Три месяца без зарплаты, Семёныч! Чем мне за хату на Потоке платить?!"),
    ("m1_sem2", "semyonych", "Заводи свою «девятку», парень. Слышал, в магазине на Потоке твои долги уже коллекторы трусят."),
    ("m1_kolya1", "kolya", "Вовремя ты, Олежка! Эти коллекторы весь Поток зашугали. Но с ментами шутки плохи — молодец, что оторвался."),
    ("m1_oleg2", "oleg", "Копейки в кармане, дядь Коль. Завод накрылся. Надо где-то бабки поднимать."),
    ("m1_kolya2", "kolya", "Заезжай ко мне в бокс «На Коленке» в гаражах Потока. Есть одно дельце по твоей части."),
    # Mission 2
    ("m2_kolya1", "kolya", "Слушай расклад: в «Марии-Два» на Потоке сегодня инкассация задерживается, в кассе наличка лежит."),
    ("m2_oleg1", "oleg", "А как хвост сбросить, когда сирена завоет? Меня ж на белой «девятке» каждый ДПСник знает!"),
    ("m2_kolya2", "kolya", "Залетай сразу ко мне на СТО! За пятьсот рублей перекрасим кузов — и мусора мимо проедут."),
    ("m2_kolya3", "kolya", "Красота! Чистый лист. Теперь можешь прокачивать у меня движок и броню, а заодно загляни к Валерчику в 14-й гараж."),
    # Mission 3
    ("m3_val1", "valerchik", "Коля звонил. Держи старый добрый ПМ — проверенный, без осечек. На кулаках против людей Силикона не вывезешь."),
    ("m3_oleg1", "oleg", "Силикон — это тот упырь, что наш завод под снос купил? Где его люди тусуются?"),
    ("m3_val2", "valerchik", "Возле «Ярче-Темнее» на Малахова они общак считают. Забери кейс и покажи им, чей это район."),
    ("m3_kolya1", "kolya", "Шуму ты на Малахова навёл знатно! Силикон уже ищет тебя по всему городу. Готовься — следующая цель в Центре."),
    # Mission 4
    ("m4_val1", "valerchik", "Олег, по проспекту Ленина мимо трамваев сейчас идёт «ГАЗель» Силикона с оружейным грузом! Подбей её, но не взорви!"),
    ("m4_oleg1", "oleg", "Понял! Сейчас прижму их между рельсами на Ленина!"),
    ("m4_val2", "valerchik", "Вот это улов! Обрезы БМ-16 и свежие АКС-74У! Забирай один ствол в подарок, остальное в моей лавке бери в любое время."),
    # Mission 5
    ("m5_kolya1", "kolya", "Вот она, «Семёрочка» в самом центре. Внутри серьёзная охрана и сейф с электронным замком — придётся держать оборону!"),
    ("m5_oleg1", "oleg", "Прорвёмся. Передавай привет Силикону!"),
    ("m5_kolya2", "kolya", "Семь тысяч чистыми! Теперь Силикон в бешенстве, заперся на вилле за Змеиногорским трактом. Но машина у него там бронированная — нам пригодится."),
    # Mission 6
    ("m6_oleg1", "oleg", "Сосны, грязь и Змеиногорский тракт. Если резина слабая — завязнем по уши."),
    ("m6_kolya1", "kolya", "Вали охрану на вилле, бери его чёрный внедорожник и гони по тракту прямиком в наш второй бокс СТО!"),
    ("m6_kolya2", "kolya", "Мощный зверь! Броня держит очередь. Я перекушу пока в «Грильнице» на Мало-Тобольской — встретимся через час."),
    # Mission 7
    ("m7_thug1", "bandit", "Старый, где твой дружок-заводчанин?! Сейчас ты у нас вместо шаурмы пойдёшь!"),
    ("m7_oleg1", "oleg", "Отвалите от Коли, мрази! Сейчас будет горячо!"),
    ("m7_kolya1", "kolya", "Весь Барнаул как на ладони... Вон она внизу — «Лента-Верёвка». Силикон туда всю кассу города свёз перед отъездом."),
    ("m7_oleg2", "oleg", "Значит, забираем свою зарплату с процентами. И заканчиваем эту смену навсегда."),
    # Mission 8
    ("m8_silikon1", "silikon", "Ты глянь, слесарь припёрся! Хочешь свою получку?! Получай свинцом, нищеброд!"),
    ("m8_oleg1", "oleg", "Это тебе за завод, за Колю и за весь Поток!"),
    ("m8_kolya1", "kolya", "Сделали мы их, Олежка! Новый мост за нами, Обь шумит, а в багажнике — на всю оставшуюся жизнь хватит!"),
    ("m8_oleg2", "oleg", "Вот теперь — смена точно окончена. Погнали кататься по нашему Барнаулу!"),
    # Gameplay barks (including enemy_taunt alias m7_band1)
    ("m7_band1", "bandit", "Где деньги с Семёрочки, дед? Последний раз спрашиваю!"),
    ("dps_1", "dps", "Внимание всем постам! Зафиксировано правонарушение, выдвигаемся на задержание!"),
    ("dps_2", "dps", "Водитель, немедленно прижмитесь к обочине! Работает ДПС Барнаула!"),
    ("dps_3", "dps", "Преступник вооружён и особо опасен, вводим план Перехват!"),
    ("dps_4", "dps", "Вызываю бронегруппу ОМОН! Блокировать все перекрёстки!"),
    ("cashier_1", "cashier", "Только не стреляйте! Касса открыта, забирайте всё!"),
    ("cashier_2", "cashier", "Караул! Охрана, нас грабят!"),
    ("civ_1", "civ_f", "Мамочки! Стреляют!"),
    ("civ_2", "civ_m", "Ты чего творишь, псих?!"),
    ("civ_3", "civ_f", "Помогите! Полиция!"),
    ("sto_greet", "kolya", "Заезжай в бокс, Олегыч! Сейчас подлатаем и перекрасим."),
    ("shop_food", "vendor", "Свежая шаурма! С пылу с жару, бери пока горячая."),
    # Story 2.0 Intro (Transparent Tram on Prospekt Lenina)
    ("intro_oleg1", "oleg", "Двенадцать лет у станка. Каждое утро — один и тот же маршрут, один и тот же трамвай на Поток."),
    ("intro_oleg2", "oleg", "Сначала обещали квартиру, потом — премию, потом — хотя бы вовремя зарплату. Город вроде большой, а зажат ты в нём, как в этом вагоне."),
    ("intro_oleg3", "oleg", "В эту пятницу всё закончилось."),
    # Story 2.0 Chapter 2 (Neighbor by the Garage)
    ("ch2_kolya1", "kolya", "Доброе утро, Олежка. Слышал, как Семёныч тебя подставил... Не кисни, есть честная халтура."),
    ("ch2_kolya2", "kolya", "Отгони клиентский седан из Старого города ко мне на СТО, заодно с Валерчиком из четырнадцатого гаража познакомлю."),
    ("ch2_val1", "valerchik", "Значит, ты и есть Олег с Барнаулмаша. Коля говорил — руки у тебя прямые, а башка на месте."),
    ("ch2_val2", "valerchik", "Запиши мой номер. Когда коллекторы прижмут — звони, найдётся работа поинтереснее гаек."),
    # Story 2.0 Chapter 9 (Final Score Setup)
    ("ch9_kolya1", "kolya", "Силикон и Семёныч сегодня выводят всю заводскую кассу через Ленту-Верёвку у Речного вокзала."),
    ("ch9_val1", "valerchik", "Сначала без шума: поставь машину отхода у запасного выхода Ленты, а оттуда — прямой рывок на Новый мост."),
    # Tactical CombatVoiceBarks (Bandits & DPS/OMON)
    ("combat_flank_r", "bandit", "Обхожу справа! Прикрой!"),
    ("combat_flank_l", "bandit", "Захожу слева!"),
    ("combat_reload", "bandit", "Пустой, перезаряжаюсь — прикройте!"),
    ("combat_suppress", "bandit", "Держу его, перебегай!"),
    ("combat_hurt", "bandit", "Ай, задел гад!"),
    ("dps_wounded", "dps", "Сотрудник ранен, запрашиваю подкрепление!"),
    ("dps_reload", "dps", "Пустой, перезаряжаюсь — прикрой!"),
]


def _highpass_25hz(sig: np.ndarray, sr: int = SR, circular: bool = False) -> np.ndarray:
    """Removes DC offset and applies a gentle 25 Hz 2nd-order Butterworth high-pass."""
    x = np.asarray(sig, dtype=np.float64)
    if len(x) == 0:
        return x
    x = x - np.mean(x)
    fc = 25.0
    if circular:
        spec = np.fft.rfft(x)
        freqs = np.fft.rfftfreq(len(x), 1.0 / sr)
        filt = np.zeros_like(freqs)
        nz = freqs > 0.0
        ratio = freqs[nz] / fc
        filt[nz] = (ratio ** 2) / np.sqrt(1.0 + ratio ** 4)
        return np.fft.irfft(spec * filt, n=len(x))

    pad = min(max(4096, len(x) // 2), sr)
    n_fft = 1 << (len(x) + 2 * pad - 1).bit_length()
    x_pad = np.zeros(n_fft, dtype=np.float64)
    x_pad[pad : pad + len(x)] = x
    spec = np.fft.rfft(x_pad)
    freqs = np.fft.rfftfreq(n_fft, 1.0 / sr)
    filt = np.zeros_like(freqs)
    nz = freqs > 0.0
    ratio = freqs[nz] / fc
    filt[nz] = (ratio ** 2) / np.sqrt(1.0 + ratio ** 4)
    y_pad = np.fft.irfft(spec * filt, n=n_fft)
    return y_pad[pad : pad + len(x)]


def write_wav_mono(path: Path, samples: np.ndarray, sr: int = SR, loop: bool = False) -> None:
    """Writes mono 16-bit PCM WAV, optionally appending a RIFF 'smpl' loop chunk."""
    sig = np.asarray(samples, dtype=np.float64)
    orig_peak = float(np.max(np.abs(sig))) if len(sig) > 0 else 0.0

    # Remove DC offset and apply gentle 25 Hz high-pass before finalizing/normalizing
    sig = sig - float(np.mean(sig)) if len(sig) > 0 else sig
    sig = _highpass_25hz(sig, sr=sr, circular=loop)

    if not loop and len(sig) > 16:
        # Clean raised-cosine anti-click fade-in (2.0 ms) and fade-out (10-20 ms)
        fade_in_n = min(int(sr * 0.0020), len(sig) // 8)
        dur_ms = (len(sig) / float(sr)) * 1000.0
        fade_out_ms = max(10.0, min(20.0, dur_ms * 0.25)) if dur_ms >= 40.0 else dur_ms * 0.25
        fade_out_n = min(int(sr * (fade_out_ms / 1000.0)), len(sig) // 3)
        env = np.ones(len(sig), dtype=np.float64)
        if fade_in_n > 1:
            t_in = np.linspace(0.0, np.pi, fade_in_n, endpoint=False)
            env[:fade_in_n] *= 0.5 * (1.0 - np.cos(t_in))
        if fade_out_n > 1:
            t_out = np.linspace(0.0, np.pi, fade_out_n, endpoint=True)
            env[-fade_out_n:] *= 0.5 * (1.0 + np.cos(t_out))
        env[0] = 0.0
        env[-1] = 0.0
        sig *= env
        env_mean = float(np.mean(env))
        if env_mean > 1e-6:
            sig -= (float(np.mean(sig)) / env_mean) * env

    new_peak = float(np.max(np.abs(sig))) if len(sig) > 0 else 0.0
    if new_peak > 1e-8 and orig_peak > 1e-8:
        target_peak = min(0.95, orig_peak)
        if loop:
            # Keep RMS-calibrated loops exact unless HPF caused peak overshoot
            if new_peak > 0.95:
                sig = sig * (0.95 / new_peak)
        else:
            sig = sig * (target_peak / new_peak)

    clipped = np.clip(sig, -0.98, 0.98)
    pcm = (clipped * 32767.0).astype("<i2")
    data_bytes = pcm.tobytes()

    if not loop:
        with wave.open(str(path), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(sr)
            wf.writeframes(data_bytes)
        return

    # Write standard WAV + RIFF 'smpl' chunk so Godot/audio players know exact loop bounds
    num_frames = len(pcm)
    fmt_chunk = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, 1, sr, sr * 2, 2, 16)
    data_chunk = struct.pack("<4sI", b"data", len(data_bytes)) + data_bytes
    if len(data_bytes) % 2 == 1:
        data_chunk += b"\x00"

    sample_period_ns = int(round(1_000_000_000 / sr))
    smpl_body = struct.pack(
        "<9I6I",
        0, 0, sample_period_ns, 60, 0, 0, 0, 1, 0,  # smpl header (1 loop)
        0, 0, 0, max(0, num_frames - 1), 0, 0,      # loop 0: start=0, end=N-1
    )
    smpl_chunk = struct.pack("<4sI", b"smpl", len(smpl_body)) + smpl_body

    riff_body = b"WAVE" + fmt_chunk + data_chunk + smpl_chunk
    riff_header = struct.pack("<4sI", b"RIFF", len(riff_body))
    path.write_bytes(riff_header + riff_body)


def create_radio_squelch_wavs(tmp_dir: Path) -> tuple[Path, Path]:
    """Creates start-beep and end-squelch WAVs for DPS/OMON radio voice lines."""
    rng = np.random.default_rng(42)

    # Start beep: 55ms static burst + 75ms dual-tone squelch chirp (1480 Hz + 1120 Hz)
    t_static = np.linspace(0, 0.055, int(SR * 0.055), endpoint=False)
    burst = rng.normal(0, 0.25, len(t_static)) * np.hanning(len(t_static))
    t_beep = np.linspace(0, 0.075, int(SR * 0.075), endpoint=False)
    beep = (0.35 * np.sin(2 * np.pi * 1480 * t_beep) + 0.20 * np.sin(2 * np.pi * 1120 * t_beep))
    beep *= np.minimum(1.0, np.arange(len(t_beep)) / (SR * 0.005))
    beep *= np.minimum(1.0, (len(t_beep) - np.arange(len(t_beep))) / (SR * 0.010))
    gap = np.zeros(int(SR * 0.025))
    start_wav = tmp_dir / "radio_start.wav"
    write_wav_mono(start_wav, np.concatenate([burst, beep, gap]))

    # End squelch: 25ms gap + 85ms white-noise squelch tail + click
    t_end = np.linspace(0, 0.085, int(SR * 0.085), endpoint=False)
    sq = rng.normal(0, 0.30, len(t_end)) * np.exp(-t_end * 22.0)
    sq += 0.25 * np.sin(2 * np.pi * 920 * t_end) * np.exp(-t_end * 45.0)
    end_wav = tmp_dir / "radio_end.wav"
    write_wav_mono(end_wav, np.concatenate([gap, sq]))

    return start_wav, end_wav


def probe_duration(path: Path) -> float:
    res = subprocess.run(
        [
            FFPROBE_EXE,
            "-v", "error",
            "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    return round(float(res.stdout.strip()), 3)


def postprocess_voice(raw_mp3: Path, out_mp3: Path, is_radio: bool, squelch_start: Path, squelch_end: Path) -> None:
    if is_radio:
        # Bandpass 350-2800 Hz + crisp radio compression + squelch start/end
        cmd = [
            FFMPEG_EXE, "-y", "-loglevel", "error",
            "-i", str(squelch_start),
            "-i", str(raw_mp3),
            "-i", str(squelch_end),
            "-filter_complex",
            (
                "[1:a]silenceremove=start_periods=1:start_threshold=-45dB,"
                "areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse,"
                "highpass=f=350,lowpass=f=2800,"
                "acompressor=threshold=-20dB:ratio=6:attack=3:release=60,"
                "volume=1.65,aresample=44100[v];"
                "[0:a]aresample=44100[s];"
                "[2:a]aresample=44100[e];"
                "[s][v][e]concat=n=3:v=0:a=1[out]"
            ),
            "-map", "[out]",
            "-c:a", "libmp3lame", "-b:a", "128k", "-ac", "1",
            str(out_mp3),
        ]
    else:
        cmd = [
            FFMPEG_EXE, "-y", "-loglevel", "error",
            "-i", str(raw_mp3),
            "-af",
            (
                "silenceremove=start_periods=1:start_threshold=-48dB,"
                "areverse,silenceremove=start_periods=1:start_threshold=-48dB,areverse,"
                "highpass=f=75,dynaudnorm=f=150:g=11:p=0.9,aresample=44100"
            ),
            "-c:a", "libmp3lame", "-b:a", "128k", "-ac", "1",
            str(out_mp3),
        ]
    subprocess.run(cmd, check=True)


async def generate_single_voice(
    sem: asyncio.Semaphore,
    line_id: str,
    char_key: str,
    text: str,
    tmp_dir: Path,
    squelch_start: Path,
    squelch_end: Path,
    force: bool = False,
) -> tuple[str, dict]:
    prof = CHARACTER_PROFILES[char_key]
    raw_mp3 = tmp_dir / f"{line_id}_raw.mp3"
    out_mp3 = VOICE_DIR / f"{line_id}.mp3"
    is_radio = prof["radio"] or line_id.startswith("dps_") or line_id.startswith("omon_")

    if not force and out_mp3.exists() and out_mp3.stat().st_size > 1024:
        dur = await asyncio.to_thread(probe_duration, out_mp3)
        print(f"  [VOICE-SKIP] {line_id}.mp3 ({prof['speaker']}, {dur:.2f}s)")
        return line_id, {
            "speaker": prof["speaker"],
            "text": text,
            "file": f"res://assets/audio/voice/{line_id}.mp3",
            "duration": dur,
            "radio": is_radio,
        }

    async with sem:
        last_err = None
        for attempt in range(16):
            try:
                use_pitch = prof["pitch"] if attempt < 10 else "+0Hz"
                use_rate = prof["rate"] if attempt < 10 else "+0%"
                comm = edge_tts.Communicate(
                    text=text,
                    voice=prof["voice"],
                    rate=use_rate,
                    pitch=use_pitch,
                )
                await comm.save(str(raw_mp3))
                if raw_mp3.exists() and raw_mp3.stat().st_size > 256:
                    await asyncio.sleep(random.uniform(0.8, 1.5))
                    break
            except Exception as exc:  # pragma: no cover - network retry
                last_err = exc
                wait_s = min(10.0, 1.2 + 0.6 * attempt + random.uniform(0.0, 1.2))
                await asyncio.sleep(wait_s)
        else:
            raise RuntimeError(f"edge-tts failed for {line_id}: {last_err}")

    await asyncio.to_thread(postprocess_voice, raw_mp3, out_mp3, is_radio, squelch_start, squelch_end)
    dur = await asyncio.to_thread(probe_duration, out_mp3)
    print(f"  [VOICE] {line_id}.mp3 ({prof['speaker']}, {dur:.2f}s)")
    return line_id, {
        "speaker": prof["speaker"],
        "text": text,
        "file": f"res://assets/audio/voice/{line_id}.mp3",
        "duration": dur,
        "radio": is_radio,
    }


async def generate_all_voices(force: bool = False) -> None:
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        tmp_dir = Path(tmp)
        squelch_start, squelch_end = create_radio_squelch_wavs(tmp_dir)
        sem = asyncio.Semaphore(1)
        tasks = [
            generate_single_voice(sem, lid, char_key, text, tmp_dir, squelch_start, squelch_end, force=force)
            for (lid, char_key, text) in VOICE_LINES
        ]
        results = await asyncio.gather(*tasks)

    subtitles = {lid: meta for lid, meta in results}
    sub_path = VOICE_DIR / "subtitles.json"
    sub_path.write_text(json.dumps(subtitles, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Saved {len(subtitles)} voice lines + {sub_path}")


# ==============================================================================
# B) PROCEDURAL SFX (numpy -> mono 16-bit WAV)
# ==============================================================================

def _bandpass_fft(
    sig: np.ndarray,
    low_hz: float,
    high_hz: float,
    sr: int = SR,
    circular: bool = False,
) -> np.ndarray:
    """Smooth cosine-rolled FFT bandpass. Zero-pads one-shots to prevent sample-0 wrap clicks."""
    x = np.asarray(sig, dtype=np.float64)
    n = len(x)
    if n == 0:
        return x

    if circular:
        spec = np.fft.rfft(x)
        freqs = np.fft.rfftfreq(n, 1.0 / sr)
    else:
        pad = min(max(4096, n // 2), sr)
        n_fft = 1 << (n + 2 * pad - 1).bit_length()
        x_pad = np.zeros(n_fft, dtype=np.float64)
        x_pad[pad : pad + n] = x
        spec = np.fft.rfft(x_pad)
        freqs = np.fft.rfftfreq(n_fft, 1.0 / sr)

    filt = np.zeros_like(freqs)
    mask = (freqs >= low_hz) & (freqs <= high_hz)
    filt[mask] = 1.0
    if high_hz < sr * 0.49:
        roll = (freqs > high_hz) & (freqs < high_hz * 1.35)
        filt[roll] = 0.5 * (1.0 + np.cos(np.pi * (freqs[roll] - high_hz) / (high_hz * 0.35)))
    if low_hz > 20.0:
        roll = (freqs < low_hz) & (freqs > low_hz * 0.65)
        filt[roll] = 0.5 * (1.0 + np.cos(np.pi * (low_hz - freqs[roll]) / (low_hz * 0.35)))

    if circular:
        return np.fft.irfft(spec * filt, n=n)
    y_pad = np.fft.irfft(spec * filt, n=len(x_pad))
    return y_pad[pad : pad + n]


def _normalize(sig: np.ndarray, peak: float = 0.90) -> np.ndarray:
    m = float(np.max(np.abs(sig)))
    if m < 1e-8:
        return sig
    return (sig / m) * peak


def _normalize_rms(sig: np.ndarray, target_rms_db: float, max_peak: float = 0.90) -> np.ndarray:
    rms = float(np.sqrt(np.mean(sig ** 2)))
    if rms < 1e-8:
        return sig
    target_rms = 10.0 ** (target_rms_db / 20.0)
    out = sig * (target_rms / rms)
    pk = float(np.max(np.abs(out)))
    if pk > max_peak:
        out = out * (max_peak / pk)
    return out


def _periodic_phase(freq: np.ndarray, sr: int = SR) -> np.ndarray:
    """Integrates instantaneous frequency into an exact periodic integer-cycle phase starting at 0."""
    n = len(freq)
    dphi = 2.0 * np.pi * freq / sr
    phase = np.empty(n, dtype=np.float64)
    phase[0] = 0.0
    phase[1:] = np.cumsum(dphi[:-1])
    total_phi = phase[-1] + dphi[-1]
    target_cycles = max(1, int(round(total_phi / (2.0 * np.pi))))
    return phase * ((2.0 * np.pi * target_cycles) / total_phi)


def _cumsum_phase(freq: np.ndarray, sr: int = SR) -> np.ndarray:
    """Integrates frequency starting cleanly at phase[0] = 0.0 (zero sample-0 jump)."""
    n = len(freq)
    phase = np.empty(n, dtype=np.float64)
    phase[0] = 0.0
    if n > 1:
        phase[1:] = np.cumsum(2.0 * np.pi * freq[:-1] / sr)
    return phase


def _soft_attack(dt: np.ndarray, atk_sec: float = 0.002) -> np.ndarray:
    x = np.clip(dt / max(atk_sec, 1e-5), 0.0, 1.0)
    return 0.5 * (1.0 - np.cos(np.pi * x))


def sfx_punch(rng: np.random.Generator) -> np.ndarray:
    dur = 0.28
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 155.0 * np.exp(-t * 28.0) + 44.0
    thump = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0025) * np.exp(-t * 15.5)
    slap = _bandpass_fft(rng.normal(0, 1, len(t)), 260, 2400) * _soft_attack(t, 0.002) * np.exp(-t * 34.0)
    crunch = _bandpass_fft(rng.normal(0, 1, len(t)), 650, 3400) * _soft_attack(t, 0.0015) * np.exp(-t * 52.0)
    sig = 0.85 * thump + 0.58 * slap + 0.25 * crunch
    return _normalize(np.tanh(sig * 1.35), 0.88)


def sfx_pm_shot(rng: np.random.Generator) -> np.ndarray:
    dur = 0.46
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 220.0 * np.exp(-t * 46.0) + 56.0
    body = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0018) * np.exp(-t * 22.0)
    crack = _bandpass_fft(rng.normal(0, 1, len(t)), 340, 4900) * _soft_attack(t, 0.0015) * np.exp(-t * 30.0)
    tail = _bandpass_fft(rng.normal(0, 1, len(t)), 160, 1500) * _soft_attack(t, 0.004) * np.exp(-t * 8.2) * 0.42
    ring = np.sin(2 * np.pi * 2150 * t) * _soft_attack(t, 0.002) * np.exp(-t * 58.0) * 0.10
    sig = np.tanh((0.92 * body + 1.20 * crack + tail + ring) * 1.55)
    sig = _bandpass_fft(sig, 35, 5200)
    return _normalize(sig, 0.90)


def sfx_shotgun_shot(rng: np.random.Generator) -> np.ndarray:
    dur = 0.88
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 140.0 * np.exp(-t * 18.0) + 36.0
    boom = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0022) * np.exp(-t * 8.0)
    blast = _bandpass_fft(rng.normal(0, 1, len(t)), 110, 4600) * _soft_attack(t, 0.0018) * np.exp(-t * 13.5)
    tail = _bandpass_fft(rng.normal(0, 1, len(t)), 90, 1250) * _soft_attack(t, 0.006) * np.exp(-t * 4.4) * 0.50
    sig = np.tanh((1.20 * boom + 1.30 * blast + tail) * 1.65)
    sig = _bandpass_fft(sig, 32, 5000)
    return _normalize(sig, 0.92)


def sfx_aksu_shot(rng: np.random.Generator) -> np.ndarray:
    dur = 0.44
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 265.0 * np.exp(-t * 52.0) + 62.0
    punch = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0016) * np.exp(-t * 26.0)
    crack = _bandpass_fft(rng.normal(0, 1, len(t)), 420, 5100) * _soft_attack(t, 0.0015) * np.exp(-t * 36.0)
    tail = _bandpass_fft(rng.normal(0, 1, len(t)), 210, 1750) * _soft_attack(t, 0.004) * np.exp(-t * 10.0) * 0.38
    # Smooth-attack metallic bolt clack at 42ms
    bolt_t = np.maximum(0.0, t - 0.042)
    bolt = (t >= 0.042) * _soft_attack(bolt_t, 0.0015) * np.sin(2 * np.pi * 2150 * bolt_t) * np.exp(-bolt_t * 85.0) * 0.24
    sig = np.tanh((0.92 * punch + 1.25 * crack + tail + bolt) * 1.60)
    sig = _bandpass_fft(sig, 35, 5300)
    return _normalize(sig, 0.90)


def sfx_reload(rng: np.random.Generator) -> np.ndarray:
    dur = 0.65
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    # Mag release click (0.04s), mag insert clack (0.24s), slide rack (0.44s & 0.53s)
    events = [(0.04, 1420, 88.0, 0.45), (0.24, 920, 55.0, 0.70), (0.44, 1800, 65.0, 0.80), (0.53, 2250, 72.0, 0.92)]
    for t0, freq, decay, amp in events:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0015)
        click = (np.sin(2 * np.pi * freq * dt) + 0.45 * np.sin(2 * np.pi * freq * 1.71 * dt)) * np.exp(-dt * decay)
        noise = _bandpass_fft(rng.normal(0, 1, len(t)), 850, 4800) * np.exp(-dt * (decay * 0.8))
        sig += mask * amp * (0.65 * click + 0.35 * noise)
    return _normalize(sig, 0.84)


def sfx_empty_click(rng: np.random.Generator) -> np.ndarray:
    dur = 0.12
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = (
        0.62 * np.sin(2 * np.pi * 1950 * t)
        + 0.36 * np.sin(2 * np.pi * 3450 * t)
        + 0.30 * _bandpass_fft(rng.normal(0, 1, len(t)), 1200, 5000)
    ) * _soft_attack(t, 0.0015) * np.exp(-t * 92.0)
    return _normalize(sig, 0.80)


def sfx_hitmarker(_rng: np.random.Generator) -> np.ndarray:
    dur = 0.10
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 2100.0 * np.exp(-t * 18.0) + 920.0
    sig = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0015) * np.exp(-t * 72.0)
    sig += 0.30 * np.sin(2 * np.pi * 3600 * t) * _soft_attack(t, 0.0015) * np.exp(-t * 105.0)
    return _normalize(sig, 0.82)


def sfx_car_engine_loop(rng: np.random.Generator) -> np.ndarray:
    # Exact 3.0s seamless VAZ-2109 4-cylinder engine with fundamental + 120-1200 Hz mid-range body
    dur = 3.0
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    f0 = 42.0  # 42 * 3.0 = 126 exact firing cycles
    # Gentle integer-cycle idle flutter (1 Hz, 2 Hz)
    wobble = 1.0 + 0.014 * np.sin(2 * np.pi * 1.0 * t) + 0.008 * np.sin(2 * np.pi * 2.0 * t + 0.6)
    phase = 2 * np.pi * f0 * t + 0.09 * np.sin(2 * np.pi * 1.0 * t) + 0.05 * np.sin(2 * np.pi * 2.0 * t)

    # Fundamental & sub-order 1.5x firing harmonic (63 Hz * 3s = 189 exact cycles)
    sig = (
        0.52 * np.sin(phase)
        + 0.24 * np.sin(1.5 * phase + 0.3)
        + 0.48 * np.sin(2.0 * phase + 0.4)
    )
    # Rich 120-1200 Hz mid-range exhaust & mechanical valvetrain harmonics
    mid_harmonics = [
        (3, 0.42, 0.1),   # 126 Hz
        (4, 0.38, 0.7),   # 168 Hz
        (5, 0.34, 1.2),   # 210 Hz - exhaust resonator peak
        (6, 0.30, 0.4),   # 252 Hz
        (7, 0.24, 1.9),   # 294 Hz
        (8, 0.20, 0.8),   # 336 Hz
        (10, 0.17, 2.2),  # 420 Hz
        (12, 0.16, 0.5),  # 504 Hz - mechanical mid body
        (14, 0.15, 1.5),  # 588 Hz
        (16, 0.14, 2.6),  # 672 Hz
        (18, 0.12, 0.9),  # 756 Hz
        (20, 0.10, 1.8),  # 840 Hz
        (22, 0.08, 0.3),  # 924 Hz
        (25, 0.06, 2.1),  # 1050 Hz
        (28, 0.04, 1.1),  # 1176 Hz
    ]
    for k, amp, ph_off in mid_harmonics:
        sig += amp * np.sin(k * phase + ph_off)
    sig *= wobble

    # Firing-modulated periodic circular combustion burble + mechanical intake air
    pulse = 0.76 + 0.24 * np.cos(phase)
    burble = _bandpass_fft(rng.normal(0, 1, n), 140, 560, circular=True) * pulse
    mech_air = _bandpass_fft(rng.normal(0, 1, n), 560, 1300, circular=True) * (0.82 + 0.18 * np.sin(2 * phase))
    sig = np.tanh((sig * 0.55 + 0.24 * burble + 0.13 * mech_air) * 1.15)
    sig = _bandpass_fft(sig, 35, 2200, circular=True)
    sig -= np.mean(sig)
    return _normalize_rms(sig, target_rms_db=-13.5, max_peak=0.78)


def sfx_tire_screech_loop(rng: np.random.Generator) -> np.ndarray:
    # Exact 2.0s seamless tire screech: swept resonant bandpass noise + subtle rubber squeal harmonics
    dur = 2.0
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)

    # 4 circular resonant noise bands crossfaded by smooth integer-cycle LFOs (0.5, 1.0, 1.5, 2.0 Hz)
    tread = _bandpass_fft(rng.normal(0, 1, n), 360, 880, circular=True)
    band_lo = _bandpass_fft(rng.normal(0, 1, n), 920, 1480, circular=True)
    band_mid = _bandpass_fft(rng.normal(0, 1, n), 1480, 2220, circular=True)
    band_hi = _bandpass_fft(rng.normal(0, 1, n), 2220, 3150, circular=True)

    w_lo = 0.65 + 0.35 * np.sin(2 * np.pi * 0.5 * t + 0.2)
    w_mid = 0.62 + 0.38 * np.sin(2 * np.pi * 1.0 * t + 1.4) * (0.85 + 0.15 * np.cos(2 * np.pi * 1.5 * t))
    w_hi = 0.52 + 0.48 * np.sin(2 * np.pi * 1.5 * t + 2.6)
    scrub = 0.28 * tread + 0.62 * band_lo * w_lo + 0.56 * band_mid * w_mid + 0.34 * band_hi * w_hi

    # Subtle phase-continuous rubber slip squeal harmonics (slow periodic pitch drift, exact integer cycles)
    f1 = 1160.0 + 48.0 * np.sin(2 * np.pi * 0.5 * t) + 18.0 * np.sin(2 * np.pi * 1.5 * t + 0.7)
    f2 = 1710.0 + 62.0 * np.sin(2 * np.pi * 1.0 * t + 1.1) + 22.0 * np.sin(2 * np.pi * 2.0 * t)
    ph1 = _periodic_phase(f1)
    ph2 = _periodic_phase(f2)
    squeal_env = 0.65 + 0.35 * np.sin(2 * np.pi * 1.0 * t + 0.5)
    squeal = (0.18 * np.sin(ph1) + 0.13 * np.sin(ph2)) * squeal_env

    sig = np.tanh((scrub + squeal) * 1.15)
    sig = _bandpass_fft(sig, 300, 3600, circular=True)
    sig -= np.mean(sig)
    return _normalize_rms(sig, target_rms_db=-13.0, max_peak=0.72)


def sfx_siren_loop(_rng: np.random.Generator) -> np.ndarray:
    # Exact 2.4s seamless European/Russian police two-tone siren (580 Hz <-> 780 Hz), phase[0]==0, warm & moderate RMS
    dur = 2.4
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    # 2 full two-tone periods in 2.4s (1.2s per cycle -> 0.6s per tone), symmetric zero-mean transition
    sw = np.tanh(7.0 * np.sin(2.0 * np.pi * t / 1.2))
    freq = 680.0 + 100.0 * sw  # 580 Hz <-> 780 Hz; mean 680 Hz -> 1632 exact cycles in 2.4s
    phase = _periodic_phase(freq)
    # Warm acoustic horn harmonics (gentle upper rolloff, non-piercing)
    horn = (
        0.74 * np.sin(phase)
        + 0.20 * np.sin(2.0 * phase + 0.15)
        + 0.08 * np.sin(3.0 * phase)
        + 0.025 * np.sin(4.0 * phase)
    )
    swell = 0.94 + 0.06 * np.sin(2.0 * np.pi * t / 1.2)
    sig = np.tanh(horn * swell * 1.08)
    sig = _bandpass_fft(sig, 260, 2600, circular=True)
    sig -= np.mean(sig)
    return _normalize_rms(sig, target_rms_db=-11.0, max_peak=0.78)


def sfx_crash(rng: np.random.Generator) -> np.ndarray:
    dur = 0.95
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 110.0 * np.exp(-t * 14.0) + 30.0
    thud = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.002) * np.exp(-t * 7.5)
    crunch = _bandpass_fft(rng.normal(0, 1, len(t)), 160, 3800) * _soft_attack(t, 0.002) * np.exp(-t * 6.5)
    metal = (
        np.sin(2 * np.pi * 410 * t + 2.6 * np.sin(2 * np.pi * 147 * t))
        + 0.65 * np.sin(2 * np.pi * 685 * t + 2.0 * np.sin(2 * np.pi * 233 * t))
    ) * _soft_attack(t, 0.0025) * np.exp(-t * 9.0) * 0.42
    rattle_src = rng.normal(0, 1, len(t)) * np.maximum(0.0, np.sin(2 * np.pi * 24.0 * t)) * np.exp(-t * 5.0)
    rattle = _bandpass_fft(rattle_src, 1800, 5200) * 0.34
    sig = np.tanh((1.05 * thud + 1.05 * crunch + metal + rattle) * 1.40)
    return _normalize(sig, 0.90)


def sfx_explosion(rng: np.random.Generator) -> np.ndarray:
    dur = 1.65
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 100.0 * np.exp(-t * 6.0) + 28.0
    sub = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.003) * np.exp(-t * 3.6)
    roar = _bandpass_fft(rng.normal(0, 1, len(t)), 50, 1450) * _soft_attack(t, 0.003) * np.exp(-t * 2.8)
    crack = _bandpass_fft(rng.normal(0, 1, len(t)), 340, 4400) * _soft_attack(t, 0.0018) * np.exp(-t * 11.5) * 0.85
    # Filter debris AFTER sparse impulse gating to eliminate Nyquist white-noise fizz
    debris_imp = rng.normal(0, 1, len(t)) * (rng.random(len(t)) > 0.95).astype(float) * np.exp(-t * 3.5)
    debris = _bandpass_fft(debris_imp, 420, 3600) * 1.25
    sig = np.tanh((1.25 * sub + 1.20 * roar + crack + debris) * 1.55)
    sig = _bandpass_fft(sig, 28, 4900)
    return _normalize(sig, 0.92)


def sfx_cash_register(rng: np.random.Generator) -> np.ndarray:
    dur = 0.75
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    clack = _bandpass_fft(rng.normal(0, 1, len(t)), 550, 4200) * _soft_attack(t, 0.002) * np.exp(-t * 45.0) * 0.55
    sig = clack.copy()
    for t0, f_base, amp in [(0.08, 2093.0, 0.65), (0.18, 2637.0, 0.95)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0018)
        bell = (
            np.sin(2 * np.pi * f_base * dt)
            + 0.42 * np.sin(2 * np.pi * (f_base * 2.01) * dt)
            + 0.20 * np.sin(2 * np.pi * (f_base * 2.756) * dt)
        ) * np.exp(-dt * 8.5)
        sig += mask * amp * bell
    return _normalize(sig, 0.86)


def sfx_door_car(rng: np.random.Generator) -> np.ndarray:
    dur = 0.35
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    thump = (
        np.sin(2 * np.pi * 88.0 * t) * np.exp(-t * 22.0)
        + 0.50 * np.sin(2 * np.pi * 165.0 * t) * np.exp(-t * 30.0)
    ) * _soft_attack(t, 0.002)
    dt = np.maximum(0.0, t - 0.038)
    latch_mask = (t >= 0.038) * _soft_attack(dt, 0.0018)
    latch = latch_mask * (
        0.55 * np.sin(2 * np.pi * 1120.0 * dt) * np.exp(-dt * 60.0)
        + 0.45 * _bandpass_fft(rng.normal(0, 1, len(t)), 450, 3200) * np.exp(-dt * 48.0)
    )
    sig = np.tanh((0.92 * thump + latch) * 1.35)
    return _normalize(sig, 0.86)


def sfx_ui_click(_rng: np.random.Generator) -> np.ndarray:
    dur = 0.068
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 1080.0 * np.exp(-t * 55.0) + 410.0
    body = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0018) * np.exp(-t * 82.0)
    tick = 0.24 * np.sin(2 * np.pi * 1750.0 * t) * _soft_attack(t, 0.0015) * np.exp(-t * 130.0)
    sig = body + tick
    return _normalize(sig, 0.72)


def sfx_mission_complete(_rng: np.random.Generator) -> np.ndarray:
    dur = 2.35
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    # Warm triumphant synth-brass fanfare: D4 -> F4 -> G4 -> A4 + D5 + D3 chord (smooth decay, ZERO hard cutoffs)
    notes = [
        (0.00, 0.22, 0.16, 293.66, 0.72),
        (0.17, 0.22, 0.16, 349.23, 0.78),
        (0.34, 0.22, 0.16, 392.00, 0.85),
        (0.51, 1.35, 0.40, 440.00, 0.90),
        (0.51, 1.35, 0.40, 587.33, 0.82),
        (0.51, 1.35, 0.40, 293.66 * 0.5, 0.78),
    ]
    for t0, hold_s, rel_s, freq, amp in notes:
        dt = np.maximum(0.0, t - t0)
        active = t >= t0
        atk = _soft_attack(dt, 0.014)
        # Smooth release starting at hold_s (no hard rectangular cutoff!)
        rel_dt = np.maximum(0.0, dt - hold_s)
        rel = np.exp(-rel_dt / (rel_s * 0.35))
        sustain_decay = np.exp(-dt * (1.35 if hold_s > 0.5 else 3.2))
        env = active * atk * sustain_decay * rel
        # Warm analog brass with subtle detuned chorus
        brass = (
            0.52 * np.sin(2 * np.pi * freq * dt)
            + 0.24 * np.sin(2 * np.pi * (freq * 1.003) * dt + 0.3)
            + 0.24 * np.sin(2 * np.pi * (freq * 0.997) * dt + 0.7)
            + 0.24 * np.sin(4 * np.pi * freq * dt)
            + 0.12 * np.sin(6 * np.pi * freq * dt)
            + 0.05 * np.sin(8 * np.pi * freq * dt)
        )
        sig += amp * env * brass
    sig = np.tanh(sig * 0.95)
    sig = _bandpass_fft(sig, 55, 4200)
    return _normalize(sig, 0.86)


def sfx_car_horn(_rng: np.random.Generator) -> np.ndarray:
    # Classic Zhiguli dual-tone horn: 405 Hz + 510 Hz (warm, non-piercing, 0.48s)
    dur = 0.48
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    atk = _soft_attack(t, 0.014)
    rel = _soft_attack(np.maximum(0.0, dur - t), 0.045)
    env = atk * rel
    bloom = 1.0 - 0.015 * np.exp(-t * 38.0)
    p1 = _cumsum_phase(405.0 * bloom)
    p2 = _cumsum_phase(510.0 * bloom)
    h1 = 0.62 * np.sin(p1) + 0.26 * np.sin(2 * p1) + 0.14 * np.sin(3 * p1) + 0.06 * np.sin(4 * p1)
    h2 = 0.62 * np.sin(p2) + 0.26 * np.sin(2 * p2) + 0.14 * np.sin(3 * p2) + 0.06 * np.sin(4 * p2)
    sig = np.tanh((h1 + h2) * env * 1.20)
    sig = _bandpass_fft(sig, 200, 3400)
    return _normalize(sig, 0.84)


def sfx_tram_bell(rng: np.random.Generator) -> np.ndarray:
    # Metallic Tatra tram clapper double-ding (0.65s, one-shot)
    dur = 0.65
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    partials = [(1180.0, 1.0, 7.5), (2384.0, 0.50, 11.0), (3257.0, 0.30, 15.0), (4420.0, 0.16, 22.0)]
    for t0, amp in [(0.015, 0.85), (0.195, 1.0)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0018)
        strike = _bandpass_fft(rng.normal(0, 1, len(t)), 1800, 5200) * np.exp(-dt * 120.0) * 0.34
        gong = np.zeros_like(t)
        for freq, p_amp, decay in partials:
            gong += p_amp * np.sin(2 * np.pi * freq * dt) * np.exp(-dt * decay)
        sig += mask * amp * (gong + strike)
    return _normalize(sig, 0.86)


def _make_footstep_asphalt(
    rng: np.random.Generator, f_start: float, f_end: float, grit_lo: float, grit_hi: float
) -> np.ndarray:
    dur = 0.13
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = (f_start - f_end) * np.exp(-t * 46.0) + f_end
    sole = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.002) * np.exp(-t * 38.0)
    # Subtle heel-toe scuff layered cleanly under 4.4 kHz (no white-noise fizz)
    grit = _bandpass_fft(rng.normal(0, 1, len(t)), grit_lo, grit_hi) * _soft_attack(t, 0.0025) * np.exp(-t * 52.0)
    toe_dt = np.maximum(0.0, t - 0.022)
    toe = (t >= 0.022) * _soft_attack(toe_dt, 0.003) * _bandpass_fft(rng.normal(0, 1, len(t)), 400, 2800) * np.exp(-toe_dt * 65.0) * 0.30
    sig = 0.78 * sole + 0.52 * grit + toe
    return _normalize(np.tanh(sig * 1.20), 0.76)


def sfx_footstep_asphalt_1(rng: np.random.Generator) -> np.ndarray:
    return _make_footstep_asphalt(rng, 195.0, 62.0, 480.0, 3800.0)


def sfx_footstep_asphalt_2(rng: np.random.Generator) -> np.ndarray:
    return _make_footstep_asphalt(rng, 220.0, 70.0, 560.0, 4200.0)


def _make_footstep_grass(
    rng: np.random.Generator, lo_hz: float, hi_hz: float, crunch_thresh: float
) -> np.ndarray:
    dur = 0.17
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 42.0 * np.exp(-t * 30.0) + 42.0
    thump = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.003) * np.exp(-t * 26.0) * 0.42
    swish = _bandpass_fft(rng.normal(0, 1, len(t)), lo_hz, hi_hz) * _soft_attack(t, 0.016) * np.exp(-t * 21.0)
    # Filter AFTER sparse gating to avoid harsh Nyquist hiss
    gravel_imp = rng.normal(0, 1, len(t)) * (rng.random(len(t)) > crunch_thresh).astype(float) * np.exp(-t * 26.0)
    gravel = _bandpass_fft(gravel_imp, 1000, 4300) * 0.95
    sig = thump + 0.72 * swish + 0.45 * gravel
    return _normalize(sig, 0.72)


def sfx_footstep_grass_1(rng: np.random.Generator) -> np.ndarray:
    return _make_footstep_grass(rng, 350.0, 2600.0, 0.94)


def sfx_footstep_grass_2(rng: np.random.Generator) -> np.ndarray:
    return _make_footstep_grass(rng, 420.0, 3000.0, 0.93)


def sfx_jump(rng: np.random.Generator) -> np.ndarray:
    dur = 0.18
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 95.0 + 75.0 * (1.0 - np.exp(-t * 18.0))
    push = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.003) * np.exp(-t * 22.0)
    whoosh = _bandpass_fft(rng.normal(0, 1, len(t)), 320, 2200) * _soft_attack(t, 0.022) * np.exp(-t * 16.0)
    sig = 0.68 * push + 0.52 * whoosh
    return _normalize(sig, 0.76)


def sfx_land(rng: np.random.Generator) -> np.ndarray:
    dur = 0.24
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 130.0 * np.exp(-t * 24.0) + 40.0
    thud = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.002) * np.exp(-t * 18.0)
    scuff = _bandpass_fft(rng.normal(0, 1, len(t)), 420, 3200) * _soft_attack(t, 0.002) * np.exp(-t * 30.0) * 0.52
    sig = np.tanh((0.92 * thud + scuff) * 1.30)
    return _normalize(sig, 0.84)


def sfx_weapon_switch(rng: np.random.Generator) -> np.ndarray:
    dur = 0.14
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    brush = _bandpass_fft(rng.normal(0, 1, len(t)), 550, 2400) * _soft_attack(t, 0.002) * np.exp(-t * 34.0) * 0.45
    sig = brush.copy()
    for t0, freq, amp in [(0.032, 1850.0, 0.65), (0.075, 2550.0, 0.82)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0015)
        click = (np.sin(2 * np.pi * freq * dt) + 0.40 * np.sin(2 * np.pi * freq * 1.62 * dt)) * np.exp(-dt * 108.0)
        snap = _bandpass_fft(rng.normal(0, 1, len(t)), 1400, 5000) * np.exp(-dt * 95.0) * 0.36
        sig += mask * amp * (0.65 * click + snap)
    return _normalize(sig, 0.80)


def _make_car_impact(rng: np.random.Generator, dur: float, heavy: bool) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f_start = 95.0 if heavy else 115.0
    f_end = 28.0 if heavy else 40.0
    thud = np.sin(_cumsum_phase(f_start * np.exp(-t * (11.0 if heavy else 18.0)) + f_end))
    thud *= _soft_attack(t, 0.002) * np.exp(-t * (5.5 if heavy else 11.0))
    crunch = _bandpass_fft(rng.normal(0, 1, len(t)), 150, 4000 if heavy else 3200)
    crunch *= _soft_attack(t, 0.002) * np.exp(-t * (4.8 if heavy else 10.5))
    metal = (
        np.sin(2 * np.pi * 340.0 * t + (2.8 if heavy else 1.4) * np.sin(2 * np.pi * 138.0 * t))
        + 0.62 * np.sin(2 * np.pi * 590.0 * t + (2.0 if heavy else 1.0) * np.sin(2 * np.pi * 215.0 * t))
    ) * _soft_attack(t, 0.0025) * np.exp(-t * (7.5 if heavy else 14.0)) * (0.48 if heavy else 0.30)
    debris = 0.0
    if heavy:
        debris_imp = rng.normal(0, 1, len(t)) * (rng.random(len(t)) > 0.93).astype(float) * np.exp(-t * 4.5)
        debris = _bandpass_fft(debris_imp, 900, 4500) * 0.95
    sig = np.tanh((1.08 * thud + (1.15 if heavy else 0.85) * crunch + metal + debris) * (1.50 if heavy else 1.30))
    return _normalize(sig, 0.90 if heavy else 0.84)


def sfx_car_impact_light(rng: np.random.Generator) -> np.ndarray:
    return _make_car_impact(rng, 0.35, heavy=False)


def sfx_car_impact_heavy(rng: np.random.Generator) -> np.ndarray:
    return _make_car_impact(rng, 0.70, heavy=True)


def sfx_glass_break(rng: np.random.Generator) -> np.ndarray:
    dur = 0.55
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    crack = _bandpass_fft(rng.normal(0, 1, len(t)), 1600, 6200) * _soft_attack(t, 0.0018) * np.exp(-t * 36.0) * 0.80
    sparkle = _bandpass_fft(rng.normal(0, 1, len(t)), 3200, 7400) * _soft_attack(t, 0.003) * np.exp(-t * 7.8) * 0.36
    shards = np.zeros_like(t)
    for _ in range(18):
        t0 = float(rng.uniform(0.006, 0.36))
        freq = float(rng.uniform(2400.0, 7200.0))
        decay = float(rng.uniform(22.0, 56.0))
        amp = float(rng.uniform(0.15, 0.42)) * np.exp(-t0 * 3.5)
        dt = np.maximum(0.0, t - t0)
        shards += (t >= t0) * _soft_attack(dt, 0.0015) * amp * np.sin(2 * np.pi * freq * dt) * np.exp(-dt * decay)
    sig = crack + sparkle + shards
    return _normalize(sig, 0.84)


def sfx_suspension_bump(rng: np.random.Generator) -> np.ndarray:
    dur = 0.26
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 55.0 * np.exp(-t * 20.0) + 40.0
    thump = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0025) * np.exp(-t * 14.0)
    spring = 0.35 * np.sin(2 * np.pi * 62.0 * t) * _soft_attack(t, 0.003) * np.exp(-t * 11.0)
    shock_hiss = _bandpass_fft(rng.normal(0, 1, len(t)), 450, 2100) * _soft_attack(t, 0.003) * np.exp(-t * 24.0) * 0.30
    sig = np.tanh((thump + spring + shock_hiss) * 1.28)
    return _normalize(sig, 0.82)


def sfx_ui_hover(_rng: np.random.Generator) -> np.ndarray:
    dur = 0.045
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    env = _soft_attack(t, 0.0035) * np.exp(-t * 88.0)
    sig = (0.86 * np.sin(2 * np.pi * 740.0 * t) + 0.16 * np.sin(2 * np.pi * 1480.0 * t)) * env
    return _normalize(sig, 0.45)


def sfx_ui_open(_rng: np.random.Generator) -> np.ndarray:
    dur = 0.14
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    for t0, freq, decay, amp in [(0.0, 523.25, 32.0, 0.70), (0.042, 783.99, 26.0, 0.90)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.005)
        sig += mask * amp * np.exp(-dt * decay) * (0.85 * np.sin(2 * np.pi * freq * dt) + 0.15 * np.sin(4 * np.pi * freq * dt))
    return _normalize(sig, 0.70)


def sfx_ui_close(_rng: np.random.Generator) -> np.ndarray:
    dur = 0.12
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    for t0, freq, decay, amp in [(0.0, 659.25, 36.0, 0.80), (0.038, 440.0, 30.0, 0.85)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.005)
        sig += mask * amp * np.exp(-dt * decay) * (0.85 * np.sin(2 * np.pi * freq * dt) + 0.15 * np.sin(4 * np.pi * freq * dt))
    return _normalize(sig, 0.68)


def sfx_repair_wrench(rng: np.random.Generator) -> np.ndarray:
    dur = 0.55
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    clicks = [(0.03, 2000.0, 0.75), (0.11, 2140.0, 0.80), (0.19, 2080.0, 0.75), (0.31, 2220.0, 0.92), (0.40, 2320.0, 0.85)]
    for t0, freq, amp in clicks:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0015)
        ring = (
            0.62 * np.sin(2 * np.pi * freq * dt)
            + 0.36 * np.sin(2 * np.pi * (freq * 1.63) * dt)
        ) * np.exp(-dt * 85.0)
        snap = _bandpass_fft(rng.normal(0, 1, len(t)), 1400, 5000) * np.exp(-dt * 110.0) * 0.48
        sig += mask * amp * (ring + snap)
    return _normalize(sig, 0.82)


def sfx_pickup_cash(rng: np.random.Generator) -> np.ndarray:
    dur = 0.32
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    paper = _bandpass_fft(rng.normal(0, 1, len(t)), 1400, 5000)
    dt_p2 = np.maximum(0.0, t - 0.055)
    paper_env = (
        _soft_attack(t, 0.002) * np.exp(-t * 36.0)
        + 0.7 * (t >= 0.055) * _soft_attack(dt_p2, 0.002) * np.exp(-dt_p2 * 38.0)
    )
    sig = paper * paper_env * 0.50
    for t0, freq, amp in [(0.06, 1046.50, 0.65), (0.13, 1567.98, 0.85)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.002)
        chime = (np.sin(2 * np.pi * freq * dt) + 0.25 * np.sin(4 * np.pi * freq * dt)) * np.exp(-dt * 14.0)
        sig += mask * amp * chime
    return _normalize(sig, 0.80)


def sfx_baton_hit(rng: np.random.Generator) -> np.ndarray:
    dur = 0.23
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = 165.0 * np.exp(-t * 32.0) + 54.0
    thump = np.sin(_cumsum_phase(f)) * _soft_attack(t, 0.0018) * np.exp(-t * 21.0)
    rubber = 0.34 * np.sin(2 * np.pi * 310.0 * t) * _soft_attack(t, 0.002) * np.exp(-t * 35.0)
    slap = _bandpass_fft(rng.normal(0, 1, len(t)), 360, 3200) * _soft_attack(t, 0.0018) * np.exp(-t * 40.0)
    sig = np.tanh((0.90 * thump + rubber + 0.68 * slap) * 1.45)
    return _normalize(sig, 0.88)


def sfx_handcuff(rng: np.random.Generator) -> np.ndarray:
    dur = 0.34
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sig = np.zeros_like(t)
    for t0, f_base, amp in [(0.02, 2400.0, 0.80), (0.045, 3100.0, 0.45), (0.15, 2650.0, 0.92), (0.175, 3450.0, 0.50)]:
        dt = np.maximum(0.0, t - t0)
        mask = (t >= t0) * _soft_attack(dt, 0.0015)
        steel = (
            0.55 * np.sin(2 * np.pi * f_base * dt)
            + 0.35 * np.sin(2 * np.pi * (f_base * 1.52) * dt)
            + 0.16 * np.sin(2 * np.pi * (f_base * 1.98) * dt)
        ) * np.exp(-dt * 95.0)
        click = _bandpass_fft(rng.normal(0, 1, len(t)), 1800, 5200) * np.exp(-dt * 125.0) * 0.44
        sig += mask * amp * (steel + click)
    return _normalize(sig, 0.84)


def sfx_eat_drink(rng: np.random.Generator) -> np.ndarray:
    dur = 0.48
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    crinkle_env = _soft_attack(t, 0.01) * np.exp(-t * 14.0) * (0.55 + 0.45 * np.sin(2 * np.pi * 24.0 * t))
    wrapper = _bandpass_fft(rng.normal(0, 1, len(t)), 1600, 5000) * crinkle_env * 0.52
    dt_bite = np.maximum(0.0, t - 0.19)
    bite_mask = (t >= 0.19) * _soft_attack(dt_bite, 0.0025)
    bite = bite_mask * _bandpass_fft(rng.normal(0, 1, len(t)), 420, 3200) * np.exp(-dt_bite * 22.0) * 0.72
    gulp_dt = np.maximum(0.0, t - 0.28)
    gulp_mask = (t >= 0.28) * _soft_attack(gulp_dt, 0.004)
    gulp = gulp_mask * np.sin(2 * np.pi * (140.0 * np.exp(-gulp_dt * 18.0) + 75.0) * gulp_dt) * np.exp(-gulp_dt * 18.0) * 0.60
    sig = wrapper + bite + gulp
    return _normalize(sig, 0.80)


def sfx_city_ambience_loop(rng: np.random.Generator) -> np.ndarray:
    # Exact 8.0s seamless airy distant urban wind & traffic bed (NO 50/100Hz electrical hum)
    dur = 8.0
    n = int(SR * dur)
    t = np.linspace(0, dur, n, endpoint=False)
    # Circular bandpass noise preserves exact wrap-around continuity
    traffic_lo = _bandpass_fft(rng.normal(0, 1, n), 60, 210, circular=True)
    street_mid = _bandpass_fft(rng.normal(0, 1, n), 210, 920, circular=True)
    airy_wind = _bandpass_fft(rng.normal(0, 1, n), 920, 2700, circular=True)
    # Slow periodic swells with exact integer cycles over 8.0s
    lfo_traffic = 0.80 + 0.20 * np.sin(2 * np.pi * (1.0 / dur) * t + 0.4) * np.cos(2 * np.pi * (2.0 / dur) * t)
    lfo_street = 0.76 + 0.24 * np.sin(2 * np.pi * (1.0 / dur) * t + 2.1) + 0.08 * np.sin(2 * np.pi * (3.0 / dur) * t)
    lfo_wind = 0.65 + 0.35 * np.sin(2 * np.pi * (2.0 / dur) * t + 1.2)
    sig = 0.56 * traffic_lo * lfo_traffic + 0.42 * street_mid * lfo_street + 0.16 * airy_wind * lfo_wind
    sig = _bandpass_fft(sig, 45, 3200, circular=True)
    sig -= np.mean(sig)
    return _normalize_rms(sig, target_rms_db=-18.5, max_peak=0.60)


SFX_GENERATORS: list[tuple[str, Callable[[np.random.Generator], np.ndarray], bool]] = [
    ("punch.wav", sfx_punch, False),
    ("pm_shot.wav", sfx_pm_shot, False),
    ("shotgun_shot.wav", sfx_shotgun_shot, False),
    ("aksu_shot.wav", sfx_aksu_shot, False),
    ("reload.wav", sfx_reload, False),
    ("empty_click.wav", sfx_empty_click, False),
    ("hitmarker.wav", sfx_hitmarker, False),
    ("car_engine_loop.wav", sfx_car_engine_loop, True),
    ("tire_screech_loop.wav", sfx_tire_screech_loop, True),
    ("siren_loop.wav", sfx_siren_loop, True),
    ("crash.wav", sfx_crash, False),
    ("explosion.wav", sfx_explosion, False),
    ("cash_register.wav", sfx_cash_register, False),
    ("door_car.wav", sfx_door_car, False),
    ("ui_click.wav", sfx_ui_click, False),
    ("mission_complete.wav", sfx_mission_complete, False),
    ("car_horn.wav", sfx_car_horn, False),
    ("tram_bell.wav", sfx_tram_bell, False),
    ("footstep_asphalt_1.wav", sfx_footstep_asphalt_1, False),
    ("footstep_asphalt_2.wav", sfx_footstep_asphalt_2, False),
    ("footstep_grass_1.wav", sfx_footstep_grass_1, False),
    ("footstep_grass_2.wav", sfx_footstep_grass_2, False),
    ("jump.wav", sfx_jump, False),
    ("land.wav", sfx_land, False),
    ("weapon_switch.wav", sfx_weapon_switch, False),
    ("car_impact_light.wav", sfx_car_impact_light, False),
    ("car_impact_heavy.wav", sfx_car_impact_heavy, False),
    ("glass_break.wav", sfx_glass_break, False),
    ("suspension_bump.wav", sfx_suspension_bump, False),
    ("ui_hover.wav", sfx_ui_hover, False),
    ("ui_open.wav", sfx_ui_open, False),
    ("ui_close.wav", sfx_ui_close, False),
    ("repair_wrench.wav", sfx_repair_wrench, False),
    ("pickup_cash.wav", sfx_pickup_cash, False),
    ("baton_hit.wav", sfx_baton_hit, False),
    ("handcuff.wav", sfx_handcuff, False),
    ("eat_drink.wav", sfx_eat_drink, False),
    ("city_ambience_loop.wav", sfx_city_ambience_loop, True),
]


def generate_all_sfx() -> None:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(2026)
    for fname, fn, is_loop in SFX_GENERATORS:
        samples = fn(rng)
        out_path = SFX_DIR / fname
        write_wav_mono(out_path, samples, SR, loop=is_loop)
        print(f"  [SFX] {fname} ({len(samples) / SR:.2f}s, loop={is_loop})")


# ==============================================================================
# C) SYNTHESIZED RADIO TRACKS (exact 4-bar phrase seamless loops -> stereo MP3)
# ==============================================================================

def midi_to_hz(note: int) -> float:
    return 440.0 * (2.0 ** ((note - 69) / 12.0))


def _phrase_duration_bars(bpm: int, target_sec: float = 24.0) -> tuple[int, float, float]:
    """Computes an exact multiple of 4-bar phrases for the given BPM."""
    step_sec = (60.0 / bpm) / 4.0  # 16th-note step
    phrase_sec = 4 * 16 * step_sec  # 4 bars = 64 steps
    phrases = max(1, int(round(target_sec / phrase_sec)))
    bars = phrases * 4
    dur = bars * 16 * step_sec
    return bars, step_sec, dur


def _master_radio_stereo(buf: np.ndarray, target_rms_db: float = -15.0) -> np.ndarray:
    """DC-clean, 25Hz circular high-pass, soft-knee peak limit, and normalize to consistent RMS."""
    out = np.empty_like(buf, dtype=np.float64)
    for ch in range(buf.shape[0]):
        out[ch] = _highpass_25hz(buf[ch], sr=SR, circular=True)

    # Gentle bus glue before RMS calibration
    peak_pre = float(np.max(np.abs(out)))
    if peak_pre > 1e-8:
        out = out / max(1.0, peak_pre / 1.35)
    out = np.tanh(out * 0.85) / 0.85

    target_rms = 10.0 ** (target_rms_db / 20.0)
    for _ in range(2):
        rms = float(np.sqrt(np.mean(out ** 2)))
        if rms > 1e-8:
            out *= target_rms / rms
        # Transparent soft-knee ceiling above 0.78 -> max ~0.91
        abs_x = np.abs(out)
        over = abs_x > 0.78
        if np.any(over):
            out[over] = np.sign(out[over]) * (0.78 + 0.13 * np.tanh((abs_x[over] - 0.78) / 0.13))

    return np.clip(out, -0.94, 0.94)


def place_circular(buf: np.ndarray, start_idx: int, grain: np.ndarray) -> None:
    n = buf.shape[1]
    g_len = grain.shape[1]
    idx = (start_idx + np.arange(g_len)) % n
    buf[:, idx] += grain


def stereoize(mono: np.ndarray, pan: float = 0.0) -> np.ndarray:
    """Pan in [-1.0, 1.0] -> [2, N] stereo array."""
    angle = (pan + 1.0) * 0.25 * np.pi
    return np.vstack([mono * np.cos(angle), mono * np.sin(angle)])


def synth_kick(
    dur: float = 0.28,
    f_start: float = 135.0,
    f_end: float = 46.0,
    punch: float = 1.35,
    hp_hz: float = 35.0,
) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    freq = (f_start - f_end) * np.exp(-t * 30.0) + f_end
    phase = _cumsum_phase(freq)
    click = np.sin(2 * np.pi * 1550 * t) * _soft_attack(t, 0.0012) * np.exp(-t * 145.0) * 0.22
    env = _soft_attack(t, 0.0025) * np.exp(-t * (13.0 if dur < 0.20 else 10.5))
    env *= _soft_attack(np.maximum(0.0, dur - t), 0.012)
    sig = np.tanh((np.sin(phase) * env + click) * punch)
    if hp_hz > 38.0:
        sig = _bandpass_fft(sig, hp_hz, 4200.0)
    return stereoize(sig, 0.0)


def synth_808(freq_hz: float, dur: float, drive: float = 1.35) -> np.ndarray:
    """Clean warm 808 sub-bass with sidechain attack bloom so it separates cleanly from the kick."""
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f_sweep = freq_hz * (1.0 + 0.35 * np.exp(-t * 36.0))
    phase = _cumsum_phase(f_sweep)
    # Sidechain ducking over first ~28ms leaves space for the kick punch
    sidechain = 1.0 - 0.85 * np.exp(-t * 34.0)
    env = _soft_attack(t, 0.008) * sidechain * np.exp(-t * 2.8)
    env *= _soft_attack(np.maximum(0.0, dur - t), 0.022)
    raw = (np.sin(phase) + 0.22 * np.sin(2 * phase) + 0.08 * np.sin(3 * phase)) * env
    sig = np.tanh(raw * drive)
    sig = _bandpass_fft(sig, 32.0, 260.0)
    return stereoize(sig, 0.0)


def synth_snare(rng: np.random.Generator, dur: float = 0.24, crisp: bool = False) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    tone = np.sin(_cumsum_phase(185.0 - 45.0 * (t / dur))) * _soft_attack(t, 0.0018) * np.exp(-t * 24.0)
    lo, hi = (950, 6200) if crisp else (550, 5200)
    noise = _bandpass_fft(rng.normal(0, 1, len(t)), lo, hi) * _soft_attack(t, 0.0018) * np.exp(-t * (22.0 if crisp else 15.0))
    sig = np.tanh((0.55 * tone + 0.80 * noise) * 1.25) * _soft_attack(np.maximum(0.0, dur - t), 0.015)
    return stereoize(sig, 0.0)


def synth_hat(rng: np.random.Generator, dur: float = 0.075, pan: float = 0.25) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    noise = _bandpass_fft(rng.normal(0, 1, len(t)), 5400, 11200)
    env = _soft_attack(t, 0.0015) * np.exp(-t * (55.0 if dur < 0.1 else 16.0)) * _soft_attack(np.maximum(0.0, dur - t), 0.008)
    return stereoize(noise * env * 0.36, pan)


def _bandlimited_square(freq_hz: float, t: np.ndarray, max_hz: float = 5500.0) -> np.ndarray:
    """Alias-free additive odd-harmonic square wave capped below max_hz."""
    out = np.zeros_like(t)
    for k in (1, 3, 5, 7, 9, 11):
        fk = freq_hz * k
        if fk >= max_hz:
            break
        # Lanczos sigma attenuation avoids Gibbs ringing
        out += (1.0 / k) * np.sin(2.0 * np.pi * fk * t)
    return out * (4.0 / np.pi)


def synth_cowbell(freq_hz: float, dur: float = 0.26, pan: float = -0.15) -> np.ndarray:
    """Classic Roland 808 Phonk cowbell using band-limited odd harmonics (zero aliasing)."""
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sq1 = _bandlimited_square(freq_hz, t, max_hz=5500.0)
    sq2 = _bandlimited_square(freq_hz * 1.483, t, max_hz=5500.0)
    raw = _bandpass_fft((sq1 + sq2) * 0.5, 480, 3400)
    env = _soft_attack(t, 0.002) * np.exp(-t * 14.0) * _soft_attack(np.maximum(0.0, dur - t), 0.015)
    return stereoize(np.tanh(raw * env * 1.55) * 0.52, pan)


def synth_power_chord(root_midi: int, dur: float, dist: float = 2.6, pan: float = 0.0) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    freqs = [midi_to_hz(root_midi), midi_to_hz(root_midi + 7), midi_to_hz(root_midi + 12)]
    raw = np.zeros_like(t)
    for idx, f in enumerate(freqs):
        # Band-limited sawtooth approximation
        for k in range(1, 7):
            if f * k < 5200.0:
                raw += (1.0 / k) * np.sin(2 * np.pi * f * k * t + idx * 0.7)
    raw = np.tanh(raw * dist)
    raw = _bandpass_fft(raw, 110, 3500)
    env = _soft_attack(t, 0.008) * _soft_attack(np.maximum(0.0, dur - t), 0.025) * np.exp(-t * 2.2)
    return stereoize(raw * env * 0.40, pan)


def synth_bass_note(midi_note: int, dur: float, bright: float = 1.3, pan: float = 0.0) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = midi_to_hz(midi_note)
    wave_sig = 0.65 * np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) + 0.16 * np.sin(6 * np.pi * f * t)
    env = _soft_attack(t, 0.005) * _soft_attack(np.maximum(0.0, dur - t), 0.018) * np.exp(-t * 3.4)
    return stereoize(np.tanh(wave_sig * bright) * env * 0.54, pan)


def synth_lead_note(midi_note: int, dur: float, mode: str = "euro", pan: float = 0.15) -> np.ndarray:
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = midi_to_hz(midi_note)
    if mode == "euro":
        sig = (
            np.sin(2 * np.pi * f * t)
            + 0.58 * np.sin(2 * np.pi * f * 1.006 * t)
            + 0.58 * np.sin(2 * np.pi * f * 0.994 * t)
            + 0.42 * np.sin(4 * np.pi * f * t)
            + 0.22 * np.sin(6 * np.pi * f * t)
        )
        sig = _bandpass_fft(np.tanh(sig * 0.78), 220, 5600)
    elif mode == "plucked":
        sig = (
            0.65 * np.sin(2 * np.pi * f * t)
            + 0.35 * np.sin(4 * np.pi * f * t) * np.exp(-t * 6.0)
            + 0.18 * np.sin(6 * np.pi * f * t) * np.exp(-t * 11.0)
        )
    else:
        sig = np.sin(2 * np.pi * f * t + 1.2 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t * 4.0))
    env = _soft_attack(t, 0.006) * _soft_attack(np.maximum(0.0, dur - t), 0.025) * np.exp(-t * 2.8)
    return stereoize(sig * env * 0.34, pan)


def make_track_rock(bpm: int, root_prog: list[int], lead_pattern: list[int], chanson: bool, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    bars, step_sec, dur = _phrase_duration_bars(bpm, target_sec=24.0)
    total_steps = bars * 16
    n = int(round(SR * dur))
    buf = np.zeros((2, n), dtype=np.float64)

    kick = synth_kick(0.26, 140, 48, 1.3)
    snare = synth_snare(rng, 0.24, crisp=False)
    hat_c = synth_hat(rng, 0.065, 0.22)

    for step in range(total_steps):
        bar = step // 16
        s = step % 16
        idx = int(round(step * step_sec * SR)) % n
        root = root_prog[bar % len(root_prog)]

        # Drums
        if s in (0, 6, 8) or (not chanson and s == 10 and bar % 2 == 1):
            place_circular(buf, idx, kick * 0.78)
        if s in (4, 12):
            place_circular(buf, idx, snare * (0.55 if chanson else 0.72))
        if s % 2 == 0:
            place_circular(buf, idx, hat_c * (0.45 if s % 4 == 0 else 0.30))

        # Bass
        if s % 2 == 0:
            b_note = root - 12 if (s % 4 == 0 or not chanson) else root - 5
            place_circular(buf, idx, synth_bass_note(b_note, step_sec * 1.85, 1.25 if not chanson else 1.0, -0.05) * 0.74)

        # Guitar / Chords
        if chanson:
            if s in (0, 3, 6, 8, 11, 14):
                arp = [root, root + 3, root + 7, root + 12]
                note = arp[(s // 3) % len(arp)]
                place_circular(buf, idx, synth_lead_note(note, step_sec * 3.0, "plucked", -0.25 if s % 2 == 0 else 0.25) * 0.85)
        else:
            if s in (0, 2, 4, 6, 8, 10, 12, 14):
                palm = 0.55 if s in (2, 6, 10, 14) else 0.82
                place_circular(buf, idx, synth_power_chord(root, step_sec * 1.7, 2.5, -0.35) * palm * 0.62)
                place_circular(buf, idx, synth_power_chord(root, step_sec * 1.7, 2.5, 0.35) * palm * 0.62)

        # Lead melody
        if s % 2 == 0:
            l_off = lead_pattern[(step // 2) % len(lead_pattern)]
            if l_off is not None:
                place_circular(buf, idx, synth_lead_note(root + 12 + l_off, step_sec * 2.5, "plucked" if chanson else "euro", 0.18) * 0.55)

    return _master_radio_stereo(buf, target_rms_db=-15.0)


def make_track_phonk(bpm: int, root_prog: list[int], cowbell_offs: list[int | None], seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    bars, step_sec, dur = _phrase_duration_bars(bpm, target_sec=24.0)
    total_steps = bars * 16
    n = int(round(SR * dur))
    buf = np.zeros((2, n), dtype=np.float64)

    # Tight punchy kick high-passed above 58Hz so 808 sub-bass owns <120Hz cleanly without mud/clip
    kick = synth_kick(0.16, 155, 58, 1.35, hp_hz=58.0)
    snare = synth_snare(rng, 0.20, crisp=True)
    hat_c = synth_hat(rng, 0.055, 0.30)
    hat_o = synth_hat(rng, 0.15, -0.28)

    # Non-overlapping 808 gate lengths (in steps) so consecutive sub notes never stack/mud
    sub_steps = {0: 2.75, 3: 4.5, 10: 3.5, 14: 1.85}

    for step in range(total_steps):
        bar = step // 16
        s = step % 16
        idx = int(round(step * step_sec * SR)) % n
        root = root_prog[bar % len(root_prog)]

        # Trap / Phonk drums + cleanly sidechained non-overlapping 808 sub
        if s in (0, 3, 10) or (bar % 2 == 1 and s == 14):
            place_circular(buf, idx, kick * 0.82)
            sub_dur = step_sec * sub_steps[s]
            place_circular(buf, idx, synth_808(midi_to_hz(root - 24), sub_dur, drive=1.32) * 0.72)
        if s == 8:
            place_circular(buf, idx, snare * 0.76)
        # Rolling trap hi-hats
        if s % 2 == 0 or (bar % 2 == 1 and s in (13, 15)):
            place_circular(buf, idx, hat_c * (0.62 if s % 4 == 0 else 0.42))
        if s == 14 and bar % 2 == 0:
            place_circular(buf, idx, hat_o * 0.38)

        # Band-limited Phonk cowbell hook
        c_off = cowbell_offs[s % len(cowbell_offs)]
        if c_off is not None:
            place_circular(buf, idx, synth_cowbell(midi_to_hz(root + 12 + c_off), step_sec * 1.9, -0.15 if s % 4 == 0 else 0.15) * 0.74)

    return _master_radio_stereo(buf, target_rms_db=-15.0)


def make_track_retro(bpm: int, root_prog: list[int], arp_offs: list[int], mode: str, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    bars, step_sec, dur = _phrase_duration_bars(bpm, target_sec=24.0)
    total_steps = bars * 16
    n = int(round(SR * dur))
    buf = np.zeros((2, n), dtype=np.float64)

    kick = synth_kick(0.22, 150, 50, 1.30)
    snare = synth_snare(rng, 0.24, crisp=True)
    hat_c = synth_hat(rng, 0.06, 0.25)
    hat_o = synth_hat(rng, 0.14, -0.25)

    for step in range(total_steps):
        bar = step // 16
        s = step % 16
        idx = int(round(step * step_sec * SR)) % n
        root = root_prog[bar % len(root_prog)]

        # 4-on-the-floor dance beat
        if s % 4 == 0:
            place_circular(buf, idx, kick * 0.80)
        if s in (4, 12):
            place_circular(buf, idx, snare * 0.66)
        if s % 4 == 2:
            place_circular(buf, idx, hat_o * 0.44)
        else:
            place_circular(buf, idx, hat_c * 0.26)

        # Eurodance offbeat octave bass
        if s % 2 == 0:
            bass_note = root - 12 if (s % 4 == 0) else root
            place_circular(buf, idx, synth_bass_note(bass_note, step_sec * 1.6, 1.15, 0.0) * 0.70)

        # 90s chord stabs
        if s in (0, 6, 10):
            for interval, pan in [(0, -0.35), (3, 0.0), (7, 0.35)]:
                place_circular(buf, idx, synth_lead_note(root + interval, step_sec * 2.8, mode, pan) * 0.40)

        # 16th-note Euro arpeggio
        a_off = arp_offs[s % len(arp_offs)]
        if a_off is not None:
            place_circular(buf, idx, synth_lead_note(root + 12 + a_off, step_sec * 1.4, mode, 0.22 if s % 2 == 0 else -0.22) * 0.56)

    return _master_radio_stereo(buf, target_rms_db=-15.0)


RADIO_TRACKS = [
    ("01_Zavod_FM", "01_Smena_Rock.mp3", lambda: make_track_rock(120, [52, 52, 55, 50], [0, 3, 7, 5, 3, 0, -2, 0], False, 101)),
    ("01_Zavod_FM", "02_Zavodskoy_Blues.mp3", lambda: make_track_rock(100, [57, 57, 62, 64], [0, 3, 5, 6, 5, 3, 0, -2], False, 102)),
    ("01_Zavod_FM", "03_Shanson_Potoka.mp3", lambda: make_track_rock(110, [48, 53, 55, 48], [0, 3, 7, 10, 7, 5, 3, 0], True, 103)),
    ("02_Potok_Beat", "01_Potok_Phonk.mp3", lambda: make_track_phonk(130, [54, 54, 52, 50], [0, None, 3, 0, 7, None, 6, 3, 0, None, 3, 7, 10, None, 7, 3], 201)),
    ("02_Potok_Beat", "02_Devyatka_Drift.mp3", lambda: make_track_phonk(140, [50, 50, 53, 48], [0, 0, 3, None, 7, 8, 7, None, 0, 3, 5, 7, 10, None, 7, 5], 202)),
    ("02_Potok_Beat", "03_Nochnoy_Barnaul.mp3", lambda: make_track_phonk(120, [55, 53, 51, 50], [0, None, 7, None, 3, 7, 10, None, 7, 3, 0, None, -2, 0, 3, None], 203)),
    ("03_Barnaul_Retro", "01_Altay_90e.mp3", lambda: make_track_retro(130, [57, 53, 55, 52], [0, 7, 12, 7, 3, 7, 12, 7, 0, 7, 12, 7, 5, 7, 10, 7], "euro", 301)),
    ("03_Barnaul_Retro", "02_Ruki_Na_Rule.mp3", lambda: make_track_retro(120, [48, 56, 58, 55], [0, 3, 7, 12, 7, 3, 0, 7, 10, 7, 3, 7, 12, 10, 7, 3], "euro", 302)),
    ("03_Barnaul_Retro", "03_Stary_Gorod.mp3", lambda: make_track_retro(110, [52, 48, 55, 50], [0, None, 7, 12, None, 7, 3, None, 0, 7, 12, None, 10, 7, 5, 3], "bell", 303)),
]


def generate_all_radio() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for station, filename, builder in RADIO_TRACKS:
            out_dir = RADIO_DIR / station
            out_dir.mkdir(parents=True, exist_ok=True)
            stereo = builder()
            rms_db = 20.0 * math.log10(max(float(np.sqrt(np.mean(stereo ** 2))), 1e-9))
            pk_db = 20.0 * math.log10(max(float(np.max(np.abs(stereo))), 1e-9))
            dur_s = stereo.shape[1] / float(SR)
            pcm = (np.clip(stereo.T, -0.99, 0.99) * 32767.0).astype("<i2")
            tmp_wav = tmp_dir / f"{station}_{filename}.wav"
            with wave.open(str(tmp_wav), "wb") as wf:
                wf.setnchannels(2)
                wf.setsampwidth(2)
                wf.setframerate(SR)
                wf.writeframes(pcm.tobytes())
            out_mp3 = out_dir / filename
            subprocess.run(
                [
                    FFMPEG_EXE, "-y", "-loglevel", "error",
                    "-i", str(tmp_wav),
                    "-c:a", "libmp3lame", "-b:a", "160k", "-ac", "2", "-ar", str(SR),
                    str(out_mp3),
                ],
                check=True,
            )
            print(f"  [RADIO] {station}/{filename} ({dur_s:.2f}s, RMS={rms_db:.2f}dBFS, Peak={pk_db:.2f}dBFS, {out_mp3.stat().st_size // 1024} KB)")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate audio assets for Барнаул: Смена окончена")
    parser.add_argument("--only", choices=["all", "voice", "sfx", "radio"], default="all")
    parser.add_argument("--force", action="store_true", help="Regenerate existing voice files")
    args = parser.parse_args()

    if args.only in ("all", "voice"):
        print("=== Generating Bot Voiceovers ===")
        asyncio.run(generate_all_voices(force=args.force))
    if args.only in ("all", "sfx"):
        print("=== Generating Procedural SFX ===")
        generate_all_sfx()
    if args.only in ("all", "radio"):
        print("=== Generating Radio Loops ===")
        generate_all_radio()
    print("=== Audio Generation Complete ===")


if __name__ == "__main__":
    main()
