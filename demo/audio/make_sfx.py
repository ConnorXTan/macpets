"""Synthesise the demo's sound effects into public/audio/sfx/.

Soft, short and "Apple-cute": sine blips, filtered noise and bell partials,
no samples. Every file is 48 kHz 16-bit mono, peak-normalised to -6 dBFS,
DC-free, with a short fade at both ends so nothing clicks.

    cd demo/audio
    python3 -m venv .venv && .venv/bin/pip install numpy
    .venv/bin/python make_sfx.py
"""

from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

SR = 48_000
PEAK_DBFS = -6.0
OUT = Path(__file__).resolve().parent.parent / "public" / "audio" / "sfx"

rng = np.random.default_rng(7)


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def phase(freq: np.ndarray | float, n: int) -> np.ndarray:
    """Phase of a (possibly gliding) oscillator, so sweeps stay continuous."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return 2 * np.pi * np.cumsum(f) / SR


def attack_decay(n: int, attack: float, tau: float) -> np.ndarray:
    """Raised-cosine attack into an exponential decay."""
    t = np.arange(n) / SR
    a = max(1, int(attack * SR))
    env = np.exp(-np.maximum(t - attack, 0) / tau)
    env[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    return env


def one_pole_lowpass(x: np.ndarray, cutoff: np.ndarray | float) -> np.ndarray:
    """A one-pole low-pass whose cutoff can move per sample."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y


def svf_bandpass(x: np.ndarray, cutoff: np.ndarray, q: float) -> np.ndarray:
    """Chamberlin state-variable band-pass with a moving centre frequency."""
    f = 2 * np.sin(np.pi * np.minimum(cutoff, SR / 6) / SR)
    damp = 1 / q
    low = band = 0.0
    y = np.empty_like(x)
    for i in range(len(x)):
        high = x[i] - low - damp * band
        band += f[i] * high
        low += f[i] * band
        y[i] = band
    return y


def finish(x: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.02) -> np.ndarray:
    """Remove DC, fade both ends, and normalise the peak to PEAK_DBFS."""
    x = x - np.mean(x)
    n_in, n_out = int(fade_in * SR), int(fade_out * SR)
    x[:n_in] *= np.sin(np.linspace(0, np.pi / 2, n_in)) ** 2
    x[-n_out:] *= np.cos(np.linspace(0, np.pi / 2, n_out)) ** 2
    return x / np.max(np.abs(x)) * 10 ** (PEAK_DBFS / 20)


def write(name: str, x: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    pcm = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    peak = 20 * np.log10(np.max(np.abs(pcm)) / 32767)
    print(f"{name:8s} {len(x) / SR:5.2f} s  peak {peak:5.1f} dBFS  dc {np.mean(pcm) / 32767:+.5f}")


# --- the sounds -------------------------------------------------------------


def pop(base: float) -> np.ndarray:
    """A bubble: a sine that chirps up as it pops, gone in ~80 ms."""
    t = t_axis(0.16)
    freq = base * (1 + 0.55 * (1 - np.exp(-t / 0.018)))
    p = phase(freq, len(t))
    tone = np.sin(p) + 0.18 * np.sin(2 * p) * np.exp(-t / 0.012)
    return finish(tone * attack_decay(len(t), 0.003, 0.032), fade_in=0.001, fade_out=0.03)


def whoosh() -> np.ndarray:
    """Air moving past: band-passed noise whose centre swoops up then down."""
    t = t_axis(0.55)
    u = t / t[-1]
    centre = 350 + 1900 * np.sin(np.pi * u**0.8) ** 2
    noise = rng.standard_normal(len(t))
    body = svf_bandpass(noise, centre, q=1.4)
    body = one_pole_lowpass(body, 5200)
    # Rises over 60 %, falls away over the rest.
    env = np.where(u < 0.6, np.sin(np.pi / 2 * u / 0.6) ** 2, np.cos(np.pi / 2 * np.clip((u - 0.6) / 0.4, 0, 1)) ** 1.6)
    return finish(body * env, fade_in=0.01, fade_out=0.04)


def click() -> np.ndarray:
    """A trackpad tick: a 2 ms noise tap plus a tiny high blip."""
    t = t_axis(0.04)
    tap = one_pole_lowpass(rng.standard_normal(len(t)), 6000) * np.exp(-t / 0.0015)
    blip = np.sin(phase(2600, len(t))) * np.exp(-t / 0.004) * 0.6
    return finish(tap + blip, fade_in=0.0005, fade_out=0.01)


def bell(freq: float, n: int, tau: float, attack: float = 0.004) -> np.ndarray:
    """A soft bell: fundamental, octave and a faint inharmonic shimmer partial."""
    t = np.arange(n) / SR
    tone = (
        np.sin(phase(freq, n))
        + 0.28 * np.sin(phase(2 * freq, n)) * np.exp(-t / (tau * 0.5))
        + 0.08 * np.sin(phase(3.01 * freq, n)) * np.exp(-t / (tau * 0.3))
        + 0.05 * np.sin(phase(4.2 * freq, n)) * np.exp(-t / (tau * 0.15))
    )
    return tone * attack_decay(n, attack, tau)


def shimmer() -> np.ndarray:
    """A harp-like run up a major pentatonic, over a faint airy swell."""
    t = t_axis(0.95)
    n = len(t)
    out = np.zeros(n)
    # C6 major pentatonic, two octaves.
    steps = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]
    notes = [1046.5 * 2 ** (s / 12) for s in steps]
    for i, f in enumerate(notes):
        start = int((0.03 + 0.062 * i) * SR)
        length = n - start
        out[start:] += bell(f, length, tau=0.16, attack=0.003) * (0.55 + 0.45 * i / len(notes))
    air = svf_bandpass(rng.standard_normal(n), np.full(n, 7000.0), q=0.9)
    u = t / t[-1]
    out += 0.06 * air / np.std(air) * np.sin(np.pi * np.clip(u / 0.85, 0, 1)) ** 2
    return finish(out, fade_in=0.004, fade_out=0.08)


def chime() -> np.ndarray:
    """Warm two-note chime, a major third (C5 then E5), long soft tail."""
    t = t_axis(2.4)
    n = len(t)
    out = np.zeros(n)
    for f, at, gain in ((523.25, 0.0, 1.0), (659.25, 0.13, 0.85)):
        start = int(at * SR)
        out[start:] += gain * bell(f, n - start, tau=0.7, attack=0.012)
    # Soften the top end so it's warm rather than glassy.
    out = one_pole_lowpass(out, 3800)
    return finish(out, fade_in=0.004, fade_out=0.3)


def dim() -> np.ndarray:
    """A low soft "thup": a sine falling 190 -> 60 Hz with a puff of air."""
    t = t_axis(0.5)
    n = len(t)
    freq = 60 + 130 * np.exp(-t / 0.07)
    body = np.sin(phase(freq, n)) * attack_decay(n, 0.008, 0.11)
    puff = one_pole_lowpass(rng.standard_normal(n), 500) * attack_decay(n, 0.004, 0.035) * 0.9
    return finish(body + puff, fade_in=0.004, fade_out=0.08)


def main() -> None:
    for i, base in enumerate((620.0, 740.0, 880.0), start=1):
        write(f"pop{i}", pop(base))
    write("whoosh", whoosh())
    write("click", click())
    write("shimmer", shimmer())
    write("chime", chime())
    write("dim", dim())


if __name__ == "__main__":
    main()
