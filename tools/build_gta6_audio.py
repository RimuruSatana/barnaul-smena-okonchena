"""Studio DSP audio builder for 'Barnaul: Smena Okonchena' — GTA 6 Audio Upgrade.

Generates 44100 Hz 16-bit PCM WAV files into assets/audio/sfx/:
  - GTA 6 Wanted bass drops & detection riser:
      wanted_star_bass.wav, wanted_spotted_bass.wav,
      detection_whoosh_loop.wav, wanted_lockdown_shift.wav
  - Multi-layer RPM car engines, gearbox & tires:
      car_engine_idle_loop.wav, car_engine_mid_loop.wav,
      car_engine_high_loop.wav, car_engine_v8_loop.wav,
      gear_shift_clunk.wav, gear_shift_exhaust_pop.wav,
      tire_roll_asphalt_loop.wav, tire_roll_wet_loop.wav,
      tire_screech_loop.wav, tire_burnout.wav
  - Upgraded foley SFX replacing generic placeholders:
      shotgun_shot.wav, shell_casing.wav, door_car.wav,
      handcuff.wav, repair_wrench.wav, footstep_metal_1..3.wav
"""
import math
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
RNG = np.random.default_rng(20061015)


def save_wav(name: str, data: np.ndarray, peak: float = 0.92) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    x = np.asarray(data, dtype=np.float64)
    x = np.nan_to_num(x, nan=0.0, posinf=0.0, neginf=0.0)
    # Remove DC offset
    x = x - np.mean(x)
    mx = float(np.max(np.abs(x)))
    if mx > 1e-6:
        x = x * (peak / mx)
    pcm = np.clip(x * 32767.0, -32768.0, 32767.0).astype(np.int16)
    path = OUT / name
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print(f"[AUDIO] {name:30s} {len(pcm)/SR:5.2f}s  ({path.stat().st_size // 1024} KB)")


def fft_bandpass(x: np.ndarray, lo_hz: float, hi_hz: float) -> np.ndarray:
    n = len(x)
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    mask = np.ones_like(freqs)
    if lo_hz > 0:
        mask *= 1.0 / (1.0 + (lo_hz / np.maximum(freqs, 1e-3)) ** 4)
    if hi_hz > 0:
        mask *= 1.0 / (1.0 + (freqs / hi_hz) ** 4)
    return np.fft.irfft(spec * mask, n=n)


def pink_noise(n: int) -> np.ndarray:
    white = RNG.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    scale = 1.0 / np.sqrt(np.maximum(freqs, 18.0))
    scale[0] = 0.0
    out = np.fft.irfft(spec * scale, n=n)
    return out / (np.std(out) + 1e-9)


def simple_reverb(x: np.ndarray, mix: float = 0.28, decay: float = 0.45) -> np.ndarray:
    out = x.copy()
    taps = [0.029, 0.047, 0.071, 0.113, 0.167, 0.241]
    n = len(x)
    wet = np.zeros(n, dtype=np.float64)
    for i, d_sec in enumerate(taps):
        d = int(d_sec * SR)
        if d < n:
            g = (decay ** (i + 1)) * 0.72
            wet[d:] += x[: n - d] * g
    wet = fft_bandpass(wet, 40.0, 2600.0)
    return out * (1.0 - mix) + wet * mix


def seamless_loop(x: np.ndarray, xfade_sec: float = 0.18) -> np.ndarray:
    cf = min(int(xfade_sec * SR), len(x) // 4)
    if cf < 16:
        return x
    body = x[:-cf].copy()
    tail = x[-cf:]
    t = np.linspace(0.0, 1.0, cf, endpoint=False)
    fade_in = np.sin(t * math.pi * 0.5)
    fade_out = np.cos(t * math.pi * 0.5)
    body[:cf] = body[:cf] * fade_in + tail * fade_out
    return body


# ---------------------------------------------------------------------------
# 1. GTA 6 WANTED BASS DROPS & DETECTION WHOOSH
# ---------------------------------------------------------------------------

def build_wanted_sounds() -> None:
    # A. wanted_star_bass.wav (1.8s cinematic sub-bass drop + dark brass braam + punch)
    n = int(1.80 * SR)
    t = np.arange(n) / SR
    # Sub drop 96 -> 34 Hz
    f_sub = 34.0 + 62.0 * np.exp(-t * 5.2)
    ph_sub = 2.0 * math.pi * np.cumsum(f_sub) / SR
    sub = np.sin(ph_sub) * np.exp(-t * 1.45)
    sub_harm = np.sin(ph_sub * 2.0) * 0.35 * np.exp(-t * 2.6)
    # Dark cinematic braam chord (52 Hz + 78 Hz + 104 Hz)
    braam = (
        0.45 * np.sin(2.0 * math.pi * 52.0 * t + 0.6 * np.sin(2.0 * math.pi * 1.8 * t))
        + 0.28 * np.sin(2.0 * math.pi * 78.0 * t)
        + 0.18 * np.sin(2.0 * math.pi * 104.0 * t)
    ) * (1.0 - np.exp(-t * 38.0)) * np.exp(-t * 1.75)
    # Tight sub-punch transient
    punch_env = np.exp(-t * 55.0)
    punch = (np.sin(2.0 * math.pi * (175.0 * np.exp(-t * 25.0) + 45.0) * t) + 0.4 * fft_bandpass(RNG.standard_normal(n), 90, 950)) * punch_env
    # Soft attack 4ms
    att = np.minimum(1.0, t / 0.004)
    raw = (sub * 1.35 + sub_harm + braam * 0.75 + punch * 0.85) * att
    sat = np.tanh(raw * 1.65)
    sat = simple_reverb(sat, mix=0.28, decay=0.58)
    sat *= np.minimum(1.0, (1.80 - t) / 0.12)
    save_wav("wanted_star_bass.wav", sat, peak=0.95)

    # B. wanted_spotted_bass.wav (1.25s sharp tense impact + aggressive bass hit)
    n = int(1.25 * SR)
    t = np.arange(n) / SR
    f_hit = 38.0 + 105.0 * np.exp(-t * 9.5)
    ph_hit = 2.0 * math.pi * np.cumsum(f_hit) / SR
    bass = np.sin(ph_hit) * np.exp(-t * 2.2)
    # Metallic alert sting (dissonant cinematic interval)
    sting = (
        0.35 * np.sin(2.0 * math.pi * 116.5 * t)
        + 0.28 * np.sin(2.0 * math.pi * 123.5 * t)
        + 0.22 * np.sin(2.0 * math.pi * 233.0 * t)
    ) * np.exp(-t * 3.8)
    snap = fft_bandpass(RNG.standard_normal(n), 400, 4200) * np.exp(-t * 48.0) * 0.75
    raw = (bass * 1.45 + sting + snap) * np.minimum(1.0, t / 0.003)
    sat = np.tanh(raw * 1.85)
    sat = simple_reverb(sat, mix=0.25, decay=0.50)
    sat *= np.minimum(1.0, (1.25 - t) / 0.10)
    save_wav("wanted_spotted_bass.wav", sat, peak=0.95)

    # C. detection_whoosh_loop.wav (2.6s seamless tense atmospheric whoosh / riser bed)
    n = int(2.8 * SR)
    t = np.arange(n) / SR
    pn = pink_noise(n)
    air_low = fft_bandpass(pn, 110.0, 620.0)
    air_mid = fft_bandpass(pn, 480.0, 2100.0)
    # Subtle swirling whoosh modulation
    mod1 = 0.65 + 0.35 * np.sin(2.0 * math.pi * 1.15 * t)
    mod2 = 0.55 + 0.45 * np.sin(2.0 * math.pi * 2.30 * t + 1.2)
    drone = (
        0.48 * np.sin(2.0 * math.pi * 68.0 * t)
        + 0.24 * np.sin(2.0 * math.pi * 136.0 * t)
        + 0.16 * np.sin(2.0 * math.pi * 204.0 * t)
    ) * (0.75 + 0.25 * np.sin(2.0 * math.pi * 3.0 * t))
    sig = air_low * mod1 * 0.85 + air_mid * mod2 * 0.55 + drone * 0.65
    sig = seamless_loop(sig, 0.25)
    save_wav("detection_whoosh_loop.wav", sig, peak=0.84)

    # D. wanted_lockdown_shift.wav (1.5s deep tension-release sub-downsweep)
    n = int(1.50 * SR)
    t = np.arange(n) / SR
    f = 72.0 * np.exp(-t * 0.72) + 28.0
    ph = 2.0 * math.pi * np.cumsum(f) / SR
    body = (np.sin(ph) + 0.25 * np.sin(ph * 1.5)) * np.sin(np.minimum(1.0, t / 0.08) * math.pi * 0.5) * np.exp(-t * 1.65)
    air = fft_bandpass(pink_noise(n), 140.0, 950.0) * np.exp(-t * 2.8) * 0.32
    sig = simple_reverb(np.tanh((body + air) * 1.3), mix=0.35, decay=0.55)
    sig *= np.minimum(1.0, (1.50 - t) / 0.12)
    save_wav("wanted_lockdown_shift.wav", sig, peak=0.88)


# ---------------------------------------------------------------------------
# 2. MULTI-LAYER CAR ENGINES, GEARBOX & TIRES
# ---------------------------------------------------------------------------

def _synth_engine_loop(base_hz: float, dur: float, harmonics: list, rumble_amt: float, grit: float) -> np.ndarray:
    # Make exact integer cycles for clickless looping
    cycles = max(8, int(round(base_hz * dur)))
    n = int(round((cycles / base_hz) * SR))
    t = np.arange(n) / SR
    # Subtle cylinder firing jitter (cyclic)
    lfo = 0.012 * np.sin(2.0 * math.pi * (2.0 / (n / SR)) * t) + 0.008 * np.sin(2.0 * math.pi * (5.0 / (n / SR)) * t)
    ph = 2.0 * math.pi * base_hz * t + lfo
    sig = np.zeros(n, dtype=np.float64)
    for mult, amp in harmonics:
        sig += amp * np.sin(ph * mult)
    # Add shaped combustion pulse + exhaust noise
    pulse = np.tanh(sig * grit)
    exhaust = fft_bandpass(pink_noise(n), base_hz * 1.2, min(4200.0, base_hz * 16.0))
    # Modulate exhaust noise by cylinder firing envelope
    fire_env = 0.65 + 0.35 * np.sin(ph * 2.0)
    out = pulse * 0.78 + exhaust * fire_env * rumble_amt
    out = fft_bandpass(out, 32.0, 4400.0)
    return seamless_loop(out, 0.22)


def build_vehicle_sounds() -> None:
    # Warm 4-cyl idle (32 Hz firing ~ 960 RPM)
    idle = _synth_engine_loop(
        32.0, 3.0,
        [(0.5, 0.45), (1.0, 1.0), (1.5, 0.32), (2.0, 0.72), (3.0, 0.44), (4.0, 0.26), (6.0, 0.12)],
        rumble_amt=0.22, grit=1.65,
    )
    save_wav("car_engine_idle_loop.wav", idle, peak=0.86)

    # Rich mid-range roar (~2800 RPM -> 92 Hz firing)
    mid = _synth_engine_loop(
        76.0, 2.8,
        [(0.5, 0.36), (1.0, 1.0), (1.5, 0.40), (2.0, 0.84), (3.0, 0.52), (4.0, 0.36), (5.0, 0.22), (6.0, 0.14)],
        rumble_amt=0.30, grit=2.15,
    )
    save_wav("car_engine_mid_loop.wav", mid, peak=0.88)

    # High-RPM sport pull (~5200 RPM -> 148 Hz firing)
    high = _synth_engine_loop(
        138.0, 2.6,
        [(0.5, 0.28), (1.0, 1.0), (1.5, 0.45), (2.0, 0.88), (3.0, 0.62), (4.0, 0.44), (5.0, 0.28), (7.0, 0.16)],
        rumble_amt=0.34, grit=2.45,
    )
    save_wav("car_engine_high_loop.wav", high, peak=0.88)

    # Deep V8 rumble (SUV / OMON)
    v8 = _synth_engine_loop(
        44.0, 3.0,
        [(0.5, 0.68), (0.75, 0.32), (1.0, 1.0), (1.5, 0.56), (2.0, 0.74), (2.5, 0.30), (3.0, 0.42), (4.0, 0.24)],
        rumble_amt=0.36, grit=2.20,
    )
    save_wav("car_engine_v8_loop.wav", v8, peak=0.90)

    # Gear shift mechanical clunk (2-stage tactile click: disengage + engage)
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n, dtype=np.float64)
    for delay, f1, f2, amp in [(0.012, 340.0, 1450.0, 0.72), (0.092, 240.0, 1120.0, 1.0)]:
        dt = np.maximum(0.0, t - delay)
        mask = (t >= delay).astype(np.float64)
        clunk = (
            np.sin(2.0 * math.pi * f1 * dt) * np.exp(-dt * 42.0)
            + 0.45 * np.sin(2.0 * math.pi * f2 * dt) * np.exp(-dt * 95.0)
            + 0.35 * fft_bandpass(RNG.standard_normal(n), 300, 2800) * np.exp(-dt * 68.0)
        ) * mask * amp
        sig += clunk
    save_wav("gear_shift_clunk.wav", np.tanh(sig * 1.4), peak=0.84)

    # Exhaust pop / burble on upshift under throttle
    n = int(0.36 * SR)
    t = np.arange(n) / SR
    pop1 = (np.sin(2.0 * math.pi * (115.0 * np.exp(-t * 18.0) + 45.0) * t) + 0.55 * fft_bandpass(RNG.standard_normal(n), 80, 1100)) * np.exp(-t * 22.0)
    dt2 = np.maximum(0.0, t - 0.085)
    pop2 = (np.sin(2.0 * math.pi * 82.0 * dt2) + 0.45 * fft_bandpass(RNG.standard_normal(n), 70, 850)) * np.exp(-dt2 * 26.0) * (t >= 0.085)
    sig = simple_reverb(np.tanh((pop1 + pop2 * 0.65) * 1.8), mix=0.22, decay=0.40)
    save_wav("gear_shift_exhaust_pop.wav", sig, peak=0.88)

    # Tire rolling road noise (dry asphalt)
    n = int(3.2 * SR)
    pn = pink_noise(n)
    tread = fft_bandpass(pn, 95.0, 820.0) * 0.85 + fft_bandpass(RNG.standard_normal(n), 800.0, 2600.0) * 0.22
    t = np.arange(n) / SR
    tread *= 0.88 + 0.12 * np.sin(2.0 * math.pi * 7.5 * t)
    save_wav("tire_roll_asphalt_loop.wav", seamless_loop(tread, 0.25), peak=0.78)

    # Tire rolling on wet asphalt (water hiss + spray)
    n = int(3.2 * SR)
    pn = pink_noise(n)
    spray = fft_bandpass(RNG.standard_normal(n), 950.0, 6200.0) * 0.68 + fft_bandpass(pn, 140.0, 950.0) * 0.60
    t = np.arange(n) / SR
    spray *= 0.86 + 0.14 * np.sin(2.0 * math.pi * 4.2 * t)
    save_wav("tire_roll_wet_loop.wav", seamless_loop(spray, 0.25), peak=0.80)

    # Natural multi-resonance tire screech (stick-slip drift)
    n = int(2.8 * SR)
    t = np.arange(n) / SR
    vib = 1.0 + 0.025 * np.sin(2.0 * math.pi * 6.5 * t) + 0.015 * np.sin(2.0 * math.pi * 13.0 * t)
    ph1 = 2.0 * math.pi * np.cumsum(740.0 * vib) / SR
    ph2 = 2.0 * math.pi * np.cumsum(1110.0 * (1.0 - 0.018 * np.sin(2.0 * math.pi * 5.2 * t))) / SR
    ph3 = 2.0 * math.pi * np.cumsum(1580.0 * vib) / SR
    squeal = (0.55 * np.sin(ph1) + 0.42 * np.sin(ph2) + 0.22 * np.sin(ph3))
    grit_n = fft_bandpass(RNG.standard_normal(n), 550.0, 2800.0)
    screech = np.tanh((squeal * (0.65 + 0.35 * grit_n) + grit_n * 0.42) * 1.5)
    screech = fft_bandpass(screech, 420.0, 3200.0)
    save_wav("tire_screech_loop.wav", seamless_loop(screech, 0.22), peak=0.82)

    # Short aggressive launch burnout chirp
    n = int(0.85 * SR)
    t = np.arange(n) / SR
    env = np.sin(np.minimum(1.0, t / 0.06) * math.pi * 0.5) * np.exp(-np.maximum(0.0, t - 0.15) * 3.4)
    f_b = 640.0 + 260.0 * np.sin(2.0 * math.pi * 2.2 * t)
    ph_b = 2.0 * math.pi * np.cumsum(f_b) / SR
    burn = (np.sin(ph_b) * 0.55 + np.sin(ph_b * 1.48) * 0.35 + fft_bandpass(RNG.standard_normal(n), 500, 3200) * 0.55) * env
    save_wav("tire_burnout.wav", np.tanh(burn * 1.6), peak=0.86)


# ---------------------------------------------------------------------------
# 3. UPGRADED FOLEY SFX (CLOSING MISSING_AUDIO.md)
# ---------------------------------------------------------------------------

def build_upgraded_foley() -> None:
    # 12-gauge sawn-off shotgun boom (crack + sub blast + urban echo)
    n = int(1.15 * SR)
    t = np.arange(n) / SR
    crack = fft_bandpass(RNG.standard_normal(n), 280.0, 7500.0) * np.exp(-t * 34.0) * 1.4
    boom = np.sin(2.0 * math.pi * (145.0 * np.exp(-t * 16.0) + 42.0) * t) * np.exp(-t * 7.5) * 1.35
    tail = fft_bandpass(pink_noise(n), 90.0, 1400.0) * np.exp(-t * 4.2) * 0.75
    sg = simple_reverb(np.tanh((crack + boom + tail) * 1.9), mix=0.35, decay=0.58)
    sg *= np.minimum(1.0, (1.15 - t) / 0.08)
    save_wav("shotgun_shot.wav", sg, peak=0.95)

    # Brass shell casing 3-bounce clink on asphalt
    n = int(0.65 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n, dtype=np.float64)
    for delay, amp in [(0.01, 1.0), (0.16, 0.62), (0.28, 0.36), (0.37, 0.20)]:
        dt = np.maximum(0.0, t - delay)
        m = (t >= delay).astype(np.float64)
        ping = (
            np.sin(2.0 * math.pi * 4320.0 * dt) * np.exp(-dt * 42.0)
            + 0.72 * np.sin(2.0 * math.pi * 6890.0 * dt) * np.exp(-dt * 55.0)
            + 0.45 * np.sin(2.0 * math.pi * 9420.0 * dt) * np.exp(-dt * 72.0)
        ) * m * amp
        sig += ping
    save_wav("shell_casing.wav", sig, peak=0.80)

    # Heavy VAZ-2109 car door slam (latch click + hollow metal thud)
    n = int(0.42 * SR)
    t = np.arange(n) / SR
    thud = np.sin(2.0 * math.pi * (128.0 * np.exp(-t * 14.0) + 58.0) * t) * np.exp(-t * 18.0) * 1.25
    latch = fft_bandpass(RNG.standard_normal(n), 900.0, 4800.0) * np.exp(-t * 75.0) * 0.85
    dt2 = np.maximum(0.0, t - 0.032)
    rattle = fft_bandpass(RNG.standard_normal(n), 320.0, 1900.0) * np.exp(-dt2 * 36.0) * (t >= 0.032) * 0.55
    save_wav("door_car.wav", np.tanh((thud + latch + rattle) * 1.5), peak=0.90)

    # Steel handcuffs 4-click ratchet
    n = int(0.48 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n, dtype=np.float64)
    for i, d in enumerate([0.02, 0.095, 0.165, 0.235]):
        dt = np.maximum(0.0, t - d)
        m = (t >= d).astype(np.float64)
        clk = (
            np.sin(2.0 * math.pi * (3100.0 + i * 140.0) * dt) * np.exp(-dt * 120.0)
            + 0.6 * np.sin(2.0 * math.pi * 5450.0 * dt) * np.exp(-dt * 140.0)
            + 0.4 * fft_bandpass(RNG.standard_normal(n), 2000, 7500) * np.exp(-dt * 180.0)
        ) * m
        sig += clk
    save_wav("handcuff.wav", sig, peak=0.86)

    # Ratchet wrench repair sound in STO
    n = int(0.75 * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n, dtype=np.float64)
    for i in range(7):
        d = 0.04 + i * 0.072
        dt = np.maximum(0.0, t - d)
        m = (t >= d).astype(np.float64)
        tick = (
            np.sin(2.0 * math.pi * 2450.0 * dt) * np.exp(-dt * 130.0)
            + 0.5 * np.sin(2.0 * math.pi * 4150.0 * dt) * np.exp(-dt * 160.0)
            + 0.35 * fft_bandpass(RNG.standard_normal(n), 1500, 6000) * np.exp(-dt * 190.0)
        ) * m * (0.75 + 0.25 * (i % 2))
        sig += tick
    save_wav("repair_wrench.wav", sig, peak=0.84)

    # Metal footsteps (factory floor / New Bridge)
    for idx in range(1, 4):
        n = int(0.28 * SR)
        t = np.arange(n) / SR
        f0 = 195.0 + idx * 18.0
        clank = (
            np.sin(2.0 * math.pi * f0 * t) * np.exp(-t * 24.0)
            + 0.55 * np.sin(2.0 * math.pi * (f0 * 2.71) * t) * np.exp(-t * 36.0)
            + 0.30 * np.sin(2.0 * math.pi * (f0 * 5.13) * t) * np.exp(-t * 52.0)
            + 0.45 * fft_bandpass(RNG.standard_normal(n), 250, 3200) * np.exp(-t * 48.0)
        )
        save_wav(f"footstep_metal_{idx}.wav", np.tanh(clank * 1.3), peak=0.82)


if __name__ == "__main__":
    build_wanted_sounds()
    build_vehicle_sounds()
    build_upgraded_foley()
    print("[AUDIO] All GTA 6 SFX & multi-layer vehicle audio built successfully!")
