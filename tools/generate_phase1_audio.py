#!/usr/bin/env python3
"""Generate warm, cozy synthesized placeholder WAVs for Phase 1 audio wiring.

All outputs are 16-bit mono PCM WAV files (44.1 kHz) crafted with soft
envelopes, gentle harmonics, and seamless loop crossfades so the game feels
pleasant immediately while keeping every file easy to swap for final audio.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
ROOT = Path(__file__).resolve().parent.parent / "assets" / "audio"


def _write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.85 / peak if peak > 0.85 else 1.0
    pcm = bytearray()
    for s in samples:
        clamped = max(-1.0, min(1.0, s * scale))
        pcm.extend(struct.pack("<h", int(clamped * 32767)))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(pcm))


def _lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out: list[float] = []
    prev = 0.0
    for s in samples:
        prev = prev + alpha * (s - prev)
        out.append(prev)
    return out


def _env_ad(t: float, duration: float, attack: float = 0.008) -> float:
    if t < 0.0 or t > duration:
        return 0.0
    if t < attack:
        return t / max(attack, 1e-6)
    rem = max(0.0, 1.0 - (t - attack) / max(duration - attack, 1e-6))
    return rem * rem


def _make_seamless_loop(samples: list[float], fade_sec: float = 0.35) -> list[float]:
    fade_n = min(int(fade_sec * SAMPLE_RATE), len(samples) // 4)
    if fade_n <= 0:
        return samples
    body_len = len(samples) - fade_n
    out = samples[:body_len]
    for i in range(fade_n):
        w = i / float(fade_n)
        out[i] = out[i] * w + samples[body_len + i] * (1.0 - w)
    return out


def _tone_pluck(freq: float, dur: float, amp: float = 0.45) -> list[float]:
    n = int(dur * SAMPLE_RATE)
    out: list[float] = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * (6.5 / max(dur, 0.05))) * min(1.0, t / 0.006)
        s = (
            math.sin(2.0 * math.pi * freq * t) * 0.72
            + math.sin(2.0 * math.pi * freq * 2.0 * t) * 0.20
            + math.sin(2.0 * math.pi * freq * 3.0 * t) * 0.08
        )
        out.append(s * env * amp)
    return out


def _mix_into(buf: list[float], src: list[float], start_sec: float, gain: float = 1.0) -> None:
    start_idx = int(start_sec * SAMPLE_RATE)
    for i, s in enumerate(src):
        idx = start_idx + i
        if 0 <= idx < len(buf):
            buf[idx] += s * gain


# --- UI Sounds ---

def gen_ui_panel_open() -> list[float]:
    dur = 0.14
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 360.0 + 260.0 * (t / dur)
        env = _env_ad(t, dur, 0.006)
        s = math.sin(2.0 * math.pi * freq * t) * 0.65 + math.sin(4.0 * math.pi * freq * t) * 0.18
        out.append(s * env * 0.35)
    return _lowpass(out, 2400.0)


def gen_ui_panel_close() -> list[float]:
    dur = 0.13
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 480.0 - 210.0 * (t / dur)
        env = _env_ad(t, dur, 0.006)
        s = math.sin(2.0 * math.pi * freq * t) * 0.7 + math.sin(4.0 * math.pi * freq * t) * 0.14
        out.append(s * env * 0.32)
    return _lowpass(out, 2000.0)


def gen_ui_page_turn() -> list[float]:
    rng = random.Random(101)
    dur = 0.22
    n = int(dur * SAMPLE_RATE)
    raw = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # Soft double-swoosh parchment envelope
        env = math.sin(math.pi * t / dur) ** 1.6 * (0.75 + 0.25 * math.sin(2.0 * math.pi * 9.0 * t))
        raw.append(rng.uniform(-1.0, 1.0) * env * 0.35)
    lp = _lowpass(raw, 1800.0)
    hp_sub = _lowpass(raw, 350.0)
    return [(a - b) * 0.75 for a, b in zip(lp, hp_sub)]


# --- World SFX ---

def gen_harvest_pop() -> list[float]:
    dur = 0.16
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # Gentle upward bubble/pop pitch glide
        freq = 390.0 * (2.0 ** (0.85 * min(t / 0.09, 1.0)))
        env = _env_ad(t, dur, 0.004)
        s = math.sin(2.0 * math.pi * freq * t) * 0.8 + math.sin(4.0 * math.pi * freq * t) * 0.15
        out.append(s * env * 0.45)
    return _lowpass(out, 3200.0)


def gen_plant_rustle() -> list[float]:
    rng = random.Random(202)
    dur = 0.18
    n = int(dur * SAMPLE_RATE)
    raw = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = _env_ad(t, dur, 0.012)
        thump = math.sin(2.0 * math.pi * (170.0 - 50.0 * t / dur) * t) * 0.35
        noise = rng.uniform(-1.0, 1.0) * 0.55
        raw.append((thump + noise) * env * 0.42)
    return _lowpass(raw, 1400.0)


def gen_build_thud() -> list[float]:
    rng = random.Random(303)
    dur = 0.19
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = _env_ad(t, dur, 0.004)
        freq = 155.0 * math.exp(-t * 9.0) + 65.0
        wood_knock = math.sin(2.0 * math.pi * freq * t) * 0.78
        warm_tap = math.sin(2.0 * math.pi * 290.0 * t) * math.exp(-t * 28.0) * 0.25
        dust = rng.uniform(-1.0, 1.0) * math.exp(-t * 24.0) * 0.15
        out.append((wood_knock + warm_tap + dust) * env * 0.55)
    return _lowpass(out, 1100.0)


def gen_delete_refund() -> list[float]:
    dur = 0.28
    buf = [0.0] * int(dur * SAMPLE_RATE)
    _mix_into(buf, _tone_pluck(523.25, 0.16, 0.36), 0.0)    # C5
    _mix_into(buf, _tone_pluck(659.25, 0.20, 0.38), 0.075)  # E5
    return _lowpass(buf, 3400.0)


def gen_footstep_grass() -> list[float]:
    rng = random.Random(404)
    dur = 0.095
    n = int(dur * SAMPLE_RATE)
    raw = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = _env_ad(t, dur, 0.01)
        raw.append(rng.uniform(-1.0, 1.0) * env * 0.24)
    lp = _lowpass(raw, 1150.0)
    sub = _lowpass(raw, 220.0)
    return [(a - 0.5 * b) * 0.75 for a, b in zip(lp, sub)]


def gen_footstep_wood() -> list[float]:
    rng = random.Random(505)
    dur = 0.085
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = _env_ad(t, dur, 0.003)
        tap = math.sin(2.0 * math.pi * (210.0 - 65.0 * t / dur) * t) * 0.65
        grain = rng.uniform(-1.0, 1.0) * math.exp(-t * 35.0) * 0.18
        out.append((tap + grain) * env * 0.28)
    return _lowpass(out, 1400.0)


def gen_dialogue_blip() -> list[float]:
    dur = 0.055
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = _env_ad(t, dur, 0.005)
        freq = 440.0 + 45.0 * math.sin(math.pi * t / dur)
        s = math.sin(2.0 * math.pi * freq * t) * 0.8 + math.sin(4.0 * math.pi * freq * t) * 0.12
        out.append(s * env * 0.22)
    return _lowpass(out, 1900.0)


def gen_quest_complete() -> list[float]:
    dur = 0.95
    buf = [0.0] * int(dur * SAMPLE_RATE)
    # Warm C major pentatonic arpeggio: C5 -> E5 -> G5 -> C6
    notes = [
        (523.25, 0.00, 0.35, 0.32),
        (659.25, 0.11, 0.38, 0.34),
        (783.99, 0.22, 0.42, 0.36),
        (1046.50, 0.34, 0.58, 0.40),
    ]
    for freq, start, note_dur, amp in notes:
        _mix_into(buf, _tone_pluck(freq, note_dur, amp), start)
        _mix_into(buf, _tone_pluck(freq * 0.5, note_dur, amp * 0.28), start)
    return _lowpass(buf, 4000.0)


def gen_mouse_deposit() -> list[float]:
    dur = 0.14
    buf = [0.0] * int(dur * SAMPLE_RATE)
    _mix_into(buf, _tone_pluck(783.99, 0.07, 0.22), 0.0)    # G5
    _mix_into(buf, _tone_pluck(987.77, 0.09, 0.24), 0.045)  # B5
    return _lowpass(buf, 3200.0)


# --- Seamless Ambience Loops ---

def gen_meadow_breeze() -> list[float]:
    rng = random.Random(606)
    dur = 8.4
    n = int(dur * SAMPLE_RATE)
    raw = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # Slow gentle breeze swell
        swell = 0.65 + 0.35 * math.sin(2.0 * math.pi * t / 4.0)
        raw.append(rng.uniform(-1.0, 1.0) * swell * 0.16)
    breeze = _lowpass(_lowpass(raw, 520.0), 420.0)

    # Add 2 very soft distant meadow bird chirps
    for start_t, base_f in [(1.8, 1760.0), (5.4, 1980.0)]:
        chirp_n = int(0.16 * SAMPLE_RATE)
        chirp = []
        for j in range(chirp_n):
            tj = j / SAMPLE_RATE
            f = base_f + 320.0 * math.sin(math.pi * tj / 0.16)
            e = math.sin(math.pi * tj / 0.16) ** 2
            chirp.append(math.sin(2.0 * math.pi * f * tj) * e * 0.045)
        _mix_into(breeze, chirp, start_t)

    return _make_seamless_loop(breeze, 0.4)


def gen_stream_water() -> list[float]:
    rng = random.Random(707)
    dur = 6.4
    n = int(dur * SAMPLE_RATE)
    raw = []
    for i in range(n):
        t = i / SAMPLE_RATE
        mod = 0.72 + 0.28 * math.sin(2.0 * math.pi * 1.25 * t) * math.cos(2.0 * math.pi * 0.45 * t)
        raw.append(rng.uniform(-1.0, 1.0) * mod * 0.22)
    lp = _lowpass(raw, 1350.0)
    hp_sub = _lowpass(raw, 280.0)
    water = [(a - 0.65 * b) * 0.65 for a, b in zip(lp, hp_sub)]
    return _make_seamless_loop(water, 0.4)


# --- Seamless Cozy Music Loops ---

def _gen_kalimba_loop(chords: list[list[float]], melody: list[tuple[int, float]], step_sec: float) -> list[float]:
    total_steps = len(chords) * 4
    dur = total_steps * step_sec + 0.6
    buf = [0.0] * int(dur * SAMPLE_RATE)

    # Gentle arpeggiated pad chords
    for bar_idx, chord in enumerate(chords):
        bar_start = bar_idx * 4 * step_sec
        for note_idx, freq in enumerate(chord):
            t = bar_start + note_idx * step_sec * 0.5
            _mix_into(buf, _tone_pluck(freq, step_sec * 3.2, 0.14), t)

    # Soft kalimba melody
    for step_idx, freq in melody:
        if freq > 0.0:
            _mix_into(buf, _tone_pluck(freq, step_sec * 1.8, 0.20), step_idx * step_sec)

    warm = _lowpass(buf, 2800.0)
    return _make_seamless_loop(warm, 0.6)


def gen_title_theme() -> list[float]:
    # Gentle F major cozy waltz/lullaby feel (16 steps @ 0.45s = 7.2s loop)
    chords = [
        [174.61, 220.00, 261.63],  # F3 A3 C4
        [196.00, 246.94, 293.66],  # G3 B3 D4
        [220.00, 261.63, 329.63],  # A3 C4 E4
        [174.61, 220.00, 261.63],  # F3 A3 C4
    ]
    melody = [
        (0, 523.25), (2, 587.33), (3, 523.25),
        (4, 440.00), (6, 392.00),
        (8, 523.25), (10, 659.25), (11, 587.33),
        (12, 523.25), (14, 440.00),
    ]
    return _gen_kalimba_loop(chords, melody, 0.48)


def gen_meadow_day() -> list[float]:
    # Bright, pastoral C major daytime meadow loop (16 steps @ 0.42s)
    chords = [
        [261.63, 329.63, 392.00],  # C4 E4 G4
        [220.00, 261.63, 329.63],  # Am
        [174.61, 220.00, 261.63],  # F
        [196.00, 246.94, 293.66],  # G
    ]
    melody = [
        (0, 523.25), (1, 587.33), (2, 659.25), (3, 783.99),
        (4, 659.25), (6, 523.25),
        (8, 587.33), (9, 659.25), (10, 523.25), (11, 440.00),
        (12, 392.00), (14, 493.88),
    ]
    return _gen_kalimba_loop(chords, melody, 0.42)


def gen_cottage_cozy() -> list[float]:
    # Warmer, slower hearth-toned G major interior loop
    chords = [
        [196.00, 246.94, 293.66],  # G3 B3 D4
        [164.81, 196.00, 246.94],  # Em
        [130.81, 164.81, 196.00],  # C3 E3 G3
        [146.83, 185.00, 220.00],  # D3 F#3 A3
    ]
    melody = [
        (0, 392.00), (2, 493.88),
        (4, 440.00), (6, 392.00),
        (8, 329.63), (10, 392.00),
        (12, 369.99), (14, 293.66),
    ]
    return _gen_kalimba_loop(chords, melody, 0.52)


def main() -> None:
    generators = {
        "ui/ui_panel_open.wav": gen_ui_panel_open,
        "ui/ui_panel_close.wav": gen_ui_panel_close,
        "ui/ui_page_turn.wav": gen_ui_page_turn,
        "sfx/harvest_pop.wav": gen_harvest_pop,
        "sfx/plant_rustle.wav": gen_plant_rustle,
        "sfx/build_thud.wav": gen_build_thud,
        "sfx/delete_refund.wav": gen_delete_refund,
        "sfx/footstep_grass.wav": gen_footstep_grass,
        "sfx/footstep_wood.wav": gen_footstep_wood,
        "sfx/dialogue_blip.wav": gen_dialogue_blip,
        "sfx/quest_complete.wav": gen_quest_complete,
        "sfx/mouse_deposit.wav": gen_mouse_deposit,
        "ambience/meadow_breeze.wav": gen_meadow_breeze,
        "ambience/stream_water.wav": gen_stream_water,
        "music/title_theme.wav": gen_title_theme,
        "music/meadow_day.wav": gen_meadow_day,
        "music/cottage_cozy.wav": gen_cottage_cozy,
    }
    for rel_path, fn in generators.items():
        out_path = ROOT / rel_path
        _write_wav(out_path, fn())
        print(f"Generated {out_path.relative_to(ROOT.parent.parent)}")


if __name__ == "__main__":
    main()
