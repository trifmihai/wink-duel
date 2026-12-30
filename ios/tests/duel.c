// Matches between classes in Wink Duel, 2 to 4 players, every tap fires. Build: cc -O2 -o duel duel.c -lm. Run: WARD=50 WARDT=3.5 HIDE=3 N=8000 ./duel 130 23 13 1.1 240 11 22 2.9 100 28 9 0 (life, damage, bullets, seconds longer to reload; Soldier, Tank, Assassin). ABIL=0: no abilities. SEE UNSEEN ON OFF PON POFF SPRAY LOAD0 LOAD1: what it assumes about rooms and people.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdint.h>
typedef struct { double life, dmg; int mag; double load; } K;      // load: seconds added to each reload
static K k[3]; static double WARD=40, WARDT=4, BLIND=1, HIDE=3, DOUBLE=2, FIRST0=8, FIRST1=15, EV0=30, EV1=45; static int ABIL=1;
static long SH=0,HT=0; static double SEE=2.5, UNSEEN=3, ON=.6, OFF=.9, PON=.6, POFF=.05, SPRAY=.7, LOAD0=.8, LOAD1=2.3, FAR=1;
static double G(const char*n,double d){ const char*v=getenv(n); return v?atof(v):d; }
typedef struct { uint64_t s; } Rn; static double U(Rn*r){ r->s^=r->s<<13; r->s^=r->s>>7; r->s^=r->s<<17; return (r->s>>11)*(1./9007199254740992.); }
static double X(Rn*r,double m){ return -m*log(1-U(r)); } static double B(Rn*r,double a,double b){ return a+(b-a)*U(r); }
typedef struct { int c, ko, ammo, on, dbl, has, target, shots, hits; double tap, skill, life, dead, prot, next, load, aimf, blind, hide, wardt, ward, abil; } P;
// kos>0: first to kos. else: secs seconds. returns winner (-1 draw). ttk: seconds from the first hit on a full player to their fall, summed.
static int match(Rn*r,int n,const int*c,const double*tap,const double*skill,int kos,double secs,double*len,double*ttk,int*nt){
  P p[4]; memset(p,0,sizeof p); int vis[4][4]={0}; double vf[4][4], fh[4]; const double dt=.02;
  for(int i=0;i<n;i++){ p[i].c=c[i]; p[i].life=k[c[i]].life; p[i].ammo=k[c[i]].mag; p[i].tap=tap[i]; p[i].skill=skill[i]; p[i].abil=B(r,FIRST0,FIRST1)+X(r,2.5); p[i].aimf=X(r,OFF); p[i].target=-1; fh[i]=-1; for(int j=0;j<n;j++) vf[i][j]=X(r,UNSEEN*(n-1)); }
  for(double t=0;;t+=dt){
    if(kos==0&&t>=secs||t>600){ int b=0,d=0; for(int i=1;i<n;i++){ if(p[i].ko>p[b].ko||(p[i].ko==p[b].ko&&p[i].hits>p[b].hits)) b=i; } for(int i=0;i<n;i++) if(i!=b&&p[i].ko==p[b].ko&&p[i].hits==p[b].hits) d=1; *len=t; return d?-1:b; }
    for(int i=0;i<n;i++) for(int j=i+1;j<n;j++) if(t>vf[i][j]){ vis[i][j]=vis[j][i]=!vis[i][j]; vf[i][j]=t+X(r,vis[i][j]?SEE:UNSEEN*(n-1)); }
    int s0=U(r)*n;
    for(int q=0;q<n;q++){ int i=(q+s0)%n; P*a=&p[i]; K*kk=&k[a->c];
      if(a->dead>0){ if(t<a->dead) continue; a->dead=0; a->life=kk->life; a->ammo=kk->mag; a->prot=t+2; a->load=0; a->hide=a->wardt=0; a->ward=0; a->dbl=0; if(a->abil<t+10) a->abil=t+10; fh[i]=-1; }
      if(!a->has&&ABIL&&t>a->abil) a->has=1;
      if(a->hide>0&&t>=a->hide){ a->hide=0; a->dbl=1; }
      if(t>=a->wardt) a->ward=0;
      // who is in view
      int g=-1; if(a->target>=0&&vis[i][a->target]&&p[a->target].dead==0&&p[a->target].hide==0) g=a->target; else for(int m=0;m<n;m++){ int j=(m+q)%n; if(j!=i&&vis[i][j]&&p[j].dead==0&&p[j].hide==0){ g=j; break; } } a->target=g;
      if(t>a->aimf){ a->on=!a->on; a->aimf=t+X(r,a->on?ON*a->skill:OFF/a->skill); }
      // reload: when empty, or half empty with nobody in view
      if(a->load>0){ if(t>=a->load){ a->load=0; a->ammo=kk->mag; } } else if(a->ammo<=0||(g<0&&a->ammo*2<=kk->mag)) a->load=t+B(r,LOAD0,LOAD1)+kk->load;
      // the ability
      if(a->has&&t>=a->blind&&a->hide==0){ int threat=0; for(int j=0;j<n;j++) if(j!=i&&vis[i][j]&&p[j].dead==0&&p[j].hide==0) threat=1;
        int use=a->c==0?threat&&a->ammo>1&&a->load==0:a->c==1?threat&&(a->life<kk->life):threat&&(a->load>0||a->life<=kk->life*.6);
        if(use){ a->has=0; a->abil=t+B(r,EV0,EV1)+X(r,2.5); if(a->c==0){ for(int j=0;j<n;j++) if(j!=i&&p[j].dead==0&&t>p[j].prot) p[j].blind=t+BLIND+.3; } else if(a->c==1){ a->ward=WARD; a->wardt=t+WARDT; } else a->hide=t+HIDE; } }
      if(g<0||a->load>0||a->ammo<=0||t<a->blind||a->hide>0||t<a->next) continue;
      if(!a->on&&U(r)>SPRAY){ a->next=t+1/a->tap; continue; }
      P*b=&p[g]; double gap=1/a->tap; a->next=(a->next>t-dt?a->next:t)+gap*B(r,.7,1.3); a->ammo--; a->shots++; SH++; int two=a->dbl; a->dbl=0;
      if(t<b->prot||U(r)>(a->on?PON:POFF)) continue;
      double d=kk->dmg*(two?DOUBLE:1); a->hits++; HT++; if(fh[g]<0) fh[g]=t;
      if(b->ward>0){ double w=b->ward<d?b->ward:d; b->ward-=w; d-=w; if(b->ward<=0) b->wardt=0; }
      b->life-=d; if(b->life<=0){ *ttk+=t-fh[g]; (*nt)++; b->dead=t+6; b->hide=0; a->ko++; if(kos&&a->ko>=kos){ *len=t; return i; } } } }
}
static double duel(int a,int b,double ta,double tb,double sa,double sb,int N,double*T,double*L){ double w=0,l=0,tk=0; int nt=0;
  for(int i=0;i<N;i++){ Rn r={0x9E3779B97F4A7C15ULL*(i+1)^(a*7+b*31+1)}; for(int z=0;z<5;z++) U(&r); int c[2]={a,b}; double t[2]={ta,tb},s[2]={sa,sb},len; if(i&1){ c[0]=b;c[1]=a;t[0]=tb;t[1]=ta;s[0]=sb;s[1]=sa; } int v=match(&r,2,c,t,s,3,0,&len,&tk,&nt); if(v<0) w+=.5; else w+=(v^(i&1))==0; l+=len; }
  if(T)*T=tk/nt; if(L)*L=l/N; return 100*w/N; }
int main(int n,char**v){
  if(n<13){ puts("usage: duel life dmg bullets load  (three times: Soldier Tank Assassin)  [short]"); return 1; }
  for(int i=0;i<3;i++){ k[i].life=atof(v[1+i*4]); k[i].dmg=atof(v[2+i*4]); k[i].mag=atoi(v[3+i*4]); k[i].load=atof(v[4+i*4]); }
  WARD=G("WARD",WARD); WARDT=G("WARDT",WARDT); BLIND=G("BLIND",BLIND); HIDE=G("HIDE",HIDE); DOUBLE=G("DOUBLE",DOUBLE); FIRST0=G("FIRST0",FIRST0); FIRST1=G("FIRST1",FIRST1); EV0=G("EV0",EV0); EV1=G("EV1",EV1); ABIL=G("ABIL",1); SEE=G("SEE",SEE); UNSEEN=G("UNSEEN",UNSEEN); ON=G("ON",ON); OFF=G("OFF",OFF); PON=G("PON",PON); POFF=G("POFF",POFF); SPRAY=G("SPRAY",SPRAY); LOAD0=G("LOAD0",LOAD0); LOAD1=G("LOAD1",LOAD1);
  int N=G("N",4000), sh=n>13; const char*nm="STA"; double taps[3]={3,6,9}, sk[3]={.6,1,1.6}; const char*skn[3]={"poor aim","usual aim","good aim"}; int pr[3][2]={{0,1},{0,2},{1,2}}; double worst=0,sum=0; int cnt=0;
  if(!sh){ printf("hits to knock out (row shoots column)   S   T   A   | most damage in one magazine\n"); for(int i=0;i<3;i++){ printf("%26c            ",nm[i]); for(int j=0;j<3;j++) printf("%4.0f",ceil(k[j].life/k[i].dmg)); printf("   | %.0f\n",k[i].dmg*k[i].mag); }
    printf("\nwins of the first class, equal players   S>T  S>A  T>A\n"); }
  for(int s=0;s<3;s++) for(int x=0;x<3;x++){ if(!sh) printf("%-10s %.0f taps a second                ",skn[s],taps[x]); for(int q=0;q<3;q++){ double w=duel(pr[q][0],pr[q][1],taps[x],taps[x],sk[s],sk[s],N,0,0); if(!sh) printf("%4.0f ",w); double e=fabs(w-50); if(e>worst) worst=e; sum+=e*e; cnt++; } if(!sh) puts(""); }
  if(sh){ printf("%.2f %.2f\n",worst,sqrt(sum/cnt)); return 0; }
  printf("furthest from 50: %.1f, typical: %.1f\n\n",worst,sqrt(sum/cnt));
  printf("same class, 9 taps against 3 / good aim against usual / seconds from first hit to down / length of a match\n"); for(int c=0;c<3;c++){ double T,L; double a=duel(c,c,9,3,1,1,N,0,0), b=duel(c,c,6,6,1.6,1,N,0,0); duel(c,c,6,6,1,1,N,&T,&L); printf("  %c  %3.0f%% / %3.0f%% / %.1f s / %.0f s\n",nm[c],a,b,T,L); }
  printf("seconds from first hit to down, 6 taps: "); for(int q=0;q<3;q++){ double T,L; duel(pr[q][0],pr[q][1],6,6,1,1,N,&T,&L); printf("%c-%c %.1f s (match %.0f s)  ",nm[pr[q][0]],nm[pr[q][1]],T,L); } puts("");
  printf("everyone against everyone, 2 minutes, wins:"); for(int g=0;g<2;g++) for(int x=0;x<3;x++){ int w[3]={0}; int M=N/2,cn[3]={0}; double len,tk=0; int nt=0; for(int i=0;i<M;i++){ Rn r={0xD1B54A32D192ED03ULL*(i+1)}; for(int z=0;z<5;z++) U(&r); int m=3+g,c[4]={0,1,2,i/6%3}; for(int z=m-1;z>0;z--){ int y=U(&r)*(z+1),h=c[z]; c[z]=c[y]; c[y]=h; } double t[4]={taps[x],taps[x],taps[x],taps[x]},s[4]={1,1,1,1}; for(int z=0;z<m;z++) cn[c[z]]++; int q=match(&r,m,c,t,s,0,120,&len,&tk,&nt); if(q>=0) w[c[q]]++; } printf("%s%d players %.0f taps  S %.0f  T %.0f  A %.0f",x?" | ":"\n  ",3+g,taps[x],100.*w[0]/cn[0],100.*w[1]/cn[1],100.*w[2]/cn[2]); } printf("\nshots that hit: %.0f%%",100.*HT/SH); puts("\n  (even would be 33 with 3 players, 25 with 4)");
}
