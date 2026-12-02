# Sons 8-bit originais (sintetizados, sem assets da Mojang), estilo Minecraft.
import math, random, struct, wave, sys, os
SR = 44100
out = sys.argv[1]
def sq(f, t, duty=0.5): return 1.0 if (f*t) % 1 < duty else -1.0
def tri(f, t): x = (f*t) % 1; return 4*abs(x-0.5)-1
def env(t, d, a=0.004, r=None):
    r = r or d*0.6
    if t < a: return t/a
    if t > d - r: return max(0, (d-t)/r)
    return 1
def render(notes, total):
    buf = [0.0]*int(SR*total)
    for start, f, d, wav, vol in notes:
        s = int(start*SR)
        for i in range(int(d*SR)):
            t = i/SR
            if s+i >= len(buf): break
            v = (sq(f,t,0.25) if wav=='sq' else tri(f,t) if wav=='tri' else sq(f,t))
            buf[s+i] += v*env(t,d)*vol
    return buf
def crush(buf, bits=6):
    q = 2**(bits-1)
    return [round(max(-1,min(1,x))*q)/q for x in buf]
def save(name, buf):
    peak = max(abs(x) for x in buf) or 1
    with wave.open(os.path.join(out, name+'.wav'), 'w') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b''.join(struct.pack('<h', int(x/peak*0.12*32767)) for x in buf))
n = lambda m: 440*2**((m-69)/12)
# XP: duas gotinhas agudas
save('xp', crush(render([(0, n(88), .07, 'sq', .5), (.06, n(95), .11, 'sq', .45)], .2)))
# Level up: arpejo maior subindo
save('levelup', crush(render([(i*.075, n(m), .12 if i<3 else .32, 'sq', .45) for i,m in enumerate([72,76,79,84])]
                         + [(.225, n(72), .32, 'tri', .35)], .6)))
# Bloco de nota: pling (triângulo) em duas notas
save('pling', crush(render([(0, n(79), .25, 'tri', .7), (.12, n(86), .4, 'tri', .7)], .55), 7))
# Baú: pop grave + brilho
save('bau', crush(render([(0, n(55), .06, 'sq', .5), (.05, n(62), .07, 'sq', .45), (.11, n(91), .14, 'sq', .35)], .3)))
print('ok')
