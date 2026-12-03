"""Efeitos sonoros do combate, sintetizados (sem gravações nem licenças).

Modelos físicos simplificados:
- tiros: estalo supersônico (onda N), onda de pressão da boca do cano (Friedlander),
  ruído em faixas com decaimentos diferentes, saturação, mecanismo da arma e
  reverberação de rua (resposta ao impulso sintética, convolução);
- vozes: pulsos de glote (Rosenberg) com variação de período e de amplitude, sopro
  ligado à abertura da glote, sub-harmônicos (voz rasgada) e trato vocal em cascata de
  formantes que se movem com o tempo;
- quedas e impactos: baques por pulsos de pressão, tinidos de equipamento por modos
  inarmônicos, terra por grãos curtos; gorgolejo por bolhas (senos que sobem de tom).

As variações de um mesmo som vêm de uma semente fixa: rodar de novo gera os mesmos
arquivos.

Gera, em PASTA:
  tiro_soldado_N.wav    fuzil
  tiro_rebelde_N.wav    arma improvisada: menos estalo, mais estouro e tinido do cano
  impacto_N.wav         bala acertando o corpo
  morte_humano_N.wav    grito curto de dor, expiração e o corpo caindo com o equipamento
  zumbi_gemido_N.wav    gemido longo, rouco e soprado
  zumbi_grunhido_N.wav  rosnado curto e rasgado
  morte_zumbi_N.wav     gorgolejo e queda úmida
  _todos_em_sequencia.wav  tudo acima, em ordem, para ouvir de uma vez

Uso: python3 -I tools/sfx_art.py PASTA [--sem-amostra]
     (o jogo usa assets/sfx; --sem-amostra não grava _todos_em_sequencia.wav)
Requer numpy e scipy. Mono, 44,1 kHz, 16 bits.
"""
import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

SR = 44100


# ---------------------------------------------------------------- utilidades

def _n(seconds):
    return int(round(seconds * SR))


def _t(n):
    return np.arange(n) / SR


def _filt(x, kind, freq, order=2):
    sos = signal.butter(order, freq, btype=kind, fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def _decay(n, tau, delay=0.0, attack=0.0005):
    t = _t(n) - delay
    e = np.exp(-np.maximum(t, 0.0) / tau)
    if attack > 0:
        e *= np.clip(t / attack, 0.0, 1.0)
    e[t < 0] = 0.0
    return e


def _place(x, n, at):
    out = np.zeros(n)
    i = _n(at)
    if i < n:
        k = min(len(x), n - i)
        out[i:i + k] = x[:k]
    return out


def _sat(x, drive):
    return np.tanh(drive * x) / np.tanh(drive)


def _peak(x):
    return x / (np.max(np.abs(x)) + 1e-12)


def _friedlander(n, width, delay=0.0, b=1.8):
    """Onda de pressão de uma explosão: pico, queda e fase negativa."""
    t = (_t(n) - delay) / width
    p = (1 - t) * np.exp(-b * t)
    p[t < 0] = 0.0
    p[t > 6] = 0.0
    return p


def _modes(n, freqs, decays, gains, delay=0.0):
    """Ressonâncias inarmônicas de metal (tinido)."""
    t = _t(n) - delay
    x = np.zeros(n)
    for f, d, g in zip(freqs, decays, gains):
        x += g * np.sin(2 * np.pi * f * t) * np.exp(-np.maximum(t, 0) / d)
    x[t < 0] = 0.0
    return x


def _reverb_ir(rng, seconds, rt60, early, bright=6000.0):
    """Resposta ao impulso de rua: reflexos esparsos das paredes e cauda difusa
    em que os agudos somem antes dos graves."""
    n = _n(seconds)
    ir = np.zeros(n)
    for _ in range(early):
        i = _n(rng.uniform(0.008, 0.09))
        ir[i] += rng.uniform(0.25, 0.7) * rng.choice([-1, 1])
    ir = _filt(ir, "lowpass", bright)
    noise = rng.standard_normal(n)
    tau = rt60 / 6.91
    edges = [20, 400, 1200, 3000, 20000]
    tail = np.zeros(n)
    for i in range(4):
        band = _filt(noise, "bandpass", [edges[i], edges[i + 1]])
        tail += band * np.exp(-_t(n) / (tau * (1.0, 0.75, 0.5, 0.32)[i])) * (1.0, 0.8, 0.6, 0.45)[i]
    tail *= np.clip((_t(n) - 0.02) / 0.04, 0, 1)
    ir += 0.09 * _filt(tail, "lowpass", bright)
    return ir


def _reverb(x, ir, wet):
    y = signal.fftconvolve(x, ir)[: len(x)]
    y = _peak(y) * np.max(np.abs(x))
    return x * (1 - wet) + y * wet


def _finish(x, peak_db, fade=0.015):
    x = _filt(x, "highpass", 30)
    x = x - np.mean(x)
    k = min(len(x), _n(fade))
    x[-k:] *= np.linspace(1.0, 0.0, k) ** 2
    return _peak(x) * 10 ** (peak_db / 20)


# ---------------------------------------------------------------- tiros

def _gun(rng, *, crack, blast_ms, boom_hz, boom_tau, mid_tau, hi_tau, drive,
         ring, action_at, rt60, wet, length):
    n = _n(length)
    x = np.zeros(n)
    if crack > 0:
        # Onda N do projétil supersônico: ~0,4 ms, chega antes da boca do cano.
        w = _n(0.0004)
        nwave = np.linspace(1.0, -1.0, w)
        x[:w] += nwave * crack
        x += _filt(rng.standard_normal(n), "highpass", 4000) * _decay(n, 0.0012) * crack * 0.5
    at = 0.0015 if crack > 0 else 0.0
    blast = _friedlander(n, blast_ms / 1000.0, at)
    noise = rng.standard_normal(n)
    low = _filt(noise, "lowpass", boom_hz, 4) * _decay(n, boom_tau, at)
    mid = _filt(noise, "bandpass", [boom_hz, 2500], 2) * _decay(n, mid_tau, at)
    hi = _filt(noise, "bandpass", [2500, 9000], 2) * _decay(n, hi_tau, at)
    x += blast * 1.6 + low * 1.3 + mid * 0.9 + hi * 0.5
    if ring:
        freqs, decays, gains = ring
        x += _modes(n, freqs, decays, gains, at)
    x = _sat(_peak(x), drive)
    mech = np.zeros(n)
    # Mecanismo: estalos metálicos curtos e um tinido baixo.
    for i, d in enumerate(action_at):
        click = _filt(rng.standard_normal(n), "bandpass", [2000, 7000]) * _decay(n, 0.0018, d)
        click += _modes(n, rng.uniform(0.9, 1.1) * np.array([1730.0, 2980.0, 4410.0]),
                        [0.006, 0.004, 0.003], [0.3, 0.2, 0.12], d)
        mech += click * (0.07 if i == 0 else 0.05)
    ir = _reverb_ir(rng, length, rt60, early=7)
    x = _reverb(x, ir, wet) + mech
    return _filt(x, "lowpass", 14000)


def tiro_soldado(rng):
    k = rng.uniform(0.92, 1.08)
    x = _gun(rng, crack=0.9, blast_ms=2.2 * k, boom_hz=220 * k, boom_tau=0.05 * k,
             mid_tau=0.018, hi_tau=0.006, drive=3.5, ring=None,
             action_at=[0.075 * k, 0.11 * k], rt60=1.1, wet=0.32, length=1.3)
    return _finish(x, -1.0)


def tiro_rebelde(rng):
    k = rng.uniform(0.9, 1.1)
    ring = (rng.uniform(0.85, 1.15) * np.array([1180.0, 2470.0, 3890.0]), [0.05, 0.03, 0.018], [0.1, 0.07, 0.04])
    x = _gun(rng, crack=0.0, blast_ms=3.6 * k, boom_hz=320 * k, boom_tau=0.035,
             mid_tau=0.03, hi_tau=0.004, drive=2.6, ring=ring,
             action_at=[0.16 * k, 0.21 * k, 0.24 * k], rt60=0.9, wet=0.3, length=1.1)
    return _finish(x, -2.0)


def impacto(rng):
    n = _n(0.45)
    k = rng.uniform(0.85, 1.15)
    smack = _filt(rng.standard_normal(n), "bandpass", [350 * k, 1800 * k]) * _decay(n, 0.010)
    t = _t(n)
    thump = np.sin(2 * np.pi * np.cumsum(70 + 110 * np.exp(-t / 0.012)) / SR) * _decay(n, 0.035)
    wet = _filt(rng.standard_normal(n), "bandpass", [600, 2400]) * _decay(n, 0.03, 0.006)
    wet *= _flutter(rng, n, 40, 0.6)
    x = smack * 1.0 + thump * 1.4 + wet * 0.45
    # Respingos e terra: grãos curtos cada vez mais fracos.
    for _ in range(rng.integers(5, 9)):
        at = rng.uniform(0.004, 0.1)
        x += _filt(rng.standard_normal(n), "bandpass", [1200, 4000]) * _decay(n, 0.002, at) * 0.15 * np.exp(-at / 0.04)
    x = _reverb(_sat(_peak(x), 1.8), _reverb_ir(rng, 0.45, 0.5, early=4), 0.15)
    return _finish(x, -7.0)


# ---------------------------------------------------------------- vozes

def _glottal(rng, f0, amp, *, jitter, shimmer, oq=0.6, sub=0.0, creak=0.0):
    """Derivada do fluxo da glote, pulso a pulso (Rosenberg).
    `f0` e `amp` são curvas por amostra. `sub` = amplitude alternada (voz rasgada,
    um pulso forte e um fraco); `creak` = chance de um período muito longo (fritura)."""
    n = len(f0)
    flow = np.zeros(n)
    gate = np.zeros(n)
    pos = 0
    odd = False
    while pos < n:
        f = max(f0[pos], 20.0) * (1 + jitter * rng.standard_normal())
        if creak > 0 and rng.random() < creak:
            f *= rng.uniform(0.35, 0.6)
        period = max(8, int(SR / f))
        a = amp[pos] * max(0.0, 1 + shimmer * rng.standard_normal())
        if sub > 0:
            a *= (1 - sub) if odd else 1.0
            odd = not odd
        n1 = max(2, int(period * oq * 0.65))
        n2 = max(2, int(period * oq * 0.35))
        i = np.arange(n1 + n2)
        pulse = np.where(i < n1, 0.5 * (1 - np.cos(np.pi * i / n1)), np.cos(np.pi * (i - n1) / (2 * n2)))
        k = min(len(pulse), n - pos)
        flow[pos:pos + k] += a * pulse[:k]
        gate[pos:pos + k] = np.maximum(gate[pos:pos + k], pulse[:k])
        pos += period
    return np.diff(flow, prepend=0.0) * 20.0, gate


def _tract(x, formants, block=256):
    """Cascata de ressonadores de 2ª ordem. `formants`: função tempo (s) →
    lista de (frequência, largura de banda)."""
    out = np.zeros_like(x)
    count = len(formants(0.0))
    states = [np.zeros(2) for _ in range(count)]
    for start in range(0, len(x), block):
        seg = x[start:start + block]
        for i, (f, bw) in enumerate(formants((start + block / 2) / SR)):
            r = np.exp(-np.pi * bw / SR)
            a = [1.0, -2 * r * np.cos(2 * np.pi * f / SR), r * r]
            b = [1.0 - r]
            seg, states[i] = signal.lfilter(b, a, seg, zi=states[i])
        out[start:start + block] = seg
    return out


VOWELS = {
    # (F1, F2, F3, F4) aproximados de voz grave
    "u": (330, 750, 2350, 3300),
    "o": (480, 880, 2500, 3400),
    "a": (720, 1180, 2550, 3500),
    "e": (560, 1650, 2500, 3500),
    "ae": (650, 1500, 2450, 3400),
}


def _vowel_path(path, bw_scale, shift=1.0):
    """Interpola entre vogais ao longo de `path` = [(tempo, vogal), ...]."""
    times = [p[0] for p in path]
    table = np.array([VOWELS[p[1]] for p in path], dtype=float) * shift
    bws = np.array([90, 110, 160, 220]) * bw_scale

    def at(t):
        fs = [np.interp(t, times, table[:, j]) for j in range(4)]
        return list(zip(fs, bws))

    return at


def _voice(rng, seconds, f0_curve, amp_curve, path, *, jitter, shimmer, breath,
           sub=0.0, creak=0.0, bw_scale=1.0, shift=1.0, growl=0.0, drive=1.0):
    n = _n(seconds)
    t = _t(n)
    f0 = f0_curve(t)
    amp = amp_curve(t)
    src, gate = _glottal(rng, f0, amp, jitter=jitter, shimmer=shimmer, sub=sub, creak=creak)
    # Sopro: ruído que passa quando a glote abre, mais um fundo contínuo.
    aspir = _filt(rng.standard_normal(n), "bandpass", [500, 6000]) * (0.35 + gate) * amp
    src = src + aspir * breath
    if growl > 0:
        # Pregas falsas vibrando: modulação áspera em 25–45 Hz.
        rattle = _filt(rng.standard_normal(n), "bandpass", [25, 45])
        src *= 1 + growl * _peak(rattle)
    y = _tract(src, _vowel_path(path, bw_scale, shift))
    if drive > 1.0:
        y = _sat(_peak(y), drive)
    y = _filt(y, "lowpass", 7000)
    k = _n(0.03)
    y[-k:] *= np.linspace(1.0, 0.0, k)
    return y


def _smooth_noise(rng, n, points):
    return signal.resample(rng.standard_normal(points), n)


def _flutter(rng, n, rate, depth):
    """Tremor irregular (líquido, carne): ruído suavizado em torno de `rate` Hz."""
    m = _peak(_filt(rng.standard_normal(n), "bandpass", [rate * 0.6, rate * 1.5]))
    return 1 - depth + depth * (0.5 + 0.5 * m)


def zumbi_gemido(rng):
    s = rng.uniform(1.4, 2.2)
    base = rng.uniform(95, 125)
    n = _n(s)
    wander = _smooth_noise(rng, n, 6)
    def f0(t):
        rise = np.sin(np.pi * np.clip(t / s, 0, 1)) ** 0.7
        return base * (0.85 + 0.3 * rise) * (1 + 0.04 * wander / np.max(np.abs(wander)))
    def amp(t):
        return np.sin(np.pi * np.clip(t / s, 0, 1)) ** 0.8 * (1 + 0.15 * np.sin(2 * np.pi * 4.5 * t))
    v1, v2 = rng.choice(["u", "o"]), rng.choice(["a", "ae", "o"])
    path = [(0.0, v1), (s * 0.45, v2), (s, v1)]
    x = _voice(rng, s, f0, amp, path, jitter=0.03, shimmer=0.12, breath=0.55, sub=0.25,
               creak=0.02, bw_scale=1.6, shift=rng.uniform(0.9, 1.0), growl=0.35, drive=1.6)
    x = np.concatenate([x, np.zeros(_n(0.4))])
    x = _reverb(x, _reverb_ir(rng, len(x) / SR, 0.7, early=5, bright=4000), 0.25)
    return _finish(x, -10.0, fade=0.08)


def zumbi_grunhido(rng):
    s = rng.uniform(0.5, 0.8)
    base = rng.uniform(70, 95)
    def f0(t):
        return base * (1.15 - 0.3 * t / s)
    def amp(t):
        return np.clip(t / 0.03, 0, 1) * np.clip((s - t) / (0.5 * s), 0, 1) ** 1.5
    path = [(0.0, "ae"), (s, rng.choice(["a", "o"]))]
    x = _voice(rng, s, f0, amp, path, jitter=0.08, shimmer=0.3, breath=0.6, sub=0.5,
               creak=0.12, bw_scale=1.9, shift=rng.uniform(0.85, 0.95), growl=0.8, drive=3.0)
    x = np.concatenate([x, np.zeros(_n(0.35))])
    x = _reverb(x, _reverb_ir(rng, len(x) / SR, 0.5, early=4, bright=4000), 0.2)
    return _finish(x, -9.0, fade=0.08)


def _body_fall(rng, n, at, wet=False, gear=True):
    """Corpo caindo: joelhos, tronco e cabeça (baques), arrasto na terra e, se
    `gear`, o equipamento batendo."""
    x = np.zeros(n)
    hits = [(0.0, 0.6, 0.018), (rng.uniform(0.09, 0.14), 1.0, 0.03), (rng.uniform(0.2, 0.28), 0.45, 0.012)]
    for dt, g, w in hits:
        p = _friedlander(n, w, at + dt, b=2.5)
        thud = _filt(p, "lowpass", 300) + _filt(rng.standard_normal(n), "lowpass", 500) * _decay(n, 0.04, at + dt) * 0.6
        x += thud * g
    scuff = _filt(rng.standard_normal(n), "bandpass", [900, 4500]) * _decay(n, 0.07, at + 0.1, attack=0.02)
    x += scuff * 0.12
    if gear:
        for i in range(rng.integers(2, 4)):
            d = at + rng.uniform(0.08, 0.3)
            f = rng.uniform(0.8, 1.25) * np.array([1450.0, 2730.0, 4120.0, 5600.0])
            x += _modes(n, f, [0.03, 0.02, 0.012, 0.008], [0.08, 0.06, 0.04, 0.02], d)
    if wet:
        splat = _filt(rng.standard_normal(n), "bandpass", [300, 1500]) * _decay(n, 0.05, at + hits[1][0])
        splat *= _flutter(rng, n, 30, 0.7)
        x += splat * 0.35
    return x


def morte_humano(rng):
    n = _n(1.2)
    s = rng.uniform(0.32, 0.45)
    base = rng.uniform(150, 210)
    def f0(t):
        # Ataque mais agudo (dor) que cai rápido; o fim vira sopro.
        return base * (1.25 * np.exp(-t / 0.06) + 0.8 - 0.25 * t / s)
    def amp(t):
        on = np.clip(t / 0.012, 0, 1)
        return on * np.exp(-t / (0.45 * s))
    path = [(0.0, "a"), (s * 0.5, "a"), (s, "u")]
    voice = _voice(rng, s, f0, amp, path, jitter=0.025, shimmer=0.15, breath=0.4, sub=0.1,
                   creak=0.03, bw_scale=1.2, shift=rng.uniform(1.0, 1.15), growl=0.15, drive=1.8)
    # Expiração depois do grito.
    voice *= np.clip((s - _t(len(voice))) / 0.06, 0, 1)
    exhale_n = _n(0.4)
    exhale = _tract(_filt(rng.standard_normal(exhale_n), "highpass", 300) * _decay(exhale_n, 0.11, attack=0.03),
                    _vowel_path([(0, "a"), (0.4, "u")], 2.0))
    exhale = _peak(exhale) * 0.22 * np.max(np.abs(voice))
    voice = _place(voice, len(voice) + exhale_n, 0.0) + _place(exhale, len(voice) + exhale_n, s - 0.05)
    x = _place(_peak(voice) * 0.7, n, 0.0) + _peak(_body_fall(rng, n, s + 0.12)) * 0.9
    x = _reverb(x, _reverb_ir(rng, 1.2, 0.6, early=5), 0.18)
    return _finish(x, -4.0)


def _bubbles(rng, n, start, seconds, count):
    """Bolhas: senos curtos que sobem de tom ao estourar."""
    x = np.zeros(n)
    for _ in range(count):
        at = start + rng.uniform(0, seconds)
        f = rng.uniform(250, 700)
        d = rng.uniform(0.006, 0.02)
        m = _n(d * 5)
        tt = _t(m)
        chirp = np.sin(2 * np.pi * np.cumsum(f * (1 + 2.5 * tt / (d * 5))) / SR) * np.exp(-tt / d)
        x += _place(chirp * rng.uniform(0.2, 0.6), n, at)
    return x


def morte_zumbi(rng):
    n = _n(1.3)
    s = rng.uniform(0.45, 0.65)
    base = rng.uniform(65, 85)
    def f0(t):
        return base * (1.1 - 0.4 * t / s)
    flutter = _flutter(rng, _n(s), 11, 0.75)
    def amp(t):
        return np.clip(t / 0.02, 0, 1) * np.clip((s - t) / (0.6 * s), 0, 1) * flutter[: len(t)]
    path = [(0.0, "a"), (s, "o")]
    g = _voice(rng, s, f0, amp, path, jitter=0.1, shimmer=0.35, breath=0.7, sub=0.5,
               creak=0.15, bw_scale=2.0, shift=0.85, growl=0.9, drive=2.5)
    x = _place(_peak(_filt(g, "lowpass", 2500)) * 0.75, n, 0.0)
    x += _bubbles(rng, n, 0.05, s, int(rng.integers(10, 18))) * 0.5
    x += _peak(_body_fall(rng, n, s + 0.05, wet=True, gear=False)) * 0.9
    x = _reverb(x, _reverb_ir(rng, 1.3, 0.6, early=5, bright=4500), 0.18)
    return _finish(x, -4.0)


SOUNDS = [
    ("tiro_soldado", tiro_soldado, 3),
    ("tiro_rebelde", tiro_rebelde, 3),
    ("impacto", impacto, 3),
    ("morte_humano", morte_humano, 3),
    ("zumbi_gemido", zumbi_gemido, 4),
    ("zumbi_grunhido", zumbi_grunhido, 2),
    ("morte_zumbi", morte_zumbi, 2),
]


def _write(path, x):
    data = (np.clip(x, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def main():
    args = [a for a in sys.argv[1:] if a != "--sem-amostra"]
    if len(args) != 1:
        sys.exit("uso: python3 -I tools/sfx_art.py PASTA [--sem-amostra]")
    out = Path(args[0])
    out.mkdir(parents=True, exist_ok=True)
    reel = []
    for seed, (name, make, count) in enumerate(SOUNDS):
        rng = np.random.default_rng(1000 + seed)
        for i in range(1, count + 1):
            x = make(rng)
            _write(out / f"{name}_{i}.wav", x)
            reel += [x, np.zeros(_n(0.5))]
        reel.append(np.zeros(_n(0.8)))
    if "--sem-amostra" not in sys.argv:
        _write(out / "_todos_em_sequencia.wav", np.concatenate(reel))
    print(f"{sum(c for _, _, c in SOUNDS)} sons em {out}")


if __name__ == "__main__":
    main()
