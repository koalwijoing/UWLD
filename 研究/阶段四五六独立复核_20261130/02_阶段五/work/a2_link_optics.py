
import csv, json, math, os
import numpy as np
from scipy.special import erfc
from scipy.stats import beta as beta_dist, binom
import scipy.io as sio

B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
P = B + '/结果'
R = {}

def rd(p):
    with open(p, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

# ---------- 5. Gaussian / optics ----------
lam=532e-9; n=1.333; w0=0.8e-3; L=5.0; a=0.05; b=0.5
zR = math.pi*n*w0**2/lam
wL = w0*math.sqrt(1+(L/zR)**2)
def F(Rad): return 1-math.exp(-2*Rad**2/wL**2)
f3, f055 = F(3e-3), F(0.55e-3)
ratio = math.exp(-a*L)
print('=== 5. 高斯/吸收 ===')
print(f'z_R = {zR:.12f} m ; L/z_R={L/zR:.9f}')
print(f'w(L) = {wL*1e3:.12f} mm   (report 1.127124764)')
print(f'F(3mm)={f3:.15f} R3_analytic_w={f3*1e-3:.15e}')
print(f'F(0.55mm)={f055:.15f} R055_analytic_w={f055*1e-3:.15e}')
print(f'exp(-0.05*5)={ratio:.15f}')
print(f'F(3mm) rel err vs 0.001 = {f3-1:.3e}; F055 rel err = {f055-0.378875741730447:.3e}')
g=rd(P+'/高斯传播与孔径核验.csv')
mism=[]
for r in g:
    c=float(r['loss_m_inv']); fac=math.exp(-c*L)
    exp3=1e-3*f3*fac; exp055=1e-3*f055*fac
    for col,ex in (('R3_analytic_w',exp3),('R055_analytic_w',exp055),('window_w',1e-3*fac)):
        got=float(r[col]); rel=abs(got-ex)/abs(ex)
        if rel>1e-12: mism.append((r['case_name'],col,got,ex,rel))
print('CSV analytic-column mismatches(>1e-12 rel):',len(mism))
for m in mism: print('  ',m)
# aperture-weighted analytic (explicit 288-grid disk weighting) - independent check of 0.0934%
# reproduce window: grid 288 over 24 mm
N=288; dx=0.024/N
x=((np.arange(N))-N/2)*dx
X,Y=np.meshgrid(x,x)
def disk_power(Rad):
    # area-exact fraction of each pixel cell inside circle (use fine sub-sampling)
    s=8; sub=(np.arange(s)+0.5)/s-0.5
    tot=0.0
    cx=X.ravel(); cy=Y.ravel()
    for ox in sub:
        for oy in sub:
            tot+=np.count_nonzero((cx+ox*dx)**2+(cy+oy*dx)**2<=Rad**2)
    return tot*dx*dx/(s*s)
# analytic F(R) compares *power fraction*; simulate Gaussian on grid weighted by disk
sig=wL/2.0
W=np.exp(-2*(X**2+Y**2)/wL**2)
W/=W.sum()
for Rad,ref in ((3e-3,f3),(0.55e-3,f055)):
    mask=(X**2+Y**2)<=Rad**2
    wf=W[mask].sum()
    print(f'  grid-center disk weight R={Rad*1e3:g}mm: {wf:.10f} vs analytic {ref:.10f} relerr {wf/ref-1:+.3e}')

# ---------- 4. BER ----------
print()
print('=== 4. 静态 BER ===')
receiver=dict(resp=0.30, cpl=0.80, sigma=2e-6)
ber_rows=rd(P+'/5m静态CIR与BER.csv')
cir_mat=sio.loadmat(B+'/原始/5m通信与物理验证.mat', squeeze_me=True, struct_as_record=False)['cir']
for i,r in enumerate(ber_rows):
    nbits=int(r['bits']); k=int(r['errors'])
    ber=k/nbits
    lo=beta_dist.ppf(0.025,k,nbits-k+1) if k>0 else 0.0
    hi=beta_dist.ppf(0.975,k+1,nbits-k) if k<nbits else 1.0
    P_=float(r['total_on_w']); I1=P_*receiver['resp']*receiver['cpl']
    margin=10*math.log10((I1/(2*receiver['sigma']))**2)
    flat=0.5*erfc(I1/(2*math.sqrt(2)*receiver['sigma']))
    print(f"R={r['radius_m']}  k/n={k}/{nbits}  CSV ber={r['ber']}  mine={ber:.10g}  diff={float(r['ber'])-ber:.2e}")
    print(f"   CP95 CSV=[{r['ber_lo95']}, {r['ber_hi95']}] mine=[{lo:.10g}, {hi:.10g}] diff=[{float(r['ber_lo95'])-lo:.2e}, {float(r['ber_hi95'])-hi:.2e}]")
    print(f"   I1={I1:.8e} A  margin CSV={r['decision_margin_db']} mine={margin:.10f} diff={float(r['decision_margin_db'])-margin:.2e} dB")
    print(f"   flat_analytic CSV={r['flat_analytic_ber']} mine={flat:.10g} rel={float(r['flat_analytic_ber'])/flat-1:.2e}")
    c=cir_mat[i]
    taps=np.atleast_1d(np.asarray(c.tap_power_w,dtype=float))
    print(f"   MAT taps {len(taps)} first5={np.round(taps[:5],12)} sum={taps.sum():.12e} vs ballistic+scatter={float(c.ballistic_w)+float(c.scattered_w):.12e}")
    print(f"   MAT bit_count={int(c.bit_count)} bit_errors={int(c.bit_errors)} ber={float(c.ber)} seed={int(c.seed)} radius={float(c.radius_m)}")
    Pc=taps.sum()
    print(f"   taps*rc={Pc*0.24:.8e} vs total_on*rc={I1:.8e} relerr={Pc*0.24/I1-1:+.2e}")
    # second tap ratio
    srt=np.sort(taps)[::-1]
    print(f"   tap2/tap1 = {srt[1]/srt[0]:.3e}  (report 9.47e-9/5.31e-10)")
    # independent OOK MC with own RNG
    rng=np.random.default_rng(20261130+i)
    nb=500000
    bits=rng.integers(0,2,nb)
    thr=Pc*0.24/2
    # convolution with taps (taps = power per tap); current for bit j = rc * sum_t tap[t]*bits[j-t]
    sig_len=nb+len(taps)
    tx=np.where(bits==1, Pc*0.24, 0.0)
    rx=np.convolve(tx, taps/taps.sum(), mode='full')[:nb]
    noise=rng.normal(0,receiver['sigma'],nb)
    err=np.count_nonzero((rx+noise>=thr)!=(bits==1))
    print(f"   my OOK MC (own RNG, 500k bits): {err} errors -> BER {err/nb:.6e}; binomial p-value vs CSV ber={ber}: {binom.cdf(err, nb, ber) if err< nb*ber else 1-binom.cdf(err-1,nb,ber):.3g}")

# zero-error upper bound
for nn in (500000,):
    print(f"zero-error 95% one-sided upper for n={nn}: {1-0.05**(1.0/nn):.6e}")

# ---------- 6. slow fading ----------
print()
print('=== 6. 慢衰落 ===')
sf=rd(P+'/5m慢衰落OOK逐帧.csv')
print('rows=',len(sf))
from collections import defaultdict
grp=defaultdict(list)
for r in sf: grp[(r['seed'],float(r['radius_m']))].append(r)
sm=rd(P+'/5m慢衰落OOK汇总.csv')
print('summary rows=',len(sm))
maxdiff=0
for r in sm:
    k=(r['seed'],float(r['radius_m'])); d=grp[k]
    gain=np.array([float(x['channel_gain']) for x in d]); cber=np.array([float(x['conditional_ber']) for x in d])
    pw=np.array([float(x['power_w']) for x in d]); pon=np.array([float(x['power_on_w']) for x in d])
    assert r['method'] in r['method']
    mg=gain.mean(); mb=cber.mean()
    # analytic per-frame recalc
    I1=pon*0.24; mine=0.5*erfc(I1/(2*math.sqrt(2)*2e-6))
    d_ber=np.max(np.abs(mine-cber))
    mgain_rel=abs(mg-float(r['mean_gain']))/abs(float(r['mean_gain']))
    mber_rel=abs(mb-float(r['mean_ber']))/abs(float(r['mean_ber']))
    nofade=0.5*erfc(pw[0]*0.24/(2*math.sqrt(2)*2e-6))
    nf_rel=abs(nofade-float(r['no_fade_ber']))/float(r['no_fade_ber'])
    print(f"{r['seed']} R={r['radius_m']}: frames={len(d)(0) if False else len(d)} vs {r['frames_used']}; mean_gain mine={mg:.10f} rep={r['mean_gain']} rel={mgain_rel:.2e}; mean_ber mine={mb:.10g} rep={r['mean_ber']} rel={mber_rel:.2e}; per-frame |dBERR|max={d_ber:.2e}; no_fade rel={nf_rel:.2e}")
    maxdiff=max(maxdiff,mgain_rel,mber_rel,d_ber,nf_rel)
print('slow-fading max relative diff:',maxdiff)
print('BER range over 3 seeds: R3', min(float(r['mean_ber']) for r in sm if float(r['radius_m'])==0.003), max(float(r['mean_ber']) for r in sm if float(r['radius_m'])==0.003))
print('BER range 0.55mm:', min(float(r['mean_ber']) for r in sm if float(r['radius_m'])==0.00055), max(float(r['mean_ber']) for r in sm if float(r['radius_m'])==0.00055))
print('mean_gain uW R3:', [round(float(r['mean_gain'])*1e6,4) for r in sm if float(r['radius_m'])==0.003])
print('mean_gain uW R055:', [round(float(r['mean_gain'])*1e6,4) for r in sm if float(r['radius_m'])==0.00055])
# stage-four 100-frame source check
old=r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/结果'
for seed in ('638000','638001','638002'):
    rows=rd(f'{old}/序列{seed}_ABC功率与形态.csv')
    c=[x for x in rows if x.get('case')=='C']
    r3=np.mean([float(x['R3_W']) for x in c]); r055=np.mean([float(x['R055_W']) for x in c])
    rep3=[float(r['mean_gain']) for r in sm if r['seed']==seed and float(r['radius_m'])==0.003][0]
    rep055=[float(r['mean_gain']) for r in sm if r['seed']==seed and float(r['radius_m'])==0.00055][0]
    print(f"  src {seed}: n={len(c)} meanR3={r3*1e6:.6f}uW rep={rep3*1e6:.6f}uW rel={abs(rep3-(r3/1e-3)/(1/1e-3)*1e-3)/rep3 if False else abs(rep3-r3/1e-3)/(r3/1e-3):.2e}; meanR055={r055*1e6:.6f} rep={rep055*1e6:.6f} rel={abs(rep055-r055/1e-3)/(r055/1e-3):.2e}")

# ---------- 7. minimal regression ----------
print()
print('=== 7. 最小回归 ===')
reg=rd(P+'/CIR与OOK最小回归.csv')
for r in reg:
    print(r)
p0=0.5*erfc(1.5/math.sqrt(2)); k=33380; nn=500000
ph=k/nn; z=(ph-p0)/math.sqrt(p0*(1-p0)/nn)
print(f'theory .5*erfc(1.5/sqrt2)={p0:.15f}  observed={ph:.10f}  z={z:.10f}  (CSV z=-0.133672277324637)')
print(f'theory from CSV {float(reg[1]["theory_ber"]):.15f}')
# power-tap binning closure from MAT probe: verify sum tap == ballistic+scatter and mean delay consistency
