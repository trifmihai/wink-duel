// Matches between the classes of Wink Duel, 2 to 4 players, every tap fires.
// Build: cc -O2 -o duel duel.c -lm -lpthread
// Run:   ./duel S=130,23,13,1.1 T=240,11,22,2.9 A=100,28,9,0 WARD=50 WARDT=3.5 HIDE=3      the whole report
//        S=164,20,15,4.2,0.3,0.33 T=240,10,49,4.8,0.3,0.04 A=58,110,3,2.4 WARD=50 WARDT=3.5 HIDE=3 is build 30.
//        ./duel -s ... one line for searching. ./duel -s < file does one line per line of the file.
// S T A: Soldier, Tank, Assassin = life, damage, bullets, seconds longer to reload, and if wanted: charge, least, armour, heal.
//   charge, least: a shot does its full damage only this many seconds after the last one, and at once only this part of it (0 to 1). Every tap still fires.
//   armour: what each hit loses on this class (at least 1 is left). heal: life a second, once nobody has hit you for 4 seconds.
// HF=1: the Assassin may fire while hidden, which ends Hide; it waits until its aim is on. HFA=1: it also hides just to do that. HFD=2: that shot counts double (1: once). DOUBLE: what the first shot counts after the whole of Hide.
// N: matches for each number. SEED: other random matches. ROUND=0: hits that aren't whole numbers. ABIL=0: no abilities. SEE UNSEEN ON OFF PON POFF SPRAY LOAD0 LOAD1: what it assumes about rooms and people.
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdint.h>
typedef struct { double life, dmg, mag, load, charge, least, armour, heal; } K;
static K k[3]; static double WARD=40, WARDT=4, BLIND=1, HIDE=3, DOUBLE=2, FIRST0=8, FIRST1=15, EV0=30, EV1=45; static int ABIL=1;
static _Thread_local long SH=0,HT=0; static double SEE=2.5, UNSEEN=3, ON=.6, OFF=.9, PON=.6, POFF=.05, SPRAY=.7, LOAD0=.8, LOAD1=2.3, FAR=1, ROUND=1, SEED=0, HF=0, HFA=0, HFD=1;
typedef struct { uint64_t s; } Rn; static double U(Rn*r){ r->s^=r->s<<13; r->s^=r->s>>7; r->s^=r->s<<17; return (r->s>>11)*(1./9007199254740992.); }
static double X(Rn*r,double m){ return -m*log(1-U(r)); } static double B(Rn*r,double a,double b){ return a+(b-a)*U(r); }
typedef struct { int c, ko, ammo, on, dbl, has, target, shots, hits; double tap, skill, life, dead, prot, next, load, aimf, blind, hide, wardt, ward, abil, last, hurt; } P;
// kos>0: first to kos. else: secs seconds. returns winner (-1 draw). ttk: seconds from the first hit on a full player to their fall, summed.
static int match(Rn*r,int n,const int*c,const double*tap,const double*skill,int kos,double secs,double*len,double*ttk,int*nt){
  P p[4]; memset(p,0,sizeof p); int vis[4][4]={0}; double vf[4][4], fh[4]; const double dt=.02; int calm=0;
  for(int i=0;i<n;i++){ p[i].c=c[i]; p[i].life=k[c[i]].life; p[i].ammo=k[c[i]].mag; p[i].tap=tap[i]; p[i].skill=skill[i]; p[i].abil=B(r,FIRST0,FIRST1)+X(r,2.5); p[i].aimf=X(r,OFF); p[i].target=-1; p[i].last=-99; p[i].hurt=-99; fh[i]=-1; for(int j=0;j<n;j++) vf[i][j]=X(r,UNSEEN*(n-1)); }
  for(double t=0;;t+=dt){
    if(kos==0&&t>=secs||t>600){ int b=0,d=0; for(int i=1;i<n;i++){ if(p[i].ko>p[b].ko||(p[i].ko==p[b].ko&&p[i].hits>p[b].hits)) b=i; } for(int i=0;i<n;i++) if(i!=b&&p[i].ko==p[b].ko&&p[i].hits==p[b].hits) d=1; *len=t; return d?-1:b; }
    for(int i=0;i<n;i++) for(int j=i+1;j<n;j++) if(t>vf[i][j]){ vis[i][j]=vis[j][i]=!vis[i][j]; vf[i][j]=t+X(r,vis[i][j]?SEE:UNSEEN*(n-1)); }
    // Nobody sees anybody: straight to the next moment that matters.
    { int any=0; double to=1e9; for(int i=0;i<n;i++){ if(p[i].dead>0&&p[i].dead<to) to=p[i].dead; for(int j=i+1;j<n;j++){ any|=vis[i][j]; if(vf[i][j]<to) to=vf[i][j]; } } if(!any){ if(calm++&&to>t+2*dt){ if(kos==0&&to>secs) to=secs; t=to-dt; continue; } } else calm=0; }
    int s0=U(r)*n;
    for(int q=0;q<n;q++){ int i=(q+s0)%n; P*a=&p[i]; K*kk=&k[a->c];
      if(a->dead>0){ if(t<a->dead) continue; a->dead=0; a->life=kk->life; a->ammo=kk->mag; a->prot=t+2; a->load=0; a->hurt=-99; a->hide=a->wardt=0; a->ward=0; a->dbl=0; if(a->abil<t+10) a->abil=t+10; fh[i]=-1; }
      if(!a->has&&ABIL&&t>a->abil) a->has=1;
      if(a->hide>0&&t>=a->hide){ a->hide=0; a->dbl=1; }
      if(t>=a->wardt) a->ward=0;
      // who is in view
      int g=-1; if(a->target>=0&&vis[i][a->target]&&p[a->target].dead==0&&p[a->target].hide==0) g=a->target; else for(int m=0;m<n;m++){ int j=(m+q)%n; if(j!=i&&vis[i][j]&&p[j].dead==0&&p[j].hide==0){ g=j; break; } } a->target=g;
      while(t>a->aimf){ a->on=!a->on; a->aimf+=X(r,a->on?ON*a->skill:OFF/a->skill); }
      if(kk->heal>0&&t>a->hurt+4&&a->life<kk->life){ a->life+=kk->heal*dt; if(a->life>kk->life) a->life=kk->life; }
      // reload: when empty, or half empty with nobody in view
      if(a->load>0){ if(t>=a->load){ a->load=0; a->ammo=kk->mag; } } else if(a->ammo<=0||(g<0&&a->ammo*2<=kk->mag)) a->load=t+B(r,LOAD0,LOAD1)+kk->load;
      // the ability
      if(a->has&&t>=a->blind&&a->hide==0){ int threat=0; for(int j=0;j<n;j++) if(j!=i&&vis[i][j]&&p[j].dead==0&&p[j].hide==0) threat=1;
        int use=a->c==0?threat&&a->ammo>1&&a->load==0:a->c==1?threat&&(a->life<kk->life):threat&&(a->load>0||a->life<=kk->life*.6||(HF>0&&HFA>0&&a->ammo>0));
        if(use){ a->has=0; a->abil=t+B(r,EV0,EV1)+X(r,2.5); if(a->c==0){ for(int j=0;j<n;j++) if(j!=i&&p[j].dead==0&&t>p[j].prot) p[j].blind=t+BLIND+.3; } else if(a->c==1){ a->ward=WARD; a->wardt=t+WARDT; } else a->hide=t+HIDE; } }
      if(g<0||a->load>0||a->ammo<=0||t<a->blind||t<a->next||(a->hide>0&&(HF==0||!a->on))) continue;
      if(!a->on&&U(r)>SPRAY){ a->next=t+1/a->tap; continue; }
      if(a->hide>0){ a->hide=0; a->dbl=HFD>1; }          // a shot out of the dark ends Hide
      P*b=&p[g]; double gap=1/a->tap; a->next=(a->next>t-dt?a->next:t)+gap*B(r,.7,1.3); a->ammo--; a->shots++; SH++; int two=a->dbl; a->dbl=0; double full=kk->charge>0?fmin(1,kk->least+(1-kk->least)*(t-a->last)/kk->charge):1; a->last=t;
      if(t<b->prot||U(r)>(a->on?PON:POFF)) continue;
      double d=kk->dmg*full*(two?DOUBLE:1)-k[b->c].armour; if(ROUND) d=floor(d+.5); d=fmax(1,d);  b->hurt=t; a->hits++; HT++; if(fh[g]<0) fh[g]=t;
      if(b->ward>0){ double w=b->ward<d?b->ward:d; b->ward-=w; d-=w; if(b->ward<=0) b->wardt=0; }
      b->life-=d; if(b->life<=0){ *ttk+=t-fh[g]; (*nt)++; b->dead=t+6; b->hide=0; a->ko++; if(kos&&a->ko>=kos){ *len=t; return i; } } } }
}
static double duel(int a,int b,double ta,double tb,double sa,double sb,int N,double*T,double*L){ double w=0,l=0,tk=0; int nt=0;
  for(int i=0;i<N;i++){ Rn r={0x9E3779B97F4A7C15ULL*(i+1+(uint64_t)SEED*1000003)^(a*7+b*31+1)}; for(int z=0;z<5;z++) U(&r); int c[2]={a,b}; double t[2]={ta,tb},s[2]={sa,sb},len; if(i&1){ c[0]=b;c[1]=a;t[0]=tb;t[1]=ta;s[0]=sb;s[1]=sa; } int v=match(&r,2,c,t,s,3,0,&len,&tk,&nt); if(v<0) w+=.5; else w+=(v^(i&1))==0; l+=len; }
  if(T)*T=tk/nt; if(L)*L=l/N; return 100*w/N; }

// Every number that is asked for is a job, and all jobs run side by side.
typedef struct { int a,b,part; double ta,tb,sa,sb,w,T,L; int m; double x[3]; long sh,ht; } J; static J q[64]; static int jobs, nextJob, N=4000, MORE=1, THREADS=10; static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
static void group(J*j){ int w[3]={0},cn[3]={0},nt=0,M=N/2; double len,tk=0; for(int i=0;i<M;i++){ Rn r={0xD1B54A32D192ED03ULL*(i+1+(uint64_t)SEED*1000003)}; for(int z=0;z<5;z++) U(&r); int m=j->m,c[4]={0,1,2,i/6%3}; for(int z=m-1;z>0;z--){ int y=U(&r)*(z+1),h=c[z]; c[z]=c[y]; c[y]=h; } double t[4]={j->ta,j->ta,j->ta,j->ta},s[4]={1,1,1,1}; for(int z=0;z<m;z++) cn[c[z]]++; int v=match(&r,m,c,t,s,0,120,&len,&tk,&nt); if(v>=0) w[c[v]]++; } for(int i=0;i<3;i++) j->x[i]=100.*w[i]/cn[i]; }
static void*work(void*u){ (void)u; for(;;){ pthread_mutex_lock(&lock); int i=nextJob<jobs?nextJob++:-1; pthread_mutex_unlock(&lock); if(i<0) return 0; J*j=&q[i]; SH=HT=0; if(j->m) group(j); else j->w=duel(j->a,j->b,j->ta,j->tb,j->sa,j->sb,N,&j->T,&j->L); j->sh=SH; j->ht=HT; } }
static J*ask(int a,int b,double ta,double tb,double sa,double sb){ J*j=&q[jobs++]; *j=(J){.a=a,.b=b,.ta=ta,.tb=tb,.sa=sa,.sb=sb}; return j; }
static void run(void){ pthread_t t[64]; int n=THREADS<64?THREADS:64; nextJob=0; for(int i=0;i<n;i++) pthread_create(&t[i],0,work,0); for(int i=0;i<n;i++) pthread_join(t[i],0); }
static int take(const char*v){ static const struct{ const char*n; double*d; } to[]={{"WARD",&WARD},{"WARDT",&WARDT},{"BLIND",&BLIND},{"HIDE",&HIDE},{"DOUBLE",&DOUBLE},{"FIRST0",&FIRST0},{"FIRST1",&FIRST1},{"EV0",&EV0},{"EV1",&EV1},{"SEE",&SEE},{"UNSEEN",&UNSEEN},{"ON",&ON},{"OFF",&OFF},{"PON",&PON},{"POFF",&POFF},{"SPRAY",&SPRAY},{"LOAD0",&LOAD0},{"LOAD1",&LOAD1},{"ROUND",&ROUND},{"SEED",&SEED},{"HF",&HF},{"HFA",&HFA},{"HFD",&HFD}};
  const char*e=strchr(v,'='); if(!e) return 0; int n=e-v; double x=atof(e+1); const char*c=n==1?strchr("STA",v[0]):0;
  if(c){ K*z=&k[c-"STA"]; double y[8]={0}; const char*h=e+1; int i=0; c=0; for(;i<8;i++){ char*o; y[i]=strtod(h,&o); if(o==h) break; h=*o==','?o+1:o; } if(i<4) return 0; z=&k[v[0]=='S'?0:v[0]=='T'?1:2]; *z=(K){y[0],y[1],y[2],y[3],y[4],y[5],y[6],y[7]}; return 1; }
  if(n==1&&v[0]=='N'){ N=x; return 1; } if(!strncmp(v,"ABIL=",5)){ ABIL=x; return 1; } if(!strncmp(v,"MORE=",5)){ MORE=x; return 1; } if(!strncmp(v,"THREADS=",8)){ THREADS=x; return 1; }
  for(unsigned i=0;i<sizeof to/sizeof*to;i++) if((int)strlen(to[i].n)==n&&!strncmp(to[i].n,v,n)){ *to[i].d=x; return 1; } return 0; }
// Damage a second if every shot hits, reloads included. A charged gun is fired at the given speed, not at its best one.
static double each(int c,double tap){ K*z=&k[c]; double f=z->charge>0?fmin(1,z->least+(1-z->least)/tap/z->charge):1; return z->dmg*f*z->mag/(z->mag/tap+(LOAD0+LOAD1)/2+z->load); }
static const char nm[]="STA"; static const int pr[3][2]={{0,1},{0,2},{1,2}}; static const double taps[4]={3,6,9,10}, sk[3]={.6,1,1.6};
static void report(int sh){
  jobs=0; J*cell[3][3][3],*cross[3][3][3],*same[3][3],*pace[3],*grp[2][3];
  for(int s=0;s<3;s++) for(int x=0;x<3;x++) for(int p=0;p<3;p++) cell[s][x][p]=ask(pr[p][0],pr[p][1],taps[x],taps[x],sk[s],sk[s]);
  J*ta=ask(1,2,9,3,1,1),*at=ask(1,2,3,9,1,1);
  if(!sh||MORE) for(int g=0;g<2;g++) for(int x=0;x<(sh?1:3);x++){ J*j=grp[g][x]=ask(0,0,taps[sh?1:x],0,0,0); j->m=3+g; }
  if(!sh){ for(int c=0;c<3;c++){ same[c][0]=ask(c,c,9,3,1,1); same[c][1]=ask(c,c,6,6,1.6,1); same[c][2]=ask(c,c,6,6,1,1); pace[c]=ask(pr[c][0],pr[c][1],9,3,1,1); cross[c][0][0]=ask(pr[c][0],pr[c][1],3,9,1,1); } }
  run();
  double worst=0,sum=0; for(int s=0;s<3;s++) for(int x=0;x<3;x++) for(int p=0;p<3;p++){ double e=fabs(cell[s][x][p]->w-50); if(e>worst) worst=e; sum+=e*e; }
  double tk[3],le[3]; for(int p=0;p<3;p++){ tk[p]=cell[1][1][p]->T; le[p]=cell[1][1][p]->L; }
  if(sh){ printf("worst %.1f typ %.1f | ST",worst,sqrt(sum/27)); for(int p=0;p<3;p++){ if(p) printf(" %c%c",nm[pr[p][0]],nm[pr[p][1]]); for(int x=0;x<3;x++) printf(" %.0f",cell[1][x][p]->w); } printf(" | T9>A3 %.1f T3>A9 %.1f | dps T10 %.1f A3 %.1f | first hit to down %.0f %.0f %.0f match %.0f %.0f %.0f",ta->w,at->w,each(1,10),each(2,3),tk[0],tk[1],tk[2],le[0],le[1],le[2]); if(MORE) printf(" | 3p %.0f %.0f %.0f 4p %.0f %.0f %.0f",grp[0][0]->x[0],grp[0][0]->x[1],grp[0][0]->x[2],grp[1][0]->x[0],grp[1][0]->x[1],grp[1][0]->x[2]); puts(""); fflush(stdout); return; }
  printf("hits to knock out (row shoots column)   S   T   A   | most damage in one magazine, damage a second at 3 / 10 taps if every shot hits\n"); for(int i=0;i<3;i++){ printf("%26c            ",nm[i]); for(int j=0;j<3;j++) printf("%4.0f",ceil(k[j].life/fmax(1,k[i].dmg-k[j].armour))); printf("   | %.0f, %.1f / %.1f\n",k[i].dmg*k[i].mag,each(i,3),each(i,10)); }
  const char*skn[3]={"poor aim","usual aim","good aim"}; printf("\nwins of the first class, both tap equally fast   S>T   S>A   T>A\n"); for(int s=0;s<3;s++) for(int x=0;x<3;x++){ printf("%-10s %.0f taps a second                      ",skn[s],taps[x]); for(int p=0;p<3;p++) printf("%6.1f",cell[s][x][p]->w); puts(""); }
  printf("furthest from 50: %.1f, typical: %.1f\n\nTank with 9 taps against Assassin with 3: Tank wins %.1f. Tank with 3 against Assassin with 9: %.1f\n",worst,sqrt(sum/27),ta->w,at->w);
  printf("first class with 9 taps against 3, and with 3 against 9:"); for(int p=0;p<3;p++) printf("  %c%c %.0f / %.0f",nm[pr[p][0]],nm[pr[p][1]],pace[p]->w,cross[p][0][0]->w);
  printf("\nsame class, 9 taps against 3 / good aim against usual / seconds from first hit to down / length of a match\n"); for(int c=0;c<3;c++) printf("  %c  %3.0f%% / %3.0f%% / %.1f s / %.0f s\n",nm[c],same[c][0]->w,same[c][1]->w,same[c][2]->T,same[c][2]->L);
  printf("seconds from first hit to down, 6 taps:"); for(int p=0;p<3;p++) printf("  %c-%c %.1f s (match %.0f s)",nm[pr[p][0]],nm[pr[p][1]],tk[p],le[p]);
  printf("\neveryone against everyone, 2 minutes, wins (even: 33 and 25):"); for(int g=0;g<2;g++) for(int x=0;x<3;x++) printf("%s%d players %.0f taps  S %.0f  T %.0f  A %.0f",x?" | ":"\n  ",3+g,taps[x],grp[g][x]->x[0],grp[g][x]->x[1],grp[g][x]->x[2]);
  long a=0,b=0; for(int i=0;i<jobs;i++){ a+=q[i].sh; b+=q[i].ht; } printf("\nshots that hit: %.0f%%\n",100.*b/a); }
int main(int n,char**v){ int sh=0,sets=0; for(int i=1;i<n;i++){ if(!strcmp(v[i],"-s")){ sh=1; continue; } if(!take(v[i])){ fprintf(stderr,"what is %s?\n",v[i]); return 1; } sets+=v[i][1]=='='&&strchr("STA",v[i][0]); }
  if(sets||!sh){ if(!sets){ puts("usage: see the top of duel.c"); return 1; } report(sh); return 0; }
  char l[600]; while(fgets(l,sizeof l,stdin)){ char was[600]; strcpy(was,l); was[strcspn(was,"\r\n")]=0; for(char*w=strtok(l," \t\r\n");w;w=strtok(0," \t\r\n")) if(!take(w)) fprintf(stderr,"what is %s?\n",w); printf("%s | ",was); report(1); } return 0; }
