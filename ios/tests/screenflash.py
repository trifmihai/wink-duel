# What the screen does while you tap fast and get hit fast. Port of the picture's shader for an even grey room, and of the envelopes in Field.swift.
# Counts flashes the way WCAG 2.3.1 does: a pair of opposite changes of 10% or more of full brightness (darker one below 0.8), on at least a quarter of the screen, in any one second.
import numpy as np, itertools
ys,xs=np.mgrid[-1:1:26j,-1:1:12j]; asp=0.46; px,py=xs*asp,ys; r=np.hypot(px,py)*1.0
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
m=np.hypot((px-.1),(py+.95)*.8); GL=np.exp(-m*m*3.2); edge1=.5*ss(.34,1.2,r); edge2=ss(.2,1.,r)
DISK=np.hypot(px,py)<.33     # a near opponent: the circle covers about a third of the width... on a quarter of the screen
W=np.array([.3,.59,.11])
def shade(L,expo,glow,low,beat,disk,hurt):
    c=np.full(xs.shape+(3,),L*expo*1.18); l=c@W; c=np.minimum(c*1.16,1); c=c*c*(3-2*c)*.85+c*.15
    lo=np.stack([l*1.05+.05,l*.42,l*.27],-1); c=c*(1-low*.62)+lo*low*.62; c=np.maximum(c,[.018,.022,.026])
    mz=(glow*GL)[...,None]; lz=np.minimum(1,c@W)[...,None]
    c=c*(1-mz*lz)+c*np.array([1.25,.86,.5])*mz*lz+np.array([1,.66,.3])*mz*(1-lz); c=c*(1-edge1-(low*.25+beat*.34)*edge2)[...,None]
    if disk>0: c=np.where(DISK[...,None],c*(1-disk)+np.array([1,.18,.2])*disk,c)
    h=(hurt*.7*ss(.45,1,r/1.05))[...,None]; c=c*(1-h)+np.array([.25,.02,.005])*h
    c=np.clip(c,0,1); lin=np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4); return lin@np.array([.2126,.7152,.0722])
def run(L,tap,hurt,land,beatp,new,secs=8,fps=60):
    sc=dict(expo=1.,glow=0.,red=0.,beat=0.,hurtn=0.); sore=0; blink=-9; first=-9; day=max(0,min(1,(L*200-60)/50)); rng=np.random.default_rng(1)
    nt,nh,nb=.0,.05,.1; out=[]
    for i in range(secs*fps):
        t=i/fps
        if t>=nt:
            nt+=tap/1000
            free=t-blink>.4
            if free and (not new or sore==0): blink=t; sc['glow']=1; sc['expo']=.72+.18*day
            if rng.random()<land:
                if new:
                    f=t-blink>.4
                    if f: blink=t
                    if (f or t-blink<.16) and t-first>.36: first=t
                elif t-first>.36: first=t
        if hurt and t>=nh:
            nh+=hurt/1000
            if new: sore=1
            else:
                sc['red']=1
                if t-blink>.4: blink=t; sc['expo']=.6; sc['hurtn']=1
        if beatp and t>=nb: nb+=beatp/1000; sc['beat']=1
        if new and sore and t-blink>.4: blink=t; sc['red']=sc['hurtn']=sore; sc['expo']=.6; sore=0
        for k,to,s in [('expo',1,.28),('glow',0,.075),('red',0,.7),('beat',0,.13),('hurtn',0,.45)]: sc[k]+=(to-sc[k])*(1-np.exp(-1/fps/s))
        lit=t-first; d=max(0,min(.5,.5*(1-(lit-.1)/.18)))
        out.append(shade(L,sc['expo'],sc['glow'],sc['red'],sc['beat'],d,sc['hurtn']))
    return np.array(out)
def flashes(a,fps=60):
    # per cell: moments of swings of 10% or more. Then any second in which more than a quarter of the screen has more than n flashes.
    T,H,Wd=a.shape; sw=np.zeros((T,H*Wd),int); a=a.reshape(T,-1)
    for c in range(a.shape[1]):
        v=a[:,c]; lo=hi=v[0]; d=0
        for i in range(1,T):
            x=v[i]
            if d>=0:
                if x>hi: hi=x
                if hi-x>=.1 and x<.8: sw[i,c]=1; d=-1; lo=x
            if d<=0:
                if x<lo: lo=x
                if x-lo>=.1 and lo<.8: sw[i,c]=1; d=1; hi=x
    cs=np.cumsum(np.vstack([np.zeros((1,H*Wd),int),sw]),0); n=(cs[fps:]-cs[:-fps])/2          # two swings make one flash
    q=np.sort(n,1)[:,::-1][:,H*Wd//4]; return q.max()
if __name__=='__main__':
    worst={}
    for new in (False,True):
        for L in (.04,.15,.4,.7):
            for tap,hurt,beatp in itertools.product((60,100,150,300,420),(0,70,130,400,900),(0,430)):
                f=flashes(run(L,tap,hurt,.6,beatp,new)); k=(new,L); 
                if f>worst.get(k,(-1,))[0]: worst[k]=(f,tap,hurt,beatp)
    for k,v in worst.items(): print('new' if k[0] else 'old','room %.2f'%k[1],'most flashes in a second: %.1f  (tap %d ms, hit every %d ms, heartbeat %d ms)'%v)
