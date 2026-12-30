// the real functions out of main.js with stand-ins
const fs=require("fs"),path=require("path");const src=fs.readFileSync(path.join(__dirname, "..", "main.js"),"utf8");
const a=src.indexOf("let bRun = null"),z=src.indexOf("// ------------------------------------------------------------------ Testing (CC Tester addon");
let settings={wowPath:"w"},posts=[],handlers={},d={finds:{},login:"yes",loginAt:100},wrote=null,hold=null,reply=(f)=>({ok:true,got:f.map(x=>x.k),points:7,nick:"Ann"});
for(let i=1;i<=1500;i++)d.finds["v:"+i]=5;
const env={col:{isWowPath:()=>true},builder:{installed:()=>true,read:()=>d,KEY:/./,write:(w,me,no)=>{wrote=me?{on:true,nick:me.nick,points:me.points}:{on:false,no}}},Notification:{isSupported:()=>false},writeJson(){},push(){},publicState:()=>({}),ipcMain:{handle:(n,f)=>handlers[n]=f},path,win:{},__dirname:".",
api:async(p,o)=>{const f=JSON.parse(o.body).finds;posts.push(f.length);if(hold)await hold;return reply(f)}};
const run=new Function("settings",...Object.keys(env),src.slice(a,z)+";return {tick:builderTick,pub:builderPublic}")(settings,...Object.values(env));
const ok=(n,v)=>{console.log((v?"ok ":"FAIL ")+n);if(!v)process.exitCode=1};const idle=async()=>{for(let i=0;i<50;i++)await new Promise(r=>setImmediate(r))};
(async()=>{
 await run.tick();ok("asks, sends nothing",run.pub().ask&&!posts.length&&!wrote.on);
 let go;hold=new Promise(r=>go=r);handlers["builder-answer"](0,true);await idle();ok("first piece",posts.join()=="500");
 handlers["builder-answer"](0,false);go();hold=null;await idle();ok("no while sending: nothing more goes, the game hears no",posts.join()=="500"&&!wrote.on&&!run.pub().on);
 await run.tick();ok("not asked again",!run.pub().ask&&posts.length==1);
 d.loginAt=200;await run.tick();ok("asked again in game",run.pub().ask);
 d.login="no";d.loginAt=300;handlers["builder-answer"](0,true);await idle();ok("a newer no in game wins over an old bar",!run.pub().on&&posts.length==1);
 d.login="yes";d.loginAt=400;await run.tick();const D=d;d={finds:{},login:"",loginAt:0};handlers["builder-answer"](0,false);d=D;await idle();await run.tick();ok("no while the file is being written holds",!run.pub().ask&&!run.pub().on);
 handlers["builder-answer"](0,true);await idle();ok("log in from the settings: the rest goes",posts.slice(1).join()=="500,500"&&wrote.on&&run.pub().finds==1500&&run.pub().points==7);
 const n=posts.length;await run.tick();await run.tick();ok("nothing new: the server is left alone",posts.length==n);
 d.finds["e:5"]=9;reply=()=>({ok:true,got:[],points:7,nick:"Ann",enough:true});await run.tick();await run.tick();ok("enough for today: waits",posts.length==n+1&&run.pub().finds==1500);
})();
