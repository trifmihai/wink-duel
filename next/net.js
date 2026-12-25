// Connects 2 to 4 phones. The host's phone is the hub: each phone sends it only its own state, and the host sends everyone the whole picture.
// Everything sent is a running total or a current value, so a lost message is repaired by the next one.
const LETTERS='ABCDEFGHJKMNPQRSTUVWXYZ', PRE='wink-duel-v5-', MAX=4;
class Net{
  constructor(){this.off=0;this.pings=[];this.members={};this.heard=performance.now();this.id=Math.random().toString(36).slice(2,10)}
  time(){return performance.now()+this.off}                       // the host's clock, on every phone
  // onState(id,state,slot): host only. onWorld(world): clients only. onEnd(reason)
  open(host,code,on){
    this.host=host;this.on=on;this.code=code;
    return new Promise((ok,no)=>{
      let done=false;const finish=(f,v)=>{if(!done){done=true;clearTimeout(timer);f(v)}};
      const timer=setTimeout(()=>{finish(no,new Error('network'));this.close()},12000);
      const begin=()=>{
        if(host)this.code=[...crypto.getRandomValues(new Uint32Array(4))].map(n=>LETTERS[n%LETTERS.length]).join('');
        const peer=this.peer=host?new Peer(PRE+this.code):new Peer();
        peer.on('open',()=>{if(host){this.members[this.id]={slot:0};finish(ok)}else this.dial()});
        peer.on('connection',c=>this.serve(c));
        peer.on('error',e=>{
          if(host&&e.type==='unavailable-id'){peer.destroy();begin()}
          else if(!host&&e.type==='peer-unavailable'&&!done){finish(no,new Error('nocode'));this.close()}
        });
      };
      this.joined=()=>finish(ok);this.refused=()=>{finish(no,new Error('full'));this.close()};
      begin();
      this.timers=[setInterval(()=>this.tick(),400),setInterval(()=>this.repair(),3000)];
    });
  }
  // ---- host side
  serve(c){
    let id;
    c.on('data',raw=>{
      let m;try{m=JSON.parse(raw)}catch{return}
      if(m?.k==='p')return c.send(JSON.stringify({k:'q',t:+m.t||0,h:performance.now()}));
      if(m?.k!=='s'||typeof m.id!=='string'||!m.st||typeof m.st!=='object')return;
      id=m.id.slice(0,12);
      let p=this.members[id];
      if(!p){
        const slot=[0,1,2,3].find(s=>!Object.values(this.members).some(q=>q.slot===s));
        if(slot===undefined){c.send('{"k":"full"}');return setTimeout(()=>c.close(),500)}
        p=this.members[id]={slot};
      }
      p.conn=c;p.heard=performance.now();this.on.state(id,m.st,p.slot);
    });
    c.on('close',()=>{const p=this.members[id];if(p&&p.conn===c)p.heard=Math.min(p.heard,performance.now()-2500)});
  }
  share(world){const s=JSON.stringify(world);for(const id in this.members){const c=this.members[id].conn;if(c?.open)try{c.send(s)}catch{}}}
  // ---- joining side
  dial(){
    if(this.closed||!this.peer.open)return;
    const c=this.conn=this.peer.connect(PRE+this.code,{reliable:true});let n=0;
    const ping=()=>{if(c.open)c.send(JSON.stringify({k:'p',t:performance.now()}));if(++n<10&&!this.closed)setTimeout(ping,90)};
    c.on('open',()=>{ping();this.tell()});
    c.on('data',raw=>{
      if(c!==this.conn)return;let m;try{m=JSON.parse(raw)}catch{return}
      this.heard=performance.now();
      if(m?.k==='q'){const now=performance.now(),rtt=now-m.t;const p={rtt,off:m.h+rtt/2-now};
        // A phone's clock stops while it sleeps. If this answer can't be true with the old clock, start measuring again.
        if(this.pings.some(q=>Math.abs(q.off-p.off)>(q.rtt+rtt)/2+60))this.pings=[];
        this.pings=[...this.pings.slice(-11),p];this.off=this.pings.reduce((a,b)=>b.rtt<a.rtt?b:a).off}
      else if(m?.k==='full')this.refused();
      else if(m?.k==='w'&&m.ps&&typeof m.ps==='object'){if(m.ps[this.id])this.joined();this.on.world(m)}
    });
  }
  tell(st=this.mine){this.mine=st;if(!this.host&&st&&this.conn?.open)try{this.conn.send(JSON.stringify({k:'s',id:this.id,st}))}catch{}}
  resync(){this.asked=0}
  // ---- upkeep
  tick(){
    const t=performance.now();
    if(this.host){for(const id in this.members)if(id!==this.id&&t-this.members[id].heard>4500){delete this.members[id];this.on.gone(id)}this.on.tick();return}
    this.tell();if(this.conn?.open&&t-(this.asked||0)>5000){this.asked=t;this.conn.send(JSON.stringify({k:'p',t}))}
    if(t-this.heard>9000&&!this.closed)this.on.end('Lost the connection to the host.');
  }
  repair(){
    if(this.closed||!this.peer)return;
    if(this.peer.disconnected&&!this.peer.destroyed)try{this.peer.reconnect()}catch{}
    if(!this.host&&performance.now()-this.heard>2800){this.conn?.close();this.dial()}
  }
  close(){this.closed=true;this.timers?.forEach(clearInterval);const p=this.peer;setTimeout(()=>p?.destroy(),200)}
}
