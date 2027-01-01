"""Compare a looptest recording with the EQ a ParametricEQ file asks for. Usage: analyse.py rec.f32 profile.txt"""
import sys, array, cmath, math
a = array.array('f'); a.frombytes(open(sys.argv[1], 'rb').read())
x, y = a[0::2], a[1::2]; fs = 48000
live = next((i for i, v in enumerate(y) if v), 0) + 24000  # skip any wait for the permission prompt
x, y = x[live:], y[live:]
if len(y) < 100000: sys.exit('headphone copy is silent or too short')
rms = lambda v: 20*math.log10(math.sqrt(sum(s*s for s in v)/len(v))+1e-12)
print(f"original {rms(x[24000:]):.1f} dBFS, headphone copy {rms(y[24000:]):.1f} dBFS")
if rms(y[24000:]) < -150: sys.exit("headphone copy is silent")
s0, L = 30000, 6000
def corr(l): return abs(sum(x[s0+i]*y[s0+i+l] for i in range(L)))
d = max(range(0, 2400), key=corr); print(f"headphone path delay: {d} samples = {d/48:.1f} ms")
pre, bands = 0, []
for line in open(sys.argv[2]):
    w = line.split()
    if w and w[0] == 'Preamp:': pre = float(w[1])
    if w and w[0] == 'Filter': bands.append((w[3], float(w[5]), float(w[8]), float(w[11])))
def want(f):
    z = cmath.exp(-2j*math.pi*f/fs); db = pre
    for t, fc, g, q in bands:
        A = 10**(g/40); w0 = 2*math.pi*fc/fs; c = math.cos(w0); al = math.sin(w0)/2/q; r = 2*math.sqrt(A)*al
        if t == 'PK': b, k = (1+al*A, -2*c, 1-al*A), (1+al/A, -2*c, 1-al/A)
        elif t == 'LSC': b, k = (A*(A+1-(A-1)*c+r), 2*A*(A-1-(A+1)*c), A*(A+1-(A-1)*c-r)), (A+1+(A-1)*c+r, -2*(A-1+(A+1)*c), A+1+(A-1)*c-r)
        else: b, k = (A*(A+1+(A-1)*c+r), -2*A*(A-1+(A+1)*c), A*(A+1+(A-1)*c-r)), (A+1-(A-1)*c+r, 2*(A-1-(A+1)*c), A+1-(A-1)*c-r)
        db += 20*math.log10(abs((b[0]+b[1]*z+b[2]*z*z)/(k[0]+k[1]*z+k[2]*z*z)))
    return db
M = 4800; win = [0.5-0.5*math.cos(2*math.pi*i/M) for i in range(M)]
print("   Hz   wanted  measured")
for f in (50, 100, 150, 330, 1000, 3000, 7670, 10000, 15000):
    tw = [win[i]*cmath.exp(-2j*math.pi*f*i/fs) for i in range(M)]
    sxy = sxx = 0
    for s in range(30000, len(x)-M-d, M):
        X = sum(map(lambda p, q: p*q, x[s:s+M], tw)); Y = sum(map(lambda p, q: p*q, y[s+d:s+d+M], tw))
        sxy += Y*X.conjugate(); sxx += abs(X)**2
    print(f"{f:6d} {want(f):7.2f} {20*math.log10(abs(sxy)/sxx+1e-12):8.2f}")
