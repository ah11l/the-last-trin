"""Generate original atmospheric WAV audio assets for THE LAST TRAIN using offline DSP synthesis."""
from pathlib import Path
import wave
import numpy as np
from scipy.signal import butter, filtfilt

ROOT = Path(__file__).resolve().parents[1] / "assets" / "audio"
ROOT.mkdir(parents=True, exist_ok=True)
SR = 22050
RNG = np.random.default_rng(20261205)


def save_wav(filename: str, samples: np.ndarray, sr: int = SR) -> None:
    peak = float(np.max(np.abs(samples))) if samples.size else 1.0
    if peak > 0.96:
        samples = samples * (0.96 / peak)
    pcm = np.clip(samples * 32767.0, -32767, 32767).astype(np.int16)
    out = ROOT / filename
    with wave.open(str(out), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def lowpass(sig: np.ndarray, cutoff_hz: float, order: int = 3) -> np.ndarray:
    b, a = butter(order, min(cutoff_hz / (SR * 0.5), 0.95), btype="low")
    return filtfilt(b, a, sig)


def bandpass(sig: np.ndarray, lo_hz: float, hi_hz: float, order: int = 2) -> np.ndarray:
    b, a = butter(order, [max(lo_hz / (SR * 0.5), 0.002), min(hi_hz / (SR * 0.5), 0.95)], btype="band")
    return filtfilt(b, a, sig)


def add_simple_reverb(sig: np.ndarray, delays_ms=(37, 61, 97, 143), decays=(0.42, 0.31, 0.22, 0.14)) -> np.ndarray:
    out = sig.copy()
    for d_ms, dec in zip(delays_ms, decays):
        shift = int(SR * d_ms / 1000.0)
        if shift < out.size:
            out[shift:] += sig[:-shift] * dec
    return out


def make_train_ambience() -> None:
    # Seamless 12-second loopable dark nocturnal train-station ambience
    dur = 12.0
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    # Integer-cycle harmonics so loop boundary is phase-continuous
    base_f = 55.0  # A1
    drone = (
        0.24 * np.sin(2.0 * np.pi * base_f * t)
        + 0.14 * np.sin(2.0 * np.pi * (base_f * 1.5) * t)
        + 0.09 * np.sin(2.0 * np.pi * (base_f * 2.0) * t)
        + 0.06 * np.sin(2.0 * np.pi * (base_f * 3.0) * t + 0.5 * np.sin(2.0 * np.pi * (2.0 / dur) * t))
    )
    # Slow breathing LFO (exact cycles over 12s)
    lfo = 0.78 + 0.22 * np.sin(2.0 * np.pi * (1.0 / dur) * t)
    drone *= lfo

    # Filtered night wind / distant fog air (cross-faded for seamless looping)
    raw_noise = RNG.normal(0.0, 1.0, n + SR)
    wind = bandpass(raw_noise, 90.0, 420.0, order=2) * 0.18
    fade_len = SR // 2
    wind_loop = wind[:n].copy()
    ramp = np.linspace(0.0, 1.0, fade_len)
    wind_loop[:fade_len] = wind_loop[:fade_len] * ramp + wind[n:n + fade_len] * (1.0 - ramp)

    # Distant rhythmic rail pulse every 1.5 seconds (8 beats in 12s)
    clack = np.zeros(n, dtype=np.float64)
    for beat in range(8):
        for offset_s, amp in [(0.0, 0.14), (0.22, 0.09)]:
            idx = int((beat * 1.5 + offset_s) * SR) % n
            burst_len = int(0.09 * SR)
            tt = np.arange(burst_len) / SR
            pulse = np.sin(2.0 * np.pi * 125.0 * tt) * np.exp(-tt * 38.0) * amp
            end = min(n, idx + burst_len)
            clack[idx:end] += pulse[:end - idx]
    clack = lowpass(clack, 340.0)

    mix = (drone + wind_loop + clack) * 0.62
    save_wav("train_ambience.wav", mix)


def make_chime(filename: str, dur: float, notes: list[float], attack: float = 0.02, decay: float = 2.4, bright: float = 0.35) -> None:
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    for idx, freq in enumerate(notes):
        delay = idx * 0.065
        mask = t >= delay
        tt = np.where(mask, t - delay, 0.0)
        env = np.where(mask, np.minimum(1.0, tt / attack) * np.exp(-tt * decay), 0.0)
        tone = (
            np.sin(2.0 * np.pi * freq * tt)
            + bright * 0.45 * np.sin(2.0 * np.pi * freq * 2.0 * tt)
            + bright * 0.20 * np.sin(2.0 * np.pi * freq * 3.01 * tt)
        )
        sig += tone * env / (1.0 + idx * 0.28)
    sig = add_simple_reverb(sig * 0.36)
    save_wav(filename, sig)


def make_footstep_stone() -> None:
    dur = 0.22
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    noise = RNG.normal(0.0, 1.0, n)
    grit = bandpass(noise, 450.0, 2600.0) * np.exp(-t * 36.0) * 0.42
    thud = np.sin(2.0 * np.pi * (115.0 - 45.0 * t / dur) * t) * np.exp(-t * 28.0) * 0.55
    save_wav("footstep_stone.wav", (grit + thud) * 0.65)


def make_footstep_water() -> None:
    dur = 0.32
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    noise = RNG.normal(0.0, 1.0, n)
    splash = bandpass(noise, 700.0, 4200.0) * np.minimum(1.0, t / 0.015) * np.exp(-t * 14.0) * 0.52
    droplet = np.sin(2.0 * np.pi * (520.0 + 380.0 * t) * t) * np.exp(-t * 22.0) * 0.16
    save_wav("footstep_water.wav", (splash + droplet) * 0.65)


def make_ui_click() -> None:
    dur = 0.12
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    click = (
        0.42 * np.sin(2.0 * np.pi * 880.0 * t) * np.exp(-t * 52.0)
        + 0.28 * np.sin(2.0 * np.pi * 1320.0 * t) * np.exp(-t * 68.0)
    )
    save_wav("ui_click.wav", click * 0.7)


if __name__ == "__main__":
    make_train_ambience()
    make_chime("echo_discovery.wav", 1.5, [523.25, 659.25, 783.99, 1046.5], attack=0.015, decay=2.6, bright=0.45)
    make_chime("chapter_transition.wav", 2.4, [146.83, 220.0, 293.66, 440.0], attack=0.08, decay=1.4, bright=0.25)
    make_chime("ending_free.wav", 3.4, [261.63, 329.63, 392.0, 523.25, 659.25], attack=0.12, decay=1.0, bright=0.45)
    make_chime("ending_loop.wav", 3.4, [146.83, 174.61, 220.0, 277.18, 329.63], attack=0.14, decay=0.95, bright=0.22)
    make_chime("ending_takeover.wav", 3.4, [130.81, 196.0, 233.08, 311.13, 392.0], attack=0.10, decay=1.05, bright=0.35)
    make_footstep_stone()
    make_footstep_water()
    make_ui_click()
    print("Generated 9 original WAV audio assets in", ROOT)
