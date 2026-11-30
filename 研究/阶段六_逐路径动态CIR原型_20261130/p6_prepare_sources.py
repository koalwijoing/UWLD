from pathlib import Path

root=Path(__file__).resolve().parent
old=root.parent/"动态散射阶段三预算补充_20261129"


def rev(s, before, after):
    if s.count(before)!=1:
        raise ValueError(f"Unmatched patch anchor: {before}")
    return s.replace(before, after)


def compiler_copy():
    s=(old/"u3_ray_mex.c").read_text(encoding="utf-8-sig")
    for a,b in [
        ("static Vec acceleration(Vec p,Vec d,const Medium *m) {","static Vec acceleration(Vec p,Vec d,const Medium *m,double *dn) {"),
        ("    Vec grad;","    Vec grad;\n    if(dn) *dn=0.0;"),
        ("    w=wx*wy; nd=m->n0+g*w*v;","    w=wx*wy; nd=m->n0+g*w*v;\n    if(dn) *dn=g*w*v;"),
        ("Vec *p1,Vec *d1) {","Vec *p1,Vec *d1,double *dn) {"),
        ("acceleration(p,d,m),","acceleration(p,d,m,NULL),"),
        ("acceleration(plus(p,d,h/2),dmid,m);","acceleration(plus(p,d,h/2),dmid,m,dn);"),
        ("double *arc,double *code,double *peak) {","double *arc,double *code,double *peak,double *integral_dn) {"),
        ("        Vec p1,d1;","        Vec p1,d1;\n        double dn_mid=0.0;"),
        ("            midpoint(*p,*d,h,m,&p1,&d1);","            midpoint(*p,*d,h,m,&p1,&d1,&dn_mid);"),
        ("midpoint(*p,*d,mid,m,&p1,&d1);","midpoint(*p,*d,mid,m,&p1,&d1,NULL);"),
        ("h=hi; midpoint(*p,*d,h,m,&p1,&d1);","h=hi; midpoint(*p,*d,h,m,&p1,&d1,&dn_mid);"),
        ("        *arc+=h;","        *integral_dn+=h*dn_mid;\n        *arc+=h;"),
        ("double *xo,*do_,*length,*code,*peak;","double *xo,*do_,*length,*code,*peak,*integral_dn;"),
        ('if(nlhs!=5 || nrhs!=4) mexErrMsgTxt("Five outputs and four inputs required.");',
         'if(nlhs!=6 || nrhs!=4) mexErrMsgTxt("Six outputs and four inputs required.");'),
        ("for(int i=2;i<5;++i)","for(int i=2;i<6;++i)"),
        ("peak=mxGetPr(plhs[4]);","peak=mxGetPr(plhs[4]); integral_dn=mxGetPr(plhs[5]);"),
        ("length+i,code+i,peak+i);","length+i,code+i,peak+i,integral_dn+i);"),
    ]:
        s=rev(s,a,b)
    (root/"p6_ray_mex.c").write_text(s,encoding="utf-8")


def conditional_copy():
    s=(old/"u3_conditional.m").read_text(encoding="utf-8-sig")
    s=rev(s,"function [scores,map,exposure,top] = u3_conditional",
          "function [scores,map,exposure,top,events] = p6_conditional")
    s=rev(s,"[endpos,outdir,len,code,peak] = u3_advance", "[endpos,outdir,len,code,peak,dn] = p6_advance")
    at="keep=take(:,1);"
    s=rev(s,at, """event=valid & any(take(:,1:3),2) & value>0;
events=struct('source_local',id(event),'slot',floor((find(event)-1)/m)+1, ...
    'xyz_m',endpos(event,:),'exit_dir',outdir(event,:),'last_dir',v(event,:), ...
    'leg_m',len(event),'leg_dn_m',dn(event),'weight_fraction',value(event), ...
    'window',take(event,1),'aperture',take(event,2:3));
"""+at)
    (root/"p6_conditional.m").write_text(s,encoding="utf-8")


def trace_copy():
    s=(old/"u3_trace.m").read_text(encoding="utf-8-sig")
    for a,b in [
        ("function r = u3_trace","function r = p6_trace"),
        ('    options.backend (1,1) string {mustBeMember(options.backend,["matlab","mex"])} = "mex"\n',''),
        ("if ~isempty(medium), medium.use_mex=options.backend==\"mex\"; end",""),
        ("path = zeros(N,1);","path = zeros(N,1);\nindexPath=zeros(N,1);\npacket=p.input_w/N;\nparts={};\nvertices={};"),
        ("[pos(ids,:),dir(ids,:),ds,code,peak] = u3_advance",
         "[pos(ids,:),dir(ids,:),ds,code,peak,dn] = p6_advance"),
        ("    path(ids) = path(ids)+ds;","    path(ids) = path(ids)+ds;\n    indexPath(ids)=indexPath(ids)+dn;"),
        ("    lastCollision(ids,:)=pos(ids,:);","""    lastCollision(ids,:)=pos(ids,:);
    vertices{end+1}=[ids,order(ids)+1,pos(ids,:),dir(ids,:),path(ids),indexPath(ids)]; %#ok<AGROW>"""),
        ("[scores,addedMap,exposure,top] = u3_conditional","[scores,addedMap,exposure,top,E] = p6_conditional"),
        ("            if options.detail\n", """            ep=use(E.source_local);
            parts{end+1}=assemble_events(ep,order(ep)+1,2,E.slot,E.xyz_m,E.exit_dir,E.last_dir, ...
                path(ep),E.leg_m,indexPath(ep),E.leg_dn_m,packet*E.weight_fraction,E.window,E.aperture); %#ok<AGROW>
            if options.detail
"""),
        ("packet = p.input_w/N;\nweight","weight"),
        ("keep = actual(:,1)>0 & ~terminal;", """keep = actual(:,1)>0 & ~terminal;
sel=find(any(actual(:,1:3)>0,2) & ~terminal);
missing=nan(numel(sel),1);
parts{end+1}=assemble_events(sel,order(sel),1,zeros(numel(sel),1),pos(sel,:),dir(sel,:), ...
    nan(numel(sel),3),missing,missing,missing,missing,weight(sel),receive(sel,1),receive(sel,2:3));
parts{end}(:,16:17)=[path(sel),indexPath(sel)];  % whole path for the ordinary branch
events=vertcat(parts{:});
if isempty(vertices)
    history=zeros(0,10);
else
    history=vertcat(vertices{:});
    last=accumarray(events(:,1),events(:,2),[N,1],@max,0);
    history=history(history(:,2)<=last(history(:,1)),:);
end"""),
        ("r = struct('first_flight_m'","r = struct('events',events,'collision_history',history,'first_flight_m'"),
        ("function r=stream(seed,sub)", """function evt=assemble_events(parent,order,type,slot,xyz,direction,legDirection,prefix,leg,prefixDn,legDn,power,window,disk)
evt=[parent,order,repmat(type,numel(parent),1),slot,xyz,direction,legDirection,prefix,leg, ...
    prefix+leg,prefixDn+legDn,power,double(window),double(disk),prefixDn,legDn];
end

function r=stream(seed,sub)""")
    ]:
        s=rev(s,a,b)
    (root/"p6_trace.m").write_text(s,encoding="utf-8")


if __name__=="__main__":
    compiler_copy()
    conditional_copy()
    trace_copy()

