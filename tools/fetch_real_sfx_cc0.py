#!/usr/bin/env python3
"""
Скачивает реальные звуковые эффекты и эмбиенты с открытыми лицензиями (CC0 / Public Domain / CC BY)
с Wikimedia Commons API, проверяет каждый файл через ffprobe (исключая битые файлы и HTML-заглушки),
нормализует через ffmpeg (короткие SFX/UI -> 44100 Hz 16-bit mono .wav; длинные эмбиенты и лупы -> .ogg Vorbis)
и формирует AUDIO_CREDITS.md в корне проекта.

СТРОГО: никакого синтеза или генерации звуков кодом!
"""

import json
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
CREDITS_MD = ROOT / "AUDIO_CREDITS.md"
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
FFPROBE = shutil.which("ffprobe") or "ffprobe"
UA = "BarnaulSmenaOkonchena/2.0 (https://commons.wikimedia.org; real CC0/PD audio downloader)"

# (output_filename, wiki_title, ffmpeg_args, description)
OGG_LOOPS = [
    ("city_ambience_loop.ogg", "File:Sunday in the city street noise1.ogg",
     ["-ss", "2", "-t", "18", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=45,lowpass=f=5500,loudnorm=I=-23:TP=-2.0,afade=t=in:st=0:d=1.0,afade=t=out:st=17.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Уличный фон города (отдалённый трафик)"),
    ("ambience_city_day.ogg", "File:Sunday in the city street noise3.ogg",
     ["-ss", "2", "-t", "18", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=50,lowpass=f=5200,loudnorm=I=-24:TP=-2.0,afade=t=in:st=0:d=1.0,afade=t=out:st=17.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Дневной городской фон"),
    ("ambience_traffic_distant.ogg", "File:WWS TheStationTunnelOfTheTampereStation.ogg",
     ["-ss", "2", "-t", "14", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=45,lowpass=f=2200,loudnorm=I=-23:TP=-2.0,afade=t=in:st=0:d=0.9,afade=t=out:st=13.1:d=0.9",
      "-c:a", "libvorbis", "-q:a", "5"], "Отдалённый трафик / гул магистрали"),
    ("ambience_industrial_hum.ogg", "File:WWS 8220Kessel8221sharpeningmachine.ogg",
     ["-ss", "2", "-t", "14", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=40,lowpass=f=1600,loudnorm=I=-23:TP=-2.0,afade=t=in:st=0:d=0.9,afade=t=out:st=13.1:d=0.9",
      "-c:a", "libvorbis", "-q:a", "5"], "Промзона (низкий промышленный гул)"),
    ("ambience_interior.ogg", "File:Open-space office ambiance.ogg",
     ["-ss", "2", "-t", "16", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=60,lowpass=f=2400,loudnorm=I=-26:TP=-2.5,afade=t=in:st=0:d=1.0,afade=t=out:st=15.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "4"], "Интерьеры (тихий комнатный / подъездный фон)"),
    ("ambience_river_ob.ogg", "File:433589 jackthemurray stream-river-water-up-close.wav",
     ["-ss", "2", "-t", "14", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=80,lowpass=f=4200,loudnorm=I=-24:TP=-2.5,afade=t=in:st=0:d=0.9,afade=t=out:st=13.1:d=0.9",
      "-c:a", "libvorbis", "-q:a", "5"], "Река Обь (шум воды)"),
    ("ambience_rain_heavy.ogg", "File:Rain in Rome 25.ogg",
     ["-ss", "2", "-t", "16", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=70,lowpass=f=5000,loudnorm=I=-21:TP=-2.0,afade=t=in:st=0:d=1.0,afade=t=out:st=15.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Сильный дождь"),
    ("rain_loop.ogg", "File:Rain in Rome 27.ogg",
     ["-ss", "2", "-t", "16", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=70,lowpass=f=4800,loudnorm=I=-22:TP=-2.0,afade=t=in:st=0:d=1.0,afade=t=out:st=15.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Цикл дождя (WeatherManager)"),
    ("ambience_park_wind.ogg", "File:Bourne woods Birdsong and rain 2020-06-17 0742.mp3",
     ["-ss", "5", "-t", "16", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=100,lowpass=f=4200,loudnorm=I=-24:TP=-2.5,afade=t=in:st=0:d=1.0,afade=t=out:st=15.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Парк / ветер в деревьях"),
    ("ambience_birds_park.ogg", "File:Pildammsparken20190928-fåglar-4-promenad.wav",
     ["-ss", "2", "-t", "16", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=150,lowpass=f=5200,loudnorm=I=-25:TP=-2.5,afade=t=in:st=0:d=1.0,afade=t=out:st=15.0:d=1.0",
      "-c:a", "libvorbis", "-q:a", "5"], "Осенний парк (птицы и тихий фон)"),
    ("ambience_night_crickets.ogg", "File:Field cricket unedited.ogg",
     ["-ss", "0", "-t", "10", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=220,loudnorm=I=-24:TP=-2.0,afade=t=in:st=0:d=0.6,afade=t=out:st=9.4:d=0.6",
      "-c:a", "libvorbis", "-q:a", "4"], "Ночной фон"),
    ("ambience_wind_storm.ogg", "File:Howling wind.ogg",
     ["-ss", "1", "-t", "12", "-ac", "2", "-ar", "44100",
      "-af", "highpass=f=45,lowpass=f=2600,loudnorm=I=-21:TP=-2.0,afade=t=in:st=0:d=0.8,afade=t=out:st=11.2:d=0.8",
      "-c:a", "libvorbis", "-q:a", "5"], "Осенний штормовой ветер"),
    ("tram_ride_loop.ogg", "File:Tatra RT6N1 Engine Sound.ogg",
     ["-ss", "2", "-t", "8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=35,loudnorm=I=-18:TP=-1.5,afade=t=in:st=0:d=0.25,afade=t=out:st=7.75:d=0.25",
      "-c:a", "libvorbis", "-q:a", "5"], "Трамвай Татра в движении"),
    # Реальный двигатель ВАЗ (Lada 2101) — реальные активные секунды записи (без тишины!)
    ("car_engine_loop.ogg", "File:Lada 2101 - engine and exhaust sound (YouTube yh69aBgYD30).opus",
     ["-ss", "2.0", "-t", "3.8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=35,lowpass=f=3200,loudnorm=I=-16:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=3.65:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Бензиновый двигатель ВАЗ (базовый цикл)"),
    ("car_engine_lvl0.ogg", "File:Lada 2101 - engine and exhaust sound (YouTube yh69aBgYD30).opus",
     ["-ss", "2.0", "-t", "3.8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=35,lowpass=f=2800,loudnorm=I=-16:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=3.65:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Бензиновый двигатель ВАЗ (холостой ход / сток)"),
    ("car_engine_lvl1.ogg", "File:Lada 2101 - engine and exhaust sound (YouTube yh69aBgYD30).opus",
     ["-ss", "1.5", "-t", "3.8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=40,lowpass=f=3600,bass=g=2:f=110,loudnorm=I=-15:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=3.65:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Бензиновый двигатель ВАЗ (Ур. 1)"),
    ("car_engine_lvl2.ogg", "File:Lada 2101 - engine and exhaust sound (YouTube yh69aBgYD30).opus",
     ["-ss", "1.2", "-t", "3.8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=40,lowpass=f=4200,bass=g=4:f=120,loudnorm=I=-15:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=3.65:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Бензиновый двигатель ВАЗ (Ур. 2)"),
    ("car_engine_lvl3.ogg", "File:Lada 2101 - engine and exhaust sound (YouTube yh69aBgYD30).opus",
     ["-ss", "1.0", "-t", "3.8", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=40,lowpass=f=4800,bass=g=5:f=130,loudnorm=I=-14:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=3.65:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Бензиновый двигатель ВАЗ (Ур. 3)"),
    ("siren_loop.ogg", "File:Ambulance Sounds2.wav",
     ["-ss", "0.5", "-t", "5.0", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=220,loudnorm=I=-15:TP=-1.5,afade=t=in:st=0:d=0.15,afade=t=out:st=4.85:d=0.15",
      "-c:a", "libvorbis", "-q:a", "5"], "Полицейская / спецсирена (цикл)"),
    ("tire_screech_loop.ogg", "File:Son freinage Mp14-8.ogg",
     ["-ss", "1.0", "-t", "2.6", "-ac", "1", "-ar", "44100",
      "-af", "highpass=f=400,loudnorm=I=-16:TP=-1.5,afade=t=in:st=0:d=0.12,afade=t=out:st=2.48:d=0.12",
      "-c:a", "libvorbis", "-q:a", "5"], "Визг торможения / шин"),
]

WAV_SFX = [
    # Шаги (3 вариации асфальт, 4 вариации трава/листья, 2 бетон, 3 гравий)
    ("footstep_asphalt_1.wav", "File:Concrete Steps 2.ogg",
     ["-ss", "0.00", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=80,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.18:d=0.06", "-c:a", "pcm_s16le"], "Шаг по асфальту 1"),
    ("footstep_asphalt_2.wav", "File:Concrete Steps 2.ogg",
     ["-ss", "0.26", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=80,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.18:d=0.06", "-c:a", "pcm_s16le"], "Шаг по асфальту 2"),
    ("footstep_asphalt_3.wav", "File:Concrete Steps 2.ogg",
     ["-ss", "0.52", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=80,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.18:d=0.06", "-c:a", "pcm_s16le"], "Шаг по асфальту 3"),

    ("footstep_grass_1.wav", "File:Walking through leaves (Gravity Sound).wav",
     ["-ss", "0.20", "-t", "0.32", "-ac", "1", "-ar", "44100", "-af", "highpass=f=90,loudnorm=I=-19:TP=-1.5,afade=t=out:st=0.24:d=0.08", "-c:a", "pcm_s16le"], "Шаг по осенней траве/листьям 1"),
    ("footstep_grass_2.wav", "File:Walking through leaves (Gravity Sound).wav",
     ["-ss", "0.85", "-t", "0.32", "-ac", "1", "-ar", "44100", "-af", "highpass=f=90,loudnorm=I=-19:TP=-1.5,afade=t=out:st=0.24:d=0.08", "-c:a", "pcm_s16le"], "Шаг по осенней траве/листьям 2"),
    ("footstep_grass_3.wav", "File:Walking through leaves and sticks (Gravity Sound).wav",
     ["-ss", "0.30", "-t", "0.32", "-ac", "1", "-ar", "44100", "-af", "highpass=f=90,loudnorm=I=-19:TP=-1.5,afade=t=out:st=0.24:d=0.08", "-c:a", "pcm_s16le"], "Шаг по осенней траве/листьям 3"),
    ("footstep_grass_4.wav", "File:Walking through leaves and sticks (Gravity Sound).wav",
     ["-ss", "1.10", "-t", "0.32", "-ac", "1", "-ar", "44100", "-af", "highpass=f=90,loudnorm=I=-19:TP=-1.5,afade=t=out:st=0.24:d=0.08", "-c:a", "pcm_s16le"], "Шаг по осенней траве/листьям 4"),

    ("footstep_gravel_1.wav", "File:Walkingongravel.ogg",
     ["-ss", "0.20", "-t", "0.30", "-ac", "1", "-ar", "44100", "-af", "highpass=f=100,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.22:d=0.08", "-c:a", "pcm_s16le"], "Шаг по гравию 1"),
    ("footstep_gravel_2.wav", "File:Walkingongravel.ogg",
     ["-ss", "0.85", "-t", "0.30", "-ac", "1", "-ar", "44100", "-af", "highpass=f=100,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.22:d=0.08", "-c:a", "pcm_s16le"], "Шаг по гравию 2"),
    ("footstep_gravel_3.wav", "File:Feet shuffling in gravel (Gravity Sound).mp3",
     ["-ss", "0.15", "-t", "0.30", "-ac", "1", "-ar", "44100", "-af", "highpass=f=100,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.22:d=0.08", "-c:a", "pcm_s16le"], "Шаг по гравию 3"),

    ("footstep_concrete_1.wav", "File:Concrete Steps 2.ogg",
     ["-ss", "0.08", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=120,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.18:d=0.06", "-c:a", "pcm_s16le"], "Шаг по бетону 1"),
    ("footstep_concrete_2.wav", "File:Concrete Steps 2.ogg",
     ["-ss", "0.42", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=120,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.18:d=0.06", "-c:a", "pcm_s16le"], "Шаг по бетону 2"),

    # Фоли персонажа
    ("jump.wav", "File:Dull thud.ogg",
     ["-ss", "0", "-t", "0.22", "-ac", "1", "-ar", "44100", "-af", "highpass=f=70,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.16:d=0.06", "-c:a", "pcm_s16le"], "Прыжок / отталкивание"),
    ("land.wav", "File:Dull thud.ogg",
     ["-ss", "0", "-t", "0.32", "-ac", "1", "-ar", "44100", "-af", "highpass=f=45,lowpass=f=1800,loudnorm=I=-15:TP=-1.0,afade=t=out:st=0.24:d=0.08", "-c:a", "pcm_s16le"], "Приземление"),
    ("punch.wav", "File:Dull thud.ogg",
     ["-ss", "0", "-t", "0.28", "-ac", "1", "-ar", "44100", "-af", "highpass=f=50,loudnorm=I=-13:TP=-1.0,afade=t=out:st=0.20:d=0.08", "-c:a", "pcm_s16le"], "Глухой удар в ближнем бою"),
    ("baton_hit.wav", "File:Fake Metal Bat.wav",
     ["-ss", "0", "-t", "0.35", "-ac", "1", "-ar", "44100", "-af", "highpass=f=60,loudnorm=I=-13:TP=-1.0,afade=t=out:st=0.26:d=0.09", "-c:a", "pcm_s16le"], "Удар дубинкой"),
    ("pickup_cash.wav", "File:English coins.ogg",
     ["-ss", "0", "-t", "0.55", "-ac", "1", "-ar", "44100", "-af", "highpass=f=200,loudnorm=I=-16:TP=-1.0,afade=t=out:st=0.40:d=0.15", "-c:a", "pcm_s16le"], "Подбор денег"),
    ("eat_drink.wav", "File:Swallowing gulp.ogg",
     ["-ss", "0", "-t", "0.65", "-ac", "1", "-ar", "44100", "-af", "highpass=f=90,loudnorm=I=-17:TP=-1.5,afade=t=out:st=0.50:d=0.15", "-c:a", "pcm_s16le"], "Еда / питьё"),

    # Транспорт
    ("car_start.wav", "File:Starting a car and driving.ogg",
     ["-ss", "0", "-t", "2.8", "-ac", "1", "-ar", "44100", "-af", "highpass=f=35,loudnorm=I=-15:TP=-1.0,afade=t=in:st=0:d=0.04,afade=t=out:st=2.4:d=0.4", "-c:a", "pcm_s16le"], "Стартёр и запуск двигателя"),
    ("door_car.wav", "File:Slam closet door (Gravity Sound).wav",
     ["-ss", "0", "-t", "0.45", "-ac", "1", "-ar", "44100", "-af", "highpass=f=50,lowpass=f=3200,loudnorm=I=-14:TP=-1.0,afade=t=out:st=0.35:d=0.10", "-c:a", "pcm_s16le"], "Хлопок двери автомобиля"),
    ("car_horn.wav", "File:Car Horn.wav",
     ["-ss", "0", "-t", "0.65", "-ac", "1", "-ar", "44100", "-af", "highpass=f=120,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.02,afade=t=out:st=0.55:d=0.10", "-c:a", "pcm_s16le"], "Автомобильный клаксон"),
    ("car_impact_light.wav", "File:Metal drop thump.ogg",
     ["-ss", "0", "-t", "0.45", "-ac", "1", "-ar", "44100", "-af", "highpass=f=55,loudnorm=I=-14:TP=-1.0,afade=t=out:st=0.35:d=0.10", "-c:a", "pcm_s16le"], "Лёгкое столкновение авто"),
    ("car_impact_heavy.wav", "File:Metal Clanging Noises.ogg",
     ["-ss", "0.2", "-t", "0.75", "-ac", "1", "-ar", "44100", "-af", "highpass=f=45,loudnorm=I=-12:TP=-1.0,afade=t=out:st=0.58:d=0.17", "-c:a", "pcm_s16le"], "Тяжёлое столкновение авто"),
    ("crash.wav", "File:Metal Clanging Noises.ogg",
     ["-ss", "1.1", "-t", "0.85", "-ac", "1", "-ar", "44100", "-af", "highpass=f=40,loudnorm=I=-12:TP=-1.0,afade=t=out:st=0.65:d=0.20", "-c:a", "pcm_s16le"], "Авария / удар металла"),
    ("suspension_bump.wav", "File:Metal drop thump.ogg",
     ["-ss", "0", "-t", "0.30", "-ac", "1", "-ar", "44100", "-af", "lowpass=f=900,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.22:d=0.08", "-c:a", "pcm_s16le"], "Удар подвески на кочке"),
    ("glass_break.wav", "File:Sound effect of cleaning broken and shattered glass.wav",
     ["-ss", "0.3", "-t", "0.75", "-ac", "1", "-ar", "44100", "-af", "highpass=f=220,loudnorm=I=-14:TP=-1.0,afade=t=out:st=0.58:d=0.17", "-c:a", "pcm_s16le"], "Разбитие стекла"),
    ("tram_bell.wav", "File:Tranvía de Casablanca.wav",
     ["-ss", "0.2", "-t", "0.95", "-ac", "1", "-ar", "44100", "-af", "highpass=f=220,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.02,afade=t=out:st=0.78:d=0.17", "-c:a", "pcm_s16le"], "Звонок трамвая"),
    ("repair_wrench.wav", "File:Metal Clanging Noises.ogg",
     ["-ss", "2.2", "-t", "0.65", "-ac", "1", "-ar", "44100", "-af", "highpass=f=250,loudnorm=I=-16:TP=-1.0,afade=t=out:st=0.50:d=0.15", "-c:a", "pcm_s16le"], "Ремонт / гаечный ключ (СТО)"),
    ("handcuff.wav", "File:Mechanical tack.ogg",
     ["-ss", "0", "-t", "0.35", "-ac", "1", "-ar", "44100", "-af", "highpass=f=300,loudnorm=I=-16:TP=-1.0,afade=t=out:st=0.25:d=0.10", "-c:a", "pcm_s16le"], "Щелчок наручников / защёлки"),
    ("factory_horn.wav", "File:WWS Foghorn.ogg",
     ["-ss", "0", "-t", "4.0", "-ac", "1", "-ar", "44100", "-af", "highpass=f=40,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.08,afade=t=out:st=3.4:d=0.6", "-c:a", "pcm_s16le"], "Заводской гудок «Барнаулмаш»"),
    ("thunder.wav", "File:Thunder Claps.ogg",
     ["-ss", "0", "-t", "5.0", "-ac", "1", "-ar", "44100", "-af", "highpass=f=30,loudnorm=I=-14:TP=-1.0,afade=t=in:st=0:d=0.05,afade=t=out:st=4.2:d=0.8", "-c:a", "pcm_s16le"], "Раскат грома"),

    # Оружие и тактическая боёвка
    ("pm_shot.wav", "File:9 mm gunshot-mike-koenig-123.wav",
     ["-ss", "0", "-t", "0.65", "-ac", "1", "-ar", "44100", "-af", "highpass=f=50,loudnorm=I=-11:TP=-1.0,afade=t=out:st=0.50:d=0.15", "-c:a", "pcm_s16le"], "Выстрел ПМ 9мм"),
    ("aksu_shot.wav", "File:Gunshots 8.ogg",
     ["-ss", "0", "-t", "0.55", "-ac", "1", "-ar", "44100", "-af", "highpass=f=60,loudnorm=I=-11:TP=-1.0,afade=t=out:st=0.42:d=0.13", "-c:a", "pcm_s16le"], "Выстрел АКС-74У"),
    ("shotgun_shot.wav", "File:Explosion 10.ogg",
     ["-ss", "0", "-t", "0.75", "-ac", "1", "-ar", "44100", "-af", "highpass=f=40,loudnorm=I=-10:TP=-1.0,afade=t=out:st=0.55:d=0.20", "-c:a", "pcm_s16le"], "Выстрел дробовика / обреза БМ-16"),
    ("reload.wav", "File:Gun Cocking Slow-Mike Koenig-1019236976.wav",
     ["-ss", "0", "-t", "0.95", "-ac", "1", "-ar", "44100", "-af", "highpass=f=150,loudnorm=I=-15:TP=-1.0,afade=t=out:st=0.80:d=0.15", "-c:a", "pcm_s16le"], "Перезарядка / затвор"),
    ("empty_click.wav", "File:Mechanical tack.ogg",
     ["-ss", "0", "-t", "0.18", "-ac", "1", "-ar", "44100", "-af", "highpass=f=280,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.13:d=0.05", "-c:a", "pcm_s16le"], "Щелчок пустого магазина"),
    ("weapon_switch.wav", "File:Gun Cocking Slow-Mike Koenig-1019236976.wav",
     ["-ss", "0", "-t", "0.28", "-ac", "1", "-ar", "44100", "-af", "highpass=f=220,loudnorm=I=-18:TP=-1.5,afade=t=out:st=0.22:d=0.06", "-c:a", "pcm_s16le"], "Смена оружия (механика)"),
    ("shell_casing.wav", "File:Coins dropped in metallic moneybox.ogg",
     ["-ss", "0", "-t", "0.35", "-ac", "1", "-ar", "44100", "-af", "highpass=f=900,loudnorm=I=-21:TP=-1.5,afade=t=out:st=0.25:d=0.10", "-c:a", "pcm_s16le"], "Звон гильзы"),
    ("bullet_impact_concrete.wav", "File:Dull thud.ogg",
     ["-ss", "0", "-t", "0.20", "-ac", "1", "-ar", "44100", "-af", "highpass=f=180,loudnorm=I=-16:TP=-1.0,afade=t=out:st=0.14:d=0.06", "-c:a", "pcm_s16le"], "Попадание пули в бетон"),
    ("bullet_impact_metal.wav", "File:Metal drop thump.ogg",
     ["-ss", "0", "-t", "0.24", "-ac", "1", "-ar", "44100", "-af", "highpass=f=320,loudnorm=I=-16:TP=-1.0,afade=t=out:st=0.17:d=0.07", "-c:a", "pcm_s16le"], "Попадание пули в металл"),
    ("explosion.wav", "File:Explosion-LS100155.ogg",
     ["-ss", "0", "-t", "2.2", "-ac", "1", "-ar", "44100", "-af", "highpass=f=30,loudnorm=I=-10:TP=-1.0,afade=t=out:st=1.7:d=0.5", "-c:a", "pcm_s16le"], "Взрыв автомобиля"),
    ("hitmarker.wav", "File:Mechanical tack.ogg",
     ["-ss", "0", "-t", "0.10", "-ac", "1", "-ar", "44100", "-af", "highpass=f=450,loudnorm=I=-20:TP=-1.5,afade=t=out:st=0.07:d=0.03", "-c:a", "pcm_s16le"], "Тихий сухой тик попадания"),

    # Строгие тихие тактильные UI-звуки (2006)
    ("ui_hover.wav", "File:Typing on Keychron V1 Ultra (Red Linear Switch).wav",
     ["-ss", "0.08", "-t", "0.07", "-ac", "1", "-ar", "44100", "-af", "highpass=f=220,lowpass=f=3800,loudnorm=I=-26:TP=-3.0,afade=t=out:st=0.05:d=0.02", "-c:a", "pcm_s16le"], "UI наведение (тихий механический тик)"),
    ("ui_click.wav", "File:Typing on Keychron V1 Ultra (Red Linear Switch).wav",
     ["-ss", "0.42", "-t", "0.09", "-ac", "1", "-ar", "44100", "-af", "highpass=f=180,lowpass=f=4400,loudnorm=I=-22:TP=-2.0,afade=t=out:st=0.06:d=0.03", "-c:a", "pcm_s16le"], "UI клик (тактильный переключатель)"),
    ("ui_open.wav", "File:Typing on Keychron V1 Ultra (Red Linear Switch).wav",
     ["-ss", "0.95", "-t", "0.12", "-ac", "1", "-ar", "44100", "-af", "highpass=f=160,lowpass=f=4200,loudnorm=I=-23:TP=-2.0,afade=t=out:st=0.09:d=0.03", "-c:a", "pcm_s16le"], "UI открытие панели"),
    ("ui_close.wav", "File:Typing on Keychron V1 Ultra (Red Linear Switch).wav",
     ["-ss", "1.45", "-t", "0.11", "-ac", "1", "-ar", "44100", "-af", "highpass=f=140,lowpass=f=3200,loudnorm=I=-23:TP=-2.0,afade=t=out:st=0.08:d=0.03", "-c:a", "pcm_s16le"], "UI закрытие панели"),
    ("cash_register.wav", "File:Cha Ching Register-Muska666-173262285.wav",
     ["-ss", "0", "-t", "0.90", "-ac", "1", "-ar", "44100", "-af", "highpass=f=160,loudnorm=I=-16:TP=-1.5,afade=t=out:st=0.72:d=0.18", "-c:a", "pcm_s16le"], "Кассовый аппарат (покупка / ограбление)"),
    ("wasted_boom.wav", "File:Gong or bell vibrant.ogg",
     ["-ss", "0", "-t", "3.2", "-ac", "1", "-ar", "44100", "-af", "asetrate=44100*0.45,aresample=44100,lowpass=f=280,loudnorm=I=-13:TP=-1.0,afade=t=in:st=0:d=0.03,afade=t=out:st=2.4:d=0.8", "-c:a", "pcm_s16le"], "Тяжёлый удар экрана смерти"),
    ("mission_start.wav", "File:Gong or bell vibrant.ogg",
     ["-ss", "0", "-t", "1.8", "-ac", "1", "-ar", "44100", "-af", "asetrate=44100*0.75,aresample=44100,lowpass=f=3000,loudnorm=I=-16:TP=-1.5,afade=t=in:st=0:d=0.02,afade=t=out:st=1.2:d=0.6", "-c:a", "pcm_s16le"], "Начало главы"),
    ("mission_step.wav", "File:Melody chime of Funabashi city at 1630.opus",
     ["-ss", "0", "-t", "1.0", "-ac", "1", "-ar", "44100", "-af", "highpass=f=160,loudnorm=I=-18:TP=-1.5,afade=t=in:st=0:d=0.02,afade=t=out:st=0.7:d=0.3", "-c:a", "pcm_s16le"], "Обновление задачи"),
    ("mission_complete.wav", "File:Melody chime of Funabashi city at 1630.opus",
     ["-ss", "0", "-t", "1.8", "-ac", "1", "-ar", "44100", "-af", "highpass=f=150,loudnorm=I=-16:TP=-1.5,afade=t=in:st=0:d=0.02,afade=t=out:st=1.3:d=0.5", "-c:a", "pcm_s16le"], "Завершение главы"),
]


def resolve_commons(title: str) -> tuple[str, str, str]:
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
            meta = info.get("extmetadata", {})
            lic = meta.get("LicenseShortName", {}).get("value", "CC / Public Domain")
            artist = meta.get("Artist", {}).get("value", "Wikimedia Commons contributor")
            # Убираем HTML-теги из имени автора
            import re
            artist_clean = re.sub(r"<[^>]+>", "", artist).strip().replace("\n", " ")[:80]
            return info.get("url", ""), lic, artist_clean
    raise RuntimeError(f"Missing Commons URL for {title}")


def verify_audio_ffprobe(path: Path) -> tuple[bool, float]:
    res = subprocess.run(
        [FFPROBE, "-v", "error", "-select_streams", "a:0",
         "-show_entries", "stream=codec_type,duration", "-of", "json", str(path)],
        capture_output=True, text=True
    )
    if res.returncode != 0:
        return False, 0.0
    try:
        info = json.loads(res.stdout)
        streams = info.get("streams", [])
        if not streams:
            return False, 0.0
        dur = float(streams[0].get("duration", 0.0) or 0.0)
        if dur <= 0.01:
            # Некоторые .ogg/.opus хранят длительность в format
            res2 = subprocess.run(
                [FFPROBE, "-v", "error", "-show_entries", "format=duration", "-of", "json", str(path)],
                capture_output=True, text=True
            )
            dur = float(json.loads(res2.stdout).get("format", {}).get("duration", 0.0) or 0.0)
        return dur > 0.04, dur
    except Exception:
        return False, 0.0


def main() -> None:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    cache: dict[str, tuple[Path, str, str, str]] = {}
    ok_entries: list[tuple[str, str, str, str, str, float]] = []
    failed_entries: list[tuple[str, str, str]] = []

    all_jobs = OGG_LOOPS + WAV_SFX
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for out_name, wiki_title, ff_args, desc in all_jobs:
            try:
                if wiki_title not in cache:
                    file_url, lic, artist = resolve_commons(wiki_title)
                    ext = Path(urllib.parse.urlparse(file_url).path).suffix or ".audio"
                    raw_path = tmp_dir / f"src_{len(cache)}{ext}"
                    req = urllib.request.Request(file_url, headers={"User-Agent": UA})
                    with urllib.request.urlopen(req, timeout=60) as resp, open(raw_path, "wb") as f:
                        shutil.copyfileobj(resp, f)
                    valid, src_dur = verify_audio_ffprobe(raw_path)
                    if not valid:
                        raise RuntimeError(f"ffprobe rejected downloaded source (dur={src_dur})")
                    cache[wiki_title] = (raw_path, file_url, lic, artist)
                    print(f"  [DL+OK] {wiki_title} ({lic}, {src_dur:.1f}s)")

                raw_path, file_url, lic, artist = cache[wiki_title]
                out_path = SFX_DIR / out_name
                cmd = [FFMPEG, "-y", "-loglevel", "error", "-i", str(raw_path)] + ff_args + [str(out_path)]
                subprocess.run(cmd, check=True)
                out_ok, out_dur = verify_audio_ffprobe(out_path)
                if not out_ok:
                    out_path.unlink(missing_ok=True)
                    raise RuntimeError(f"ffprobe rejected output {out_name}")
                ok_entries.append((out_name, desc, wiki_title, artist, lic, out_dur))
                print(f"    [NORM] {out_name} ({out_dur:.2f}s, {out_path.stat().st_size // 1024} KB)")
            except Exception as e:
                print(f"  [FAIL] {out_name} <- {wiki_title}: {e}", file=sys.stderr)
                failed_entries.append((out_name, desc, str(e)))

    # Удаляем старые процедурные .wav дубликаты, заменённые на .ogg Vorbis лупы
    for out_name, *_ in OGG_LOOPS:
        if (SFX_DIR / out_name).exists():
            old_wav = SFX_DIR / out_name.replace(".ogg", ".wav")
            if old_wav.exists():
                old_wav.unlink()
                old_imp = SFX_DIR / (old_wav.name + ".import")
                if old_imp.exists():
                    old_imp.unlink()
                print(f"  [CLEAN] Removed old procedural/wav duplicate: {old_wav.name}")

    # Генерируем AUDIO_CREDITS.md в корне проекта
    lines = [
        "# AUDIO_CREDITS.md — Источники и лицензии аудио («Барнаул: Смена окончена»)",
        "",
        "Все звуковые эффекты (SFX), UI-звуки и эмбиенты ниже являются реальными записями (field recordings / foley) с открытыми лицензиями, скачанными напрямую с Wikimedia Commons, проверенными через `ffprobe` и нормализованными через `ffmpeg`.",
        "",
        "Музыка (`assets/audio/music/`), радиостанции (`assets/audio/radio/`) и озвучка персонажей (`assets/audio/voice/`) сохранены без изменений.",
        "",
        "| Файл | Назначение | Источник (Wikimedia Commons) | Автор | Лицензия | Длит. |",
        "|------|-----------|------------------------------|-------|----------|-------|",
    ]
    for out_name, desc, wiki_title, artist, lic, dur in ok_entries:
        _rp, url, _l, _a = cache[wiki_title]
        lines.append(f"| `assets/audio/sfx/{out_name}` | {desc} | [{wiki_title}]({url}) | {artist} | {lic} | {dur:.2f}s |")

    CREDITS_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\n=== DONE: {len(ok_entries)} OK, {len(failed_entries)} FAILED ===")
    if failed_entries:
        for fn, desc, err in failed_entries:
            print(f"  FAILED: {fn} ({desc}): {err}")


if __name__ == "__main__":
    main()
