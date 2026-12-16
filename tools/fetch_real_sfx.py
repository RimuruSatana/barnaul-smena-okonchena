"""Download and master REAL studio & CC0 sound effects from Mixkit, Freesound CC0, and Wikimedia Commons.

Replaces synthesized/beepy SFX across the entire game (excluding Russian voice acting):
  - Cinematic GTA 6 bass drops, spotted impacts, lockdown shifts, detection whoosh riser
  - Clean tactile AAA UI navigation sounds (hover, click, tab, open, close, error, waypoint, map fly whooshes)
  - High-altitude sky wind loop for the 3D map menu
  - Real car engine layers (idle, mid, high, V8), mechanical gear shift, exhaust pop,
    dry/wet tire rolling, real tire screech, real burnout, car door, start, horn, crashes, siren, helicopter
  - Real firearms (9mm pistol, 20ga shotgun, AK-47, distant echoes, bouncing shell casings, mag reload)
  - Real footsteps (asphalt, concrete, grass, gravel, metal) and foley (handcuffs, ratchet wrench, glass, cash, punches)

Uses imageio_ffmpeg + soundfile + numpy only for decoding, trimming leading silence,
seamless crossfade looping, and loudness normalization — ZERO synthesized tones!
"""
import subprocess
import tempfile
import urllib.request
from pathlib import Path

import imageio_ffmpeg
import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
CACHE_DIR = ROOT / ".sfx_download_cache"
FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
SR = 44100

MIXKIT = lambda sid: f"https://assets.mixkit.co/active_storage/sfx/{sid}/{sid}-preview.mp3"

# Spec fields:
#   url: direct HTTPS URL to real recording
#   mode: "oneshot" | "loop" | "step_slice"
#   start: optional start offset in seconds (after silence trim if trim=True)
#   dur: target duration in seconds
#   trim: strip leading silence (default True for oneshot, False for loop)
#   peak: target peak linear amplitude (0.0..0.98)
#   fade_in / fade_out: seconds
#   xfade: crossfade seconds for seamless loop
#   af: optional extra ffmpeg audio filter (e.g. EQ shaping on real recording)
#   fmt: "wav" (default) or "ogg"
SOURCES = {
    # === 1. CINEMATIC GTA 6 BASS, IMPACTS, RISERS ===
    "wanted_star_bass.wav": {
        "url": "https://cdn.freesound.org/previews/856/856174_18901108-hq.mp3",
        "fallback": MIXKIT(788),
        "mode": "oneshot", "dur": 2.6, "peak": 0.94, "fade_out": 0.45,
        "af": "bass=g=5:f=75,compand=attacks=0.01:decays=0.2",
    },
    "wanted_spotted_bass.wav": {
        "url": MIXKIT(1143),  # Cinematic whoosh deep impact
        "mode": "oneshot", "dur": 2.2, "peak": 0.95, "fade_out": 0.35,
        "af": "bass=g=4:f=80",
    },
    "wanted_lockdown_shift.wav": {
        "url": MIXKIT(2295),  # Pulsating bass transition
        "mode": "oneshot", "dur": 2.6, "peak": 0.90, "fade_out": 0.40,
    },
    "detection_whoosh_loop.wav": {
        "url": MIXKIT(632),   # Cinematic drama riser
        "fallback": MIXKIT(790),
        "mode": "loop", "start": 0.4, "dur": 3.2, "xfade": 0.55, "peak": 0.85,
        "af": "highpass=f=45,lowpass=f=4800",
    },
    "wasted_boom.wav": {
        "url": MIXKIT(2908),  # Movie trailer epic impact
        "mode": "oneshot", "dur": 3.4, "peak": 0.95, "fade_out": 0.55,
    },
    "omon_arrival.wav": {
        "url": MIXKIT(724),   # Cinematic trailer apocalypse horn
        "mode": "oneshot", "dur": 3.8, "peak": 0.92, "fade_out": 0.50,
    },
    "mission_start.wav": {
        "url": MIXKIT(2900),  # Movie logo intro impact
        "mode": "oneshot", "dur": 2.4, "peak": 0.86, "fade_out": 0.40,
    },
    "mission_complete.wav": {
        "url": MIXKIT(2290),  # Epic orchestra transition
        "mode": "oneshot", "dur": 3.2, "peak": 0.86, "fade_out": 0.50,
    },
    "mission_step.wav": {
        "url": MIXKIT(2299),  # Short bass hit
        "mode": "oneshot", "dur": 1.2, "peak": 0.84, "fade_out": 0.25,
    },
    "low_hp_alert.wav": {
        "url": MIXKIT(498),   # Deep heartbeat impact
        "mode": "oneshot", "dur": 1.6, "peak": 0.86, "fade_out": 0.30,
    },
    "heartbeat_loop.ogg": {
        "url": MIXKIT(497),   # Cinematic heartbeat ambience
        "mode": "loop", "start": 0.2, "dur": 3.6, "xfade": 0.40, "peak": 0.78, "fmt": "ogg",
    },

    # === 2. CLEAN AAA TACTILE UI NAVIGATION (ZERO BEEPS!) ===
    "ui_hover.wav": {
        "url": "https://cdn.freesound.org/previews/528/528561_10360410-hq.mp3",  # Soft UI Button Click
        "fallback": MIXKIT(2577),
        "mode": "oneshot", "dur": 0.11, "peak": 0.42, "fade_out": 0.04,
        "af": "lowpass=f=3200,highpass=f=120",
    },
    "ui_click.wav": {
        "url": MIXKIT(2577),  # Interface device click
        "mode": "oneshot", "dur": 0.18, "peak": 0.62, "fade_out": 0.05,
        "af": "lowpass=f=4500",
    },
    "ui_tab.wav": {
        "url": MIXKIT(2573),  # Interface option select
        "mode": "oneshot", "dur": 0.22, "peak": 0.58, "fade_out": 0.06,
        "af": "lowpass=f=4200",
    },
    "ui_open.wav": {
        "url": MIXKIT(2574),  # Software interface start
        "mode": "oneshot", "dur": 0.32, "peak": 0.60, "fade_out": 0.08,
    },
    "ui_close.wav": {
        "url": MIXKIT(2575),  # Software interface back
        "mode": "oneshot", "dur": 0.28, "peak": 0.58, "fade_out": 0.08,
    },
    "ui_error.wav": {
        "url": MIXKIT(2569),  # Negative tone interface tap
        "mode": "oneshot", "dur": 0.26, "peak": 0.60, "fade_out": 0.07,
    },
    "ui_waypoint.wav": {
        "url": MIXKIT(3124),  # Modern technology select
        "mode": "oneshot", "dur": 0.35, "peak": 0.64, "fade_out": 0.09,
    },
    "ui_map_open.wav": {
        "url": MIXKIT(1492),  # Cinematic whoosh fast transition
        "mode": "oneshot", "dur": 0.72, "peak": 0.68, "fade_out": 0.20,
        "af": "lowpass=f=3800",
    },
    "ui_map_close.wav": {
        "url": MIXKIT(1465),  # Vacuum swoosh transition
        "mode": "oneshot", "dur": 0.58, "peak": 0.66, "fade_out": 0.16,
        "af": "lowpass=f=3600",
    },

    # === 3. HIGH-ALTITUDE SKY WIND FOR 3D MAP MENU [M] ===
    "sky_wind_loop.ogg": {
        "url": MIXKIT(1267),  # Wind in the top of the mountain
        "mode": "loop", "start": 0.6, "dur": 9.0, "xfade": 1.6, "peak": 0.62, "fmt": "ogg",
        "af": "lowpass=f=1800,highpass=f=65",
    },

    # === 4. REAL CAR ENGINES, GEAR SHIFT, EXHAUST, TIRES, SIREN, HELI ===
    "car_engine_idle_loop.wav": {
        "url": "https://cdn.freesound.org/previews/522/522225_9250976-hq.mp3",  # Peugeot 308 Idle Exterior Loop
        "fallback": "https://cdn.freesound.org/previews/369/369053_1535801-hq.mp3",
        "mode": "loop", "start": 0.5, "dur": 2.8, "xfade": 0.45, "peak": 0.78,
        "af": "lowpass=f=2200,highpass=f=38",
    },
    "car_engine_mid_loop.wav": {
        "url": "https://cdn.freesound.org/previews/369/369053_1535801-hq.mp3",  # car_idle_loop (higher rpm harmonic)
        "fallback": MIXKIT(1553),
        "mode": "loop", "start": 0.4, "dur": 2.4, "xfade": 0.40, "peak": 0.80,
        "af": "asetrate=44100*1.45,aresample=44100,lowpass=f=3600,highpass=f=55",
    },
    "car_engine_high_loop.wav": {
        "url": "https://cdn.freesound.org/previews/558/558844_7414526-hq.mp3",  # Car Engine Revving
        "fallback": MIXKIT(2722),
        "mode": "loop", "start": 0.8, "dur": 2.0, "xfade": 0.45, "peak": 0.82,
        "af": "lowpass=f=5200,highpass=f=85",
    },
    "car_engine_v8_loop.wav": {
        "url": "https://cdn.freesound.org/previews/535/535042_11894201-hq.mp3",  # Truck/V8 Idle
        "fallback": "https://cdn.freesound.org/previews/505/505321_7236652-hq.mp3",
        "mode": "loop", "start": 0.4, "dur": 2.8, "xfade": 0.45, "peak": 0.82,
        "af": "bass=g=4:f=90,lowpass=f=2400",
    },
    "car_engine_loop.ogg": {
        "url": "https://cdn.freesound.org/previews/522/522225_9250976-hq.mp3",
        "mode": "loop", "start": 0.5, "dur": 2.8, "xfade": 0.45, "peak": 0.78, "fmt": "ogg",
    },
    "gear_shift_clunk.wav": {
        "url": "https://cdn.freesound.org/previews/529/529222_1138214-hq.mp3",  # Interior Honda Gear Shift
        "fallback": MIXKIT(2858),
        "mode": "oneshot", "dur": 0.24, "peak": 0.78, "fade_out": 0.05,
    },
    "gear_shift_exhaust_pop.wav": {
        "url": "https://cdn.freesound.org/previews/797/797835_15956618-hq.mp3",  # Real Car Antilag exhaust pop
        "fallback": MIXKIT(1694),
        "mode": "oneshot", "dur": 0.34, "peak": 0.84, "fade_out": 0.08,
        "af": "lowpass=f=2400,bass=g=3:f=110",
    },
    "tire_roll_asphalt_loop.wav": {
        "url": MIXKIT(2463),  # Road traffic sound (real tire/asphalt noise)
        "mode": "loop", "start": 1.0, "dur": 3.2, "xfade": 0.55, "peak": 0.65,
        "af": "bandpass=f=480:w=700,lowpass=f=1500",
    },
    "tire_roll_wet_loop.wav": {
        "url": MIXKIT(1242),  # Driving in the rain
        "mode": "loop", "start": 1.0, "dur": 3.2, "xfade": 0.55, "peak": 0.68,
        "af": "highpass=f=180,lowpass=f=4200",
    },
    "tire_screech_loop.wav": {
        "url": "https://cdn.freesound.org/previews/71/71738_995351-hq.mp3",  # Chrysler LHS tire squeal
        "fallback": "https://cdn.freesound.org/previews/76/76806_995351-hq.mp3",
        "mode": "loop", "start": 0.25, "dur": 1.9, "xfade": 0.35, "peak": 0.84,
    },
    "tire_screech_loop.ogg": {
        "url": "https://cdn.freesound.org/previews/71/71738_995351-hq.mp3",
        "mode": "loop", "start": 0.25, "dur": 1.9, "xfade": 0.35, "peak": 0.84, "fmt": "ogg",
    },
    "tire_burnout.wav": {
        "url": "https://cdn.freesound.org/previews/71/71740_995351-hq.mp3",  # Nissan Maxima burnout
        "fallback": "https://cdn.freesound.org/previews/71/71736_995351-hq.mp3",
        "mode": "oneshot", "dur": 1.25, "peak": 0.86, "fade_out": 0.22,
    },
    "car_start.wav": {
        "url": MIXKIT(1566),  # Car engine start
        "mode": "oneshot", "dur": 1.9, "peak": 0.84, "fade_out": 0.25,
    },
    "door_car.wav": {
        "url": MIXKIT(1564),  # Car door slam
        "mode": "oneshot", "dur": 0.65, "peak": 0.86, "fade_out": 0.12,
    },
    "car_horn.wav": {
        "url": MIXKIT(1565),  # Classic car horn
        "mode": "oneshot", "dur": 0.85, "peak": 0.82, "fade_out": 0.12,
    },
    "car_impact_light.wav": {
        "url": MIXKIT(2980),  # Factory metal hard hit
        "mode": "oneshot", "dur": 0.62, "peak": 0.85, "fade_out": 0.15,
    },
    "car_impact_heavy.wav": {
        "url": MIXKIT(1616),  # Truck crash with explosion
        "mode": "oneshot", "dur": 1.15, "peak": 0.92, "fade_out": 0.25,
    },
    "crash.wav": {
        "url": MIXKIT(1687),  # Dramatic metal explosion impact
        "mode": "oneshot", "dur": 1.25, "peak": 0.90, "fade_out": 0.25,
    },
    "suspension_bump.wav": {
        "url": MIXKIT(2498),  # Deep muted thud
        "mode": "oneshot", "dur": 0.34, "peak": 0.72, "fade_out": 0.08,
        "af": "lowpass=f=600",
    },
    "siren_loop.ogg": {
        "url": MIXKIT(1641),  # Real Police siren
        "mode": "loop", "start": 0.2, "dur": 3.4, "xfade": 0.35, "peak": 0.80, "fmt": "ogg",
    },
    "helicopter_loop.ogg": {
        "url": MIXKIT(2700),  # Helicopter flying in the sky
        "mode": "loop", "start": 0.5, "dur": 4.2, "xfade": 0.60, "peak": 0.80, "fmt": "ogg",
    },

    # === 5. REAL FIREARMS, COMBAT, FOLEY ===
    "pm_shot.wav": {
        "url": "https://upload.wikimedia.org/wikipedia/commons/0/05/9_mm_gunshot-mike-koenig-123.wav",
        "fallback": MIXKIT(1662),
        "mode": "oneshot", "dur": 0.95, "peak": 0.95, "fade_out": 0.18,
    },
    "shotgun_shot.wav": {
        "url": "https://cdn.freesound.org/previews/427/427595_3094998-hq.mp3",  # 20 gauge shotgun gunshot
        "fallback": "https://cdn.freesound.org/previews/621/621150_3397982-hq.mp3",
        "mode": "oneshot", "dur": 1.25, "peak": 0.96, "fade_out": 0.22,
        "af": "bass=g=3:f=95",
    },
    "aksu_shot.wav": {
        "url": "https://cdn.freesound.org/previews/855/855843_7157894-hq.mp3",  # Real AK-47 shot
        "fallback": "https://cdn.freesound.org/previews/136/136399_1661766-hq.mp3",
        "mode": "oneshot", "dur": 0.85, "peak": 0.95, "fade_out": 0.15,
    },
    "gunshot_distant_echo_1.wav": {
        "url": "https://cdn.freesound.org/previews/541/541164_9662992-hq.mp3",  # Distant Gunshot
        "fallback": MIXKIT(1700),
        "mode": "oneshot", "dur": 1.9, "peak": 0.78, "fade_out": 0.35,
    },
    "gunshot_distant_echo_2.wav": {
        "url": "https://cdn.freesound.org/previews/815/815476_71257-hq.mp3",  # Sniper Shot Echoey
        "fallback": MIXKIT(1690),
        "mode": "oneshot", "dur": 2.0, "peak": 0.78, "fade_out": 0.35,
    },
    "shell_casing.wav": {
        "url": "https://cdn.freesound.org/previews/318/318964_5421667-hq.mp3",  # Bouncing Shell Casings
        "fallback": MIXKIT(3158),
        "mode": "oneshot", "dur": 0.55, "peak": 0.68, "fade_out": 0.12,
    },
    "reload.wav": {
        "url": "https://cdn.freesound.org/previews/854/854460_7157894-hq.mp3",  # Glock mag reload
        "fallback": MIXKIT(1665),
        "mode": "oneshot", "dur": 1.35, "peak": 0.82, "fade_out": 0.15,
    },
    "empty_click.wav": {
        "url": MIXKIT(1660),  # Handgun click
        "mode": "oneshot", "dur": 0.22, "peak": 0.76, "fade_out": 0.05,
    },
    "weapon_switch.wav": {
        "url": MIXKIT(1668),  # Handgun movement
        "mode": "oneshot", "dur": 0.36, "peak": 0.72, "fade_out": 0.08,
    },
    "bullet_impact_concrete.wav": {
        "url": MIXKIT(2182),  # Hard crisp impact
        "mode": "oneshot", "dur": 0.28, "peak": 0.80, "fade_out": 0.07,
    },
    "bullet_impact_metal.wav": {
        "url": MIXKIT(833),   # Metal hammer hit
        "mode": "oneshot", "dur": 0.36, "peak": 0.80, "fade_out": 0.09,
    },
    "bullet_impact_flesh.wav": {
        "url": MIXKIT(2153),  # Body punch quick hit
        "mode": "oneshot", "dur": 0.28, "peak": 0.82, "fade_out": 0.07,
    },
    "punch.wav": {
        "url": MIXKIT(2155),  # Impact of a strong punch
        "mode": "oneshot", "dur": 0.38, "peak": 0.88, "fade_out": 0.08,
    },
    "baton_hit.wav": {
        "url": MIXKIT(2150),  # Impact of a blow
        "mode": "oneshot", "dur": 0.42, "peak": 0.86, "fade_out": 0.09,
    },
    "hitmarker.wav": {
        "url": MIXKIT(2857),  # Gear fast lock tap
        "mode": "oneshot", "dur": 0.10, "peak": 0.66, "fade_out": 0.03,
    },
    "explosion.wav": {
        "url": MIXKIT(1705),  # Fuel explosion
        "mode": "oneshot", "dur": 2.4, "peak": 0.96, "fade_out": 0.40,
    },
    "glass_break.wav": {
        "url": MIXKIT(1551),  # Car window breaking
        "mode": "oneshot", "dur": 1.1, "peak": 0.86, "fade_out": 0.20,
    },
    "handcuff.wav": {
        "url": "https://cdn.freesound.org/previews/327/327690_5600514-hq.mp3",  # HANDCUFF CLINK
        "fallback": MIXKIT(2856),
        "mode": "oneshot", "dur": 0.72, "peak": 0.82, "fade_out": 0.12,
    },
    "repair_wrench.wav": {
        "url": "https://cdn.freesound.org/previews/717/717429_15554165-hq.mp3",  # Ratchet Wrench
        "fallback": MIXKIT(817),
        "mode": "oneshot", "dur": 1.05, "peak": 0.80, "fade_out": 0.18,
    },
    "cash_register.wav": {
        "url": MIXKIT(1993),  # Clinking coins
        "mode": "oneshot", "dur": 0.85, "peak": 0.76, "fade_out": 0.16,
    },
    "pickup_cash.wav": {
        "url": MIXKIT(1939),  # Coins handling
        "mode": "oneshot", "dur": 0.55, "peak": 0.74, "fade_out": 0.12,
    },
    "eat_drink.wav": {
        "url": MIXKIT(1307),  # Sip of water
        "mode": "oneshot", "dur": 0.75, "peak": 0.72, "fade_out": 0.14,
    },
    "jump.wav": {
        "url": MIXKIT(1489),  # Air woosh
        "mode": "oneshot", "dur": 0.24, "peak": 0.48, "fade_out": 0.08,
        "af": "lowpass=f=2200",
    },
    "land.wav": {
        "url": MIXKIT(3058),  # Boot stomp
        "mode": "oneshot", "dur": 0.34, "peak": 0.76, "fade_out": 0.08,
    },
    "thunder.wav": {
        "url": MIXKIT(1296),  # Thunder deep rumble
        "mode": "oneshot", "dur": 4.8, "peak": 0.90, "fade_out": 0.80,
    },
    "tram_bell.wav": {
        "url": MIXKIT(931),   # Service bell
        "mode": "oneshot", "dur": 1.1, "peak": 0.76, "fade_out": 0.20,
    },
    "tram_ride_loop.ogg": {
        "url": MIXKIT(3019),  # Slow tram passing
        "mode": "loop", "start": 0.5, "dur": 4.0, "xfade": 0.65, "peak": 0.74, "fmt": "ogg",
    },
    "factory_horn.wav": {
        "url": MIXKIT(1654),  # Distant train horn
        "mode": "oneshot", "dur": 3.4, "peak": 0.78, "fade_out": 0.55,
    },

    # === 6. REAL FOOTSTEPS (INDIVIDUAL SLICES FROM REAL RECORDINGS) ===
    "footstep_asphalt_1.wav": {"url": MIXKIT(542), "mode": "oneshot", "start": 0.0, "dur": 0.26, "peak": 0.62, "fade_out": 0.06, "af": "lowpass=f=2800"},
    "footstep_asphalt_2.wav": {"url": MIXKIT(542), "mode": "oneshot", "start": 0.48, "dur": 0.26, "peak": 0.60, "fade_out": 0.06, "af": "lowpass=f=2600"},
    "footstep_asphalt_3.wav": {"url": MIXKIT(542), "mode": "oneshot", "start": 0.96, "dur": 0.26, "peak": 0.62, "fade_out": 0.06, "af": "lowpass=f=3000"},
    "footstep_concrete_1.wav": {"url": MIXKIT(1269), "mode": "oneshot", "start": 0.0, "dur": 0.28, "peak": 0.62, "fade_out": 0.07},
    "footstep_concrete_2.wav": {"url": MIXKIT(1269), "mode": "oneshot", "start": 0.52, "dur": 0.28, "peak": 0.60, "fade_out": 0.07},
    "footstep_grass_1.wav": {"url": MIXKIT(1920), "mode": "oneshot", "start": 0.0, "dur": 0.30, "peak": 0.58, "fade_out": 0.08},
    "footstep_grass_2.wav": {"url": MIXKIT(1922), "mode": "oneshot", "start": 0.0, "dur": 0.32, "peak": 0.60, "fade_out": 0.08},
    "footstep_grass_3.wav": {"url": MIXKIT(1921), "mode": "oneshot", "start": 0.15, "dur": 0.30, "peak": 0.58, "fade_out": 0.08},
    "footstep_grass_4.wav": {"url": MIXKIT(1921), "mode": "oneshot", "start": 0.65, "dur": 0.30, "peak": 0.58, "fade_out": 0.08},
    "footstep_gravel_1.wav": {"url": MIXKIT(1274), "mode": "oneshot", "start": 0.0, "dur": 0.28, "peak": 0.62, "fade_out": 0.07},
    "footstep_gravel_2.wav": {"url": MIXKIT(1274), "mode": "oneshot", "start": 0.42, "dur": 0.28, "peak": 0.60, "fade_out": 0.07},
    "footstep_gravel_3.wav": {"url": MIXKIT(1274), "mode": "oneshot", "start": 0.85, "dur": 0.28, "peak": 0.62, "fade_out": 0.07},
    "footstep_metal_1.wav": {"url": MIXKIT(752), "mode": "oneshot", "start": 0.0, "dur": 0.28, "peak": 0.64, "fade_out": 0.08},
    "footstep_metal_2.wav": {"url": MIXKIT(835), "mode": "oneshot", "start": 0.0, "dur": 0.28, "peak": 0.60, "fade_out": 0.08},
    "footstep_metal_3.wav": {"url": MIXKIT(3158), "mode": "oneshot", "start": 0.0, "dur": 0.26, "peak": 0.58, "fade_out": 0.08},
}


def download_cached(url: str) -> Path:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    safe = "".join(c if c.isalnum() or c in "._-" else "_" for c in url.split("://", 1)[-1])[-110:]
    path = CACHE_DIR / safe
    if path.exists() and path.stat().st_size > 1024:
        return path
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"})
    with urllib.request.urlopen(req, timeout=25) as r:
        data = r.read()
    if len(data) < 512:
        raise RuntimeError(f"Too small ({len(data)} B): {url}")
    path.write_bytes(data)
    return path


def decode_to_mono_or_stereo(src_path: Path, af: str = "", stereo: bool = False) -> np.ndarray:
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        tmp_wav = Path(tf.name)
    try:
        cmd = [FFMPEG, "-y", "-i", str(src_path), "-vn", "-ar", str(SR), "-ac", "2" if stereo else "1"]
        if af:
            cmd += ["-af", af]
        cmd += ["-c:a", "pcm_s16le", str(tmp_wav)]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f"ffmpeg decode failed: {res.stderr[-300:]}")
        audio, _ = sf.read(str(tmp_wav), dtype="float32", always_2d=False)
        return audio
    finally:
        if tmp_wav.exists():
            tmp_wav.unlink()


def strip_leading_silence(x: np.ndarray, thresh: float = 0.015) -> np.ndarray:
    mag = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    idx = np.where(mag > thresh)[0]
    if len(idx) == 0:
        return x
    start = max(0, int(idx[0]) - int(0.004 * SR))
    return x[start:]


def make_seamless_loop(x: np.ndarray, start_sec: float, dur_sec: float, xfade_sec: float) -> np.ndarray:
    n_start = int(start_sec * SR)
    n_dur = int(dur_sec * SR)
    n_xf = min(int(xfade_sec * SR), n_dur // 3)
    if len(x) < n_start + n_dur + n_xf:
        n_start = 0
    if len(x) < n_dur + n_xf:
        # Tile softly if source clip is shorter than target loop
        reps = int(np.ceil((n_dur + n_xf) / max(1, len(x)))) + 1
        x = np.tile(x, (reps, 1)) if x.ndim == 2 else np.tile(x, reps)
    body = x[n_start : n_start + n_dur].copy()
    tail = x[n_start + n_dur : n_start + n_dur + n_xf].copy()
    if len(tail) == n_xf and n_xf > 16:
        t = np.linspace(0.0, 1.0, n_xf, dtype=np.float32)
        # Equal-power crossfade
        w_in = np.sin(t * np.pi * 0.5)
        w_out = np.cos(t * np.pi * 0.5)
        if body.ndim == 2:
            w_in = w_in[:, None]
            w_out = w_out[:, None]
        body[:n_xf] = body[:n_xf] * w_in + tail * w_out
    return body


def process_and_save(dst_name: str, spec: dict) -> None:
    src_path = None
    last_err = None
    for url in [spec["url"], spec.get("fallback")]:
        if not url:
            continue
        try:
            src_path = download_cached(url)
            break
        except Exception as e:
            last_err = e
    if src_path is None:
        raise RuntimeError(f"Download failed for {dst_name}: {last_err}")

    fmt = spec.get("fmt", "ogg" if dst_name.endswith(".ogg") else "wav")
    stereo = (dst_name in ("sky_wind_loop.ogg", "wanted_star_bass.wav", "wanted_spotted_bass.wav", "wasted_boom.wav", "mission_complete.wav"))
    audio = decode_to_mono_or_stereo(src_path, spec.get("af", ""), stereo=stereo)

    mode = spec.get("mode", "oneshot")
    if mode == "loop":
        out = make_seamless_loop(
            audio,
            float(spec.get("start", 0.2)),
            float(spec.get("dur", 2.8)),
            float(spec.get("xfade", 0.4)),
        )
    else:
        if spec.get("trim", True) and float(spec.get("start", 0.0)) == 0.0:
            audio = strip_leading_silence(audio)
        st = int(float(spec.get("start", 0.0)) * SR)
        if st >= len(audio) - 1024:
            st = 0
        n_max = int(float(spec.get("dur", 1.5)) * SR)
        out = audio[st : st + n_max].copy()
        # Clean micro fade-in + smooth fade-out
        fi = min(int(float(spec.get("fade_in", 0.004)) * SR), len(out) // 4)
        fo = min(int(float(spec.get("fade_out", 0.08)) * SR), len(out) // 2)
        if fi > 4:
            w = np.linspace(0.0, 1.0, fi, dtype=np.float32)
            out[:fi] *= (w[:, None] if out.ndim == 2 else w)
        if fo > 4:
            w = np.linspace(1.0, 0.0, fo, dtype=np.float32)
            out[-fo:] *= (w[:, None] if out.ndim == 2 else w)

    # Normalize to target peak cleanly
    pk = float(np.max(np.abs(out))) if len(out) > 0 else 0.0
    if pk > 1e-5:
        out = out * (float(spec.get("peak", 0.85)) / pk)
    out = np.clip(out, -0.99, 0.99)

    dst = SFX_DIR / dst_name
    if fmt == "ogg":
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
            tmp = Path(tf.name)
        try:
            sf.write(str(tmp), out, SR, subtype="PCM_16")
            cmd = [FFMPEG, "-y", "-i", str(tmp), "-c:a", "libvorbis", "-q:a", "5", str(dst)]
            res = subprocess.run(cmd, capture_output=True, text=True)
            if res.returncode != 0:
                raise RuntimeError(res.stderr[-300:])
        finally:
            if tmp.exists():
                tmp.unlink()
    else:
        sf.write(str(dst), out, SR, subtype="PCM_16")


def main() -> None:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    ok = 0
    failed = []
    for name, spec in SOURCES.items():
        try:
            process_and_save(name, spec)
            sz = (SFX_DIR / name).stat().st_size // 1024
            print(f"[SFX] OK {name:30s} ({sz:4d} KB)")
            ok += 1
        except Exception as e:
            print(f"[SFX] FAIL {name}: {e}")
            failed.append((name, str(e)))
    # Also update legacy car_engine_lvl0..3.ogg with real engine recordings!
    for lvl, src_name in [
        ("car_engine_lvl0.ogg", "car_engine_idle_loop.wav"),
        ("car_engine_lvl1.ogg", "car_engine_mid_loop.wav"),
        ("car_engine_lvl2.ogg", "car_engine_high_loop.wav"),
        ("car_engine_lvl3.ogg", "car_engine_v8_loop.wav"),
    ]:
        src = SFX_DIR / src_name
        dst = SFX_DIR / lvl
        if src.exists():
            subprocess.run([FFMPEG, "-y", "-i", str(src), "-c:a", "libvorbis", "-q:a", "5", str(dst)], capture_output=True)
            print(f"[SFX] Synced legacy {lvl} from {src_name}")
    print(f"[SFX] COMPLETE: {ok}/{len(SOURCES)} real studio/CC0 SFX installed. Failed={len(failed)}")
    if failed:
        for n, err in failed:
            print("  FAILED:", n, err)


if __name__ == "__main__":
    main()
