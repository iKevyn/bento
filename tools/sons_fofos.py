# Sons "fofos" originais (síntese senoidal suave, sem samples). Uso: python3 sons_fofos.py <pasta>
import math, struct, wave, sys, os, random
SR = 44100
out = sys.argv[1]
random.seed(7)

def env(t, d, a=0.006, decay=6.0):
    if t < a: return t / a
    return math.exp(-(t - a) * decay / d) * min(1, (d - t) / 0.02 if d - t < 0.02 else 1)

def tone(buf, start, d, f0, f1=None, vol=.5, a=.006, decay=6.0, harm=(1,), vib=0, vibf=6, shape=None):
    f1 = f1 or f0
    s = int(start * SR); ph = [0.0] * len(harm)
    for i in range(int(d * SR)):
        if s + i >= len(buf): break
        t = i / SR; k = t / d
        f = f0 * (f1 / f0) ** (shape(k) if shape else k)
        f *= 1 + vib * math.sin(2 * math.pi * vibf * t)
        v = 0
        for j, h in enumerate(harm):
            ph[j] += 2 * math.pi * f * (j + 1) / SR
            v += h * math.sin(ph[j])
        buf[s + i] += v * env(t, d, a, decay) * vol

def save(name, buf, gain=.32):
    peak = max(abs(x) for x in buf) or 1
    with wave.open(os.path.join(out, name + '.wav'), 'w') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b''.join(struct.pack('<h', int(x / peak * gain * 32767)) for x in buf))

n = lambda m: 440 * 2 ** ((m - 69) / 12)
B = lambda s: [0.0] * int(SR * s)

# Bolha: dois "blup" subindo
b = B(.35)
tone(b, 0, .09, n(70), n(82), .7, decay=4, shape=lambda k: k ** .5)
tone(b, .11, .12, n(75), n(89), .6, decay=4, shape=lambda k: k ** .5)
save('bolha', b)

# Miau: glide sobe e desce com formante
b = B(.5)
tone(b, 0, .45, n(71), n(80), .6, a=.04, decay=2.5, harm=(1, .5, .25, .12), vib=.012,
     shape=lambda k: math.sin(math.pi * min(k / .32, 1) * .5) if k < .32 else 1 - ((k - .32) / .68) ** 1.3 * .8)
save('miau', b)

# Caixinha de música: 4 notas cintilantes
b = B(1.1)
for i, m in enumerate([84, 88, 91, 96]):
    tone(b, i * .12, .7, n(m), vol=.5, decay=5, harm=(1, 0, .3, 0, .1))
save('caixinha', b)

# Kalimba: duas notas tipo lamela
b = B(.8)
tone(b, 0, .5, n(79), vol=.6, decay=5, harm=(1, .15, 0, .25))
tone(b, .14, .6, n(86), vol=.55, decay=5, harm=(1, .15, 0, .25))
save('kalimba', b)

# Passarinho: 3 piu-pius rápidos
b = B(.45)
for i in range(3):
    tone(b, i * .11, .07, n(96 + (i == 2) * 3), n(103 + (i == 2) * 2), .55, a=.004, decay=3, shape=lambda k: k ** .4)
save('passarinho', b)

# Pop fofo: estalo redondo + sininho
b = B(.4)
tone(b, 0, .05, n(60), n(48), .9, a=.001, decay=3)
tone(b, .04, .3, n(93), vol=.35, decay=6, harm=(1, 0, .2))
save('pop', b)

# Sininho de vento: 5 notas pentatônicas aleatórias
b = B(1.3)
for i, m in enumerate([91, 96, 88, 98, 93]):
    tone(b, i * .09 + random.random() * .03, .8, n(m), vol=.35, decay=5, harm=(1, 0, 0, .2))
save('sininho', b)

# Yay: "tchã-ram" fofo, terça maior com vibrato
b = B(.75)
tone(b, 0, .12, n(79), vol=.5, decay=3, harm=(1, .3, .1))
tone(b, .11, .55, n(84), vol=.5, decay=2.5, harm=(1, .3, .1), vib=.008)
tone(b, .11, .55, n(88), vol=.35, decay=2.5, harm=(1, .3, .1), vib=.008)
save('yay', b)
# Enviar: "fiu" curtinho subindo, leve
b = B(.22)
tone(b, 0, .13, n(76), n(91), .6, a=.004, decay=3.5, harm=(1, .2), shape=lambda k: k ** .6)
save('enviar', b, gain=.22)

# Receber: duas gotinhas (quinta descendo pra terça), macio
b = B(.4)
tone(b, 0, .16, n(88), vol=.5, a=.003, decay=5, harm=(1, 0, .15))
tone(b, .08, .26, n(84), vol=.45, a=.003, decay=5, harm=(1, 0, .15))
save('receber', b, gain=.22)
print('ok')
