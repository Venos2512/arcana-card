"""Tổng hợp SFX gốc bằng numpy -> assets/sfx/*.wav (44.1kHz mono 16-bit). Chạy: python tools/make_sfx.py"""
import numpy as np, wave, os
SR = 44100
rng = np.random.default_rng(7)
out = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
os.makedirs(out, exist_ok=True)

def t(d): return np.linspace(0, d, int(SR*d), endpoint=False)
def env(n, a=0.005, r=0.1, curve=2.0):
    e = np.ones(n); na = max(1, int(a*SR)); nr = max(1, int(r*SR))
    e[:na] = np.linspace(0, 1, na); e[-nr:] *= np.linspace(1, 0, nr)**curve
    return e
def noise(d): return rng.standard_normal(int(SR*d))
def lp(x, k):  # simple one-pole low-pass
    y = np.zeros_like(x); a = k; s = 0.0
    for i in range(len(x)):
        s += a*(x[i]-s); y[i] = s
    return y
def lpf(x, fc):
    a = 1-np.exp(-2*np.pi*fc/SR)
    return lp(x, a)
def hp(x, fc): return x - lpf(x, fc)
def sine(f, d, ph=0): return np.sin(2*np.pi*f*t(d)+ph)
def sweep(f0, f1, d):
    tt = t(d); f = f0*(f1/f0)**(tt/d); return np.sin(2*np.pi*np.cumsum(f)/SR)
def norm(x, g=0.8): return x/ (np.max(np.abs(x))+1e-9)*g
def save(name, x):
    x = np.clip(x, -1, 1); w = wave.open(os.path.join(out, name+'.wav'), 'wb')
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def pad(x, n):
    y = np.zeros(n); y[:len(x)] = x[:n]; return y
def reverb(x, amt=0.3, d=0.25):
    y = np.concatenate([x, np.zeros(int(SR*d*3))])
    for i, dl in enumerate([0.037, 0.071, 0.113, 0.173]):
        k = int(SR*dl); y[k:k+len(x)] += x*amt*(0.6**i)
    return y

# card: paper slide + tap
n = noise(0.18); c = hp(lpf(n, 5000), 800)*env(len(n), 0.01, 0.12)
tap = sine(180, 0.06)*env(int(SR*0.06), 0.001, 0.05)*0.6
save('card', norm(np.concatenate([c*0.6, np.zeros(0)]) + pad(tap, len(c))*0.5))
# summon: rising whoosh + low thump + shimmer
d = 1.1; n = lpf(noise(d), 1800)*np.linspace(0.1, 1, int(SR*d))**2
th = sweep(110, 38, 0.5); th = pad(th*env(len(th), 0.003, 0.45), int(SR*d))
sh = sum(sine(f, d)*0.12 for f in (880, 1320, 1760))*env(int(SR*d), 0.3, 0.6)
save('summon', norm(reverb(n*0.5+th*0.9+sh, 0.25)[:int(SR*1.3)]))
# sacrifice: knife slash + wet + low
s = hp(noise(0.25), 2500)*env(int(SR*0.25), 0.001, 0.2)*np.linspace(1, 0.1, int(SR*0.25))
wet = lpf(noise(0.5), 900)*env(int(SR*0.5), 0.05, 0.4)*0.5
lo = pad(sweep(90, 45, 0.6)*env(int(SR*0.6), 0.01, 0.5), int(SR*0.8))
x = pad(s, int(SR*0.8))*0.8 + pad(wet, int(SR*0.8)) + lo*0.7
save('sacrifice', norm(reverb(x, 0.3)))
# hit: thud + crack
h = pad(sweep(200, 50, 0.25)*env(int(SR*0.25), 0.001, 0.22), int(SR*0.35)) + pad(hp(noise(0.08), 1500)*env(int(SR*0.08), 0.0005, 0.07), int(SR*0.35))*0.7
save('hit', norm(h))
# poison: bubbling hiss
d = 0.9; b = np.zeros(int(SR*d))
for i in range(14):
    st = int(rng.uniform(0, 0.7)*SR); f = rng.uniform(300, 900); dd = rng.uniform(0.04, 0.09)
    bb = sweep(f, f*2.2, dd)*env(int(SR*dd), 0.002, 0.04); b[st:st+len(bb)] += bb[:len(b)-st]*0.4
hs = hp(noise(d), 3000)*env(int(SR*d), 0.1, 0.5)*0.18
save('poison', norm(b+hs))
# heal: warm rising chime
d = 0.9; x = sum(sine(f, d)*a for f, a in ((523, 0.5), (659, 0.4), (784, 0.35), (1046, 0.2)))*env(int(SR*d), 0.05, 0.7)
save('heal', norm(reverb(x, 0.3)))
# mutation: dissonant rising + crunch
d = 1.6; x = sweep(120, 700, d)*0.5 + sweep(123, 740, d)*0.5
x = x*np.linspace(0.2, 1, len(x)) + hp(noise(d), 1500)*0.2*np.linspace(0, 1, len(x))
x += pad(sweep(300, 40, 0.4)*env(int(SR*0.4), 0.002, 0.35), len(x))*1.2
save('mutation', norm(reverb(x*env(len(x), 0.05, 0.4), 0.3)))
# evolution: big swell, choir-like stacked fifths, impact
d = 3.2; tt = t(d); x = np.zeros(len(tt))
for f in (110, 165, 220, 330, 440, 660):
    x += np.sin(2*np.pi*f*tt + 2*np.sin(2*np.pi*5*tt)*0.02)*(0.5 if f < 300 else 0.25)
x *= np.linspace(0.05, 1, len(tt))**1.5
imp = pad(sweep(160, 30, 1.0)*env(int(SR*1.0), 0.002, 0.9), len(tt))
x = x*env(len(tt), 0.5, 1.0) + np.roll(imp, int(SR*2.0))*1.4
x += hp(noise(d), 2000)*0.1*np.linspace(0, 1, len(tt))
save('evolution', norm(reverb(x, 0.3)))
# win: major arpeggio bells
d = 2.4; x = np.zeros(int(SR*d))
for i, f in enumerate((392, 494, 587, 784, 988)):
    st = int(i*0.18*SR); dd = 1.6; bell = (sine(f, dd)+0.4*sine(f*2.76, dd)*np.exp(-t(dd)*6))*np.exp(-t(dd)*2.2)
    x[st:st+len(bell)] += bell[:len(x)-st]*0.5
save('win', norm(reverb(x, 0.3)))
# lose: descending minor, low drone
d = 2.6; x = np.zeros(int(SR*d))
for i, f in enumerate((330, 294, 247, 165)):
    st = int(i*0.35*SR); dd = 1.8; n_ = (sine(f, dd)+0.5*sine(f*0.5, dd))*np.exp(-t(dd)*1.6)
    x[st:st+len(n_)] += n_[:len(x)-st]*0.5
x += lpf(noise(d), 300)*0.3*env(len(x), 0.5, 1.0)
save('lose', norm(reverb(x, 0.3)))
# click / deny / blood drip / flame
c = sine(1400, 0.04)*env(int(SR*0.04), 0.001, 0.035); save('click', norm(c, 0.5))
dn = sweep(220, 150, 0.18)*env(int(SR*0.18), 0.002, 0.15); save('deny', norm(dn, 0.5))
dr = sweep(1400, 500, 0.12)*env(int(SR*0.12), 0.001, 0.1); save('drip', norm(pad(dr, int(SR*0.3)), 0.6))
# ambience loop 16s: low drone + wind + crackle + distant drips, seamless by crossfade
d = 16.0; tt = t(d)
drone = (np.sin(2*np.pi*55*tt) + 0.6*np.sin(2*np.pi*82.5*tt+1) + 0.4*np.sin(2*np.pi*110.3*tt))*(0.5+0.5*np.sin(2*np.pi*tt/8))*0.12
wind = lpf(noise(d), 500)*(0.4+0.3*np.sin(2*np.pi*tt/5.3+1))*1.2
cr = np.zeros(len(tt))
for i in range(120):
    st = int(rng.uniform(0, d-0.1)*SR); L = int(rng.uniform(0.002, 0.012)*SR)
    cr[st:st+L] += rng.standard_normal(L)*rng.uniform(0.05, 0.25)*np.linspace(1, 0, L)
cr = hp(cr, 1200)
dripl = np.zeros(len(tt))
for i in range(5):
    st = int(rng.uniform(0.5, d-1)*SR); dd = sweep(1800, 700, 0.1)*env(int(SR*0.1), 0.001, 0.09)*0.12
    dripl[st:st+len(dd)] += dd
amb = drone + wind*0.25 + cr*0.5 + dripl
xf = int(SR*1.5); body = amb[:-xf].copy()
body[:xf] = body[:xf]*np.linspace(0, 1, xf) + amb[-xf:]*np.linspace(1, 0, xf)
save('ambience', norm(body, 0.6))
print('ok')
