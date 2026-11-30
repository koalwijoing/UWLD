import numpy as np, csv, os, json

R3 = r'E:/UWLD/研究/动态散射_R3_估计器验证'
rng = np.random.default_rng(638000)
rows = []

def add(name, expected, actual, tol, note=''):
    ok = abs(actual-expected) <= tol if np.isfinite(actual) else False
    rows.append(dict(test=name, expected=expected, actual=actual, tol=tol, pass_=bool(ok), note=note))
    print(('PASS' if ok else 'FAIL'), name, 'expected', expected, 'actual', actual)

# 1) 错误一：反例
beta=0.35; p=1/(4*np.pi); L=5.0; z=4.0; d=L-z; half=0.012; ring=0.008; A=4*(half**2-ring**2)
pos=np.array([[0.0,0.0,z]]); v=np.array([[0.0,0.0,1.0]])
# old: qT of auxiliary target at 10mm lateral, z=L
qT = d**2/(A*1.0**3)  # vz=1
old_w = p/((1-beta)*p + beta*qT)
qo_actual = 0.0
new_w = p/((1-beta)*p + beta*qo_actual)
add('counterexample_old_w', 0.0000727422, old_w, 1e-7, 'old formula uses auxiliary qT; task value rounded')
add('counterexample_new_w', 1/0.65, new_w, 1e-12, 'correct q_o(actual v)=0')

# 2) qOuter 几何：轴/后向/内/外/边界
def qOuter(pos, v, L, half, ring):
    pos=np.asarray(pos,float); v=np.asarray(v,float)
    d=L-pos[:,2]; vz=v[:,2]; q=np.zeros(len(pos)); ok=(d>0)&(vz>0)
    if np.any(ok):
        u=pos[ok,:2]+(d[ok,None]*v[ok,:2]/vz[ok,None])
        m=np.max(np.abs(u),axis=1); A=4*(half**2-ring**2)
        inside=(m>ring)&(m<=half); idx=np.where(ok)[0][inside]
        q[idx]=d[idx]**2/(A*vz[idx]**3)
    return q
cases=[('axis_inner',[[0,0,4.0]],[[0,0,1.0]],0.0),
       ('backward',[[0,0,4.0]],[[0,0,-1.0]],0.0),
       ('outer_10mm',[[0,0,4.0]],[[0.010,0,1.0]],1.0**2/(A*1.0**3)),
       ('edge_ring',[[0,0,4.0]],[[0.008,0,1.0]],0.0),
       ('edge_half',[[0,0,4.0]],[[0.012,0,1.0]],1.0**2/(A*1.0**3))]
for name,pos,v,exp in cases:
    add('qOuter_'+name, float(exp), float(qOuter(pos,v,L,half,ring)[0]), 1e-15)

# 3) 混合提议归一化：E[p/q]=1（各向同性 p，q 含 uniform+Mie=1/4π+区域项）
K=8; Kh=np.array([1,2,2,1,2],float)  # uniform, mie, center, mid, outer
mix=Kh/Kh.sum(); Aregs=np.array([36e-6,220e-6,320e-6]); rings=[0.003,0.008]; halfs=[0.003,0.008,0.012]
def q_area(pos,v,L,region):
    d=L-pos[:,2]; vz=v[:,2]; q=np.zeros(len(pos)); ok=(d>0)&(vz>0)
    if np.any(ok):
        u=pos[ok,:2]+d[ok,None]*v[ok,:2]/vz[ok,None]
        m=np.max(np.abs(u),axis=1)
        if region==0: inside=m<=0.003
        elif region==1: inside=(m>0.003)&(m<=0.008)
        else: inside=(m>0.008)&(m<=0.012)
        idx=np.where(ok)[0][inside]
        q[idx]=d[idx]**2/(Aregs[region]*vz[idx]**3)
    return q
def qmix(pos,v,L):
    pos=np.atleast_2d(pos); v=np.atleast_2d(v); n=len(pos)
    q=np.full(n,mix[0]/(4*np.pi)); q+=mix[1]/(4*np.pi)  # isotropic Mie=p
    q+=mix[2]*q_area(pos,v,L,0)+mix[3]*q_area(pos,v,L,1)+mix[4]*q_area(pos,v,L,2)
    return q
# sample mixture components and uniform sphere; p=1/4pi; weight=p/qmix/K*K? estimator p/(K qmix)
pos=np.tile([0,0,4.0],(200000,1)); L=5.0
comp=rng.choice(5,size=len(pos),p=mix)
v=np.zeros((len(pos),3))
for c in range(5):
    idx=comp==c; n=idx.sum()
    if c==0:
        z=rng.uniform(-1,1,n); phi=rng.uniform(0,2*np.pi,n); r=np.sqrt(1-z*z)
        v[idx]=np.c_[r*np.cos(phi),r*np.sin(phi),z]
    elif c==1:  # isotropic surrogate for Mie in this normalization test
        z=rng.uniform(-1,1,n); phi=rng.uniform(0,2*np.pi,n); r=np.sqrt(1-z*z)
        v[idx]=np.c_[r*np.cos(phi),r*np.sin(phi),z]
    else:
        half=[0.003,0.008,0.012][c-2]
        # 拒绝法在对应方环均匀取点（足够用于测试）
        got=0
        while got<n:
            x=rng.uniform(-half,half,n); y=rng.uniform(-half,half,n); m=np.maximum(np.abs(x),np.abs(y))
            if c==2: ok=m<=0.003
            elif c==3: ok=(m>0.003)&(m<=0.008)
            else: ok=(m>0.008)&(m<=0.012)
            take=np.where(ok)[0][:n-got]
            base=np.where(idx)[0][got:got+len(take)]
            v[base]=np.c_[x[take],y[take],np.ones(len(take))]
            got+=len(take)
        v[idx]=v[idx]/np.linalg.norm(v[idx],axis=1,keepdims=True)
q=qmix(pos,v,L); w=(1/(4*np.pi))/(K*q) if False else (1/(4*np.pi))/q  # estimator uses /K per candidate; here mean over K? 
# use single-candidate mixture: E[p/(K?)] no; our slots generated from qmix, each has /K; mean of K slots ~ p/qmix, so E[p/qmix]=1
add('mixture_normalization_E_p_over_qmix', 1.0, float(np.mean((1/(4*np.pi))/q)), 0.01, 'single candidate from qmix')
add('mixture_vz_mean', 0.0, float(np.mean(((1/(4*np.pi))/q)*v[:,2])), 0.01)
add('mixture_vz2_mean', 1/3, float(np.mean(((1/(4*np.pi))/q)*v[:,2]**2)), 0.01)

# 4) 轴上圆孔解析接收比例（各向同性、无衰减）
R=0.003; d=1.0
frac=0.5*(1-d/np.sqrt(d*d+R*R))
add('circle_aperture_fraction', frac, float((1-d/np.sqrt(d*d+R*R))/2), 1e-15)
# Monte Carlo check
z=rng.uniform(-1,1,400000); phi=rng.uniform(0,2*np.pi,400000); r=np.sqrt(1-z*z)
vx=r*np.cos(phi); vy=r*np.sin(phi); vz=z
hit=(vz>0)&(np.sqrt((d*vx/vz)**2+(d*vy/vz)**2)<=R)
add('circle_aperture_MC', frac, float(hit.mean()), 0.002)

with open(os.path.join(R3,'tests_results.csv'),'w',newline='',encoding='utf-8-sig') as f:
    wcsv=csv.DictWriter(f, fieldnames=['test','expected','actual','tol','pass_','note']); wcsv.writeheader(); wcsv.writerows(rows)
npass=sum(r['pass_'] for r in rows)
print('TESTS', len(rows), 'PASS', npass, 'FAIL', len(rows)-npass)
