/* Research-only C port of s3_advance.m. Same medium and midpoint queries. */
#include "mex.h"
#include <math.h>
#include <stddef.h>

typedef struct { double x,y,z; } Vec;
typedef struct {
    double half,core,grid_half,dx,dz,n0,L,hmax;
    size_t n,layers;
    int profile,is_single;
    const void *grid;
} Medium;

static double read_scalar(const mxArray *s,const char *field) {
    const mxArray *f=mxGetField(s,0,field);
    if (!f || mxGetNumberOfElements(f)!=1) mexErrMsgTxt("Missing scalar medium field.");
    return mxGetScalar(f);
}
static Vec make_vec(double x,double y,double z) { Vec a={x,y,z}; return a; }
static Vec plus(Vec a,Vec b,double h) { return make_vec(a.x+h*b.x,a.y+h*b.y,a.z+h*b.z); }
static double dot(Vec a,Vec b) { return a.x*b.x+a.y*b.y+a.z*b.z; }
static Vec unit(Vec a) {
    double n=sqrt(dot(a,a));
    return make_vec(a.x/n,a.y/n,a.z/n);
}
static double clamp(double x,double lo,double hi) { return fmax(lo,fmin(x,hi)); }
static double grid_at(const Medium *m,size_t i) {
    return m->is_single ? ((const float *)m->grid)[i] : ((const double *)m->grid)[i];
}
static void taper(double x,const Medium *m,double *f,double *df) {
    double width=m->half-m->core, t=clamp((fabs(x)-m->core)/width,0,1), a=1-t;
    *f=a*a*(1+2*t);
    *df=-6*t*a*((x>0)-(x<0))/width;
}
static Vec acceleration(Vec p,Vec d,const Medium *m,double *dn) {
    double qx,qy,fx,fy,z,v00,v10,v01,v11,v0,v1,v,vx,vy,g,gz,wx,wy,dwx,dwy,w,nd,projection;
    size_t x0,y0,x1,y1,offset,n=m->n,k;
    Vec grad;
    if(dn) *dn=0.0;
    if (fabs(p.x)>=m->half || fabs(p.y)>=m->half || p.z<=0 || p.z>=m->L)
        return make_vec(0,0,0);
    qx=(p.x+m->grid_half)/m->dx; qy=(p.y+m->grid_half)/m->dx;
    x0=(size_t)floor(qx); y0=(size_t)floor(qy);
    fx=qx-(double)x0; fy=qy-(double)y0;
    if (x0>=n) x0%=n;
    if (y0>=n) y0%=n;
    x1=x0+1==n ? 0 : x0+1; y1=y0+1==n ? 0 : y0+1;
    z=p.z/m->dz; k=(size_t)floor(z);
    if (k>=m->layers) k=m->layers-1;
    z=clamp(z-(double)k,0,1);
    offset=k*n*n;
    v00=grid_at(m,offset+x0*n+y0); v10=grid_at(m,offset+x1*n+y0);
    v01=grid_at(m,offset+x0*n+y1); v11=grid_at(m,offset+x1*n+y1);
    v0=v00+fx*(v10-v00); v1=v01+fx*(v11-v01); v=v0+fy*(v1-v0);
    vx=((1-fy)*(v10-v00)+fy*(v11-v01))/m->dx; vy=(v1-v0)/m->dx;
    {
        double z2=z*z, t=1-z, t2=t*t;
        if (m->profile==1) { g=30*z2*t2/m->dz; gz=60*z*t*(1-2*z)/(m->dz*m->dz); }
        else if (m->profile==2) { g=140*z2*z*t2*t/m->dz; gz=420*z2*t2*(1-2*z)/(m->dz*m->dz); }
        else { g=60*z2*z*t2/m->dz; gz=60*z2*t*(3-5*z)/(m->dz*m->dz); }
    }
    taper(p.x,m,&wx,&dwx); taper(p.y,m,&wy,&dwy);
    w=wx*wy; nd=m->n0+g*w*v;
    if(dn) *dn=g*w*v;
    grad=make_vec(g*(w*vx+dwx*wy*v),g*(w*vy+dwy*wx*v),gz*w*v);
    projection=dot(d,grad);
    return make_vec((grad.x-d.x*projection)/nd,(grad.y-d.y*projection)/nd,(grad.z-d.z*projection)/nd);
}
static void midpoint(Vec p,Vec d,double h,const Medium *m,Vec *p1,Vec *d1,double *dn) {
    Vec a=acceleration(p,d,m,NULL), dmid=unit(plus(d,a,h/2));
    Vec amid=acceleration(plus(p,d,h/2),dmid,m,dn);
    *p1=plus(p,dmid,h); *d1=unit(plus(d,amid,h));
}
static void slab(double p,double d,double half,double *lo,double *hi) {
    if (d==0) {
        *lo=-mxGetInf(); *hi=fabs(p)>=half ? -mxGetInf() : mxGetInf();
    } else {
        double a=(-half-p)/d,b=(half-p)/d;
        *lo=fmin(a,b); *hi=fmax(a,b);
    }
}
static void trace(Vec *p,Vec *d,double budget,const Medium *m,double *arc,double *code,double *peak,double *integral_dn) {
    const double tol=2e-11;
    for (int iter=0;iter<30000;++iter) {
        double zhit=mxGetInf(),x0,x1,y0,y1,entry,leave,left=budget-*arc,h;
        int inside;
        Vec p1,d1;
        double dn_mid=0.0;
        if(d->z>0) zhit=fmax(0,(m->L-p->z)/d->z);
        if(d->z<0) zhit=fmax(0,-p->z/d->z);
        slab(p->x,d->x,m->half,&x0,&x1); slab(p->y,d->y,m->half,&y0,&y1);
        entry=fmax(0,fmax(x0,y0)); leave=fmin(x1,y1);
        inside=entry<=tol && leave>tol;
        h=fmin(left,zhit);
        if(!inside && leave>entry+tol) h=fmin(h,entry);
        if(inside) h=fmin(h,fmin(m->hmax,.65*m->dx/fmax(fabs(d->x),fabs(d->y))));
        if(!mxIsFinite(h)||h<0) mexErrMsgTxt("Nonfinite ray step.");
        if(inside) {
            midpoint(*p,*d,h,m,&p1,&d1,&dn_mid);
            if(p1.z>m->L+tol||p1.z< -tol) {
                int front=p1.z>m->L;
                double lo=0,hi=h;
                for(int j=0;j<26;++j) {
                    double mid=(lo+hi)/2;
                    midpoint(*p,*d,mid,m,&p1,&d1,NULL);
                    if(front ? p1.z>=m->L : p1.z<=0) hi=mid;
                    else lo=mid;
                }
                h=hi; midpoint(*p,*d,h,m,&p1,&d1,&dn_mid);
            }
        } else { p1=plus(*p,*d,h); d1=*d; }
        *integral_dn+=h*dn_mid;
        *arc+=h; *peak=fmax(*peak,fmax(fabs(p1.x),fabs(p1.y)));
        if(p1.z>=m->L-tol && d1.z>0) { p1.z=m->L; *code=1; }
        else if(p1.z<=tol && d1.z<0) { p1.z=0; *code=2; }
        *p=p1; *d=d1;
        if(*code || budget-*arc<=tol) return;
    }
    mexErrMsgTxt("Ray step limit exceeded.");
}
void mexFunction(int nlhs,mxArray **plhs,int nrhs,const mxArray **prhs) {
    Medium m;
    const mxArray *s,*grid;
    const double *x,*d,*budget;
    double *xo,*do_,*length,*code,*peak,*integral_dn;
    size_t n;
    if(nlhs!=6 || nrhs!=4) mexErrMsgTxt("Six outputs and four inputs required.");
    if(!mxIsDouble(prhs[0])||!mxIsDouble(prhs[1])||!mxIsDouble(prhs[2])||!mxIsStruct(prhs[3]))
        mexErrMsgTxt("Unexpected array types.");
    n=mxGetM(prhs[0]); s=prhs[3]; grid=mxGetField(s,0,"projected");
    if(mxGetN(prhs[0])!=3 || mxGetM(prhs[1])!=n || mxGetN(prhs[1])!=3 ||
        mxGetNumberOfElements(prhs[2])!=n || !grid || !(mxIsSingle(grid)||mxIsDouble(grid)))
        mexErrMsgTxt("Invalid ray or medium dimensions.");
    m.half=read_scalar(s,"half"); m.core=read_scalar(s,"core");
    m.grid_half=read_scalar(s,"grid_half"); m.dx=read_scalar(s,"dx"); m.dz=read_scalar(s,"dz");
    m.n=(size_t)read_scalar(s,"n"); m.n0=read_scalar(s,"n0"); m.L=read_scalar(s,"L"); m.hmax=read_scalar(s,"hmax");
    m.profile=(int)read_scalar(s,"profile"); m.is_single=mxIsSingle(grid); m.grid=mxGetData(grid);
    if(m.n<2||m.dx<=0||m.dz<=0||m.half<=m.core||m.hmax<=0||m.profile<1||m.profile>3)
        mexErrMsgTxt("Invalid medium geometry.");
    m.layers=mxGetNumberOfElements(grid)/(m.n*m.n);
    if(!m.layers||mxGetNumberOfElements(grid)!=m.layers*m.n*m.n) mexErrMsgTxt("Invalid projected grid.");
    x=mxGetPr(prhs[0]); d=mxGetPr(prhs[1]); budget=mxGetPr(prhs[2]);
    plhs[0]=mxCreateDoubleMatrix(n,3,mxREAL); plhs[1]=mxCreateDoubleMatrix(n,3,mxREAL);
    for(int i=2;i<6;++i) plhs[i]=mxCreateDoubleMatrix(n,1,mxREAL);
    xo=mxGetPr(plhs[0]); do_=mxGetPr(plhs[1]);
    length=mxGetPr(plhs[2]); code=mxGetPr(plhs[3]); peak=mxGetPr(plhs[4]); integral_dn=mxGetPr(plhs[5]);
    for(size_t i=0;i<n;++i) {
        Vec p=make_vec(x[i],x[n+i],x[2*n+i]),q=make_vec(d[i],d[n+i],d[2*n+i]);
        peak[i]=fmax(fabs(p.x),fabs(p.y));
        trace(&p,&q,budget[i],&m,length+i,code+i,peak+i,integral_dn+i);
        xo[i]=p.x; xo[n+i]=p.y; xo[2*n+i]=p.z;
        do_[i]=q.x; do_[n+i]=q.y; do_[2*n+i]=q.z;
    }
}
