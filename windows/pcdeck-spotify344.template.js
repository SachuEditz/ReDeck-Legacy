// PC Deck Spotify bridge. This template is installed by pc_deck344.py --prepare.
// No files, credentials, shell commands or external network destinations.
(() => {
  "use strict";
  const token = "__PCDECK_LOCAL_TOKEN__";
  if (!/^[0-9a-f]{64}$/.test(token)) return;
  const root = "http://127.0.0.1:18781/exchange";
  const api = () => globalThis.Spicetify;
  const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
  const key = t => JSON.stringify([t.uri, t.uid]);
  const order = rows => JSON.stringify(rows.map(key));
  const validUri = uri => /^spotify:track:[A-Za-z0-9]{22}$/.test(uri);
  const text = (v, max=250) => typeof v === "string" ? v.slice(0,max) : "";
  const identity = v => typeof v === "string" && v.length <= 200 ? v : "";
  const session = Array.from(crypto.getRandomValues(new Uint8Array(16)), b=>b.toString(16).padStart(2,"0")).join("");
  let serial = 0, lastSignature = "", stamp = "", result = null, lastCommand = "";
  const owned = new Map();  // Only copies this bridge has actually verified adding.
  const fail = message => { throw new Error(message); };
  function capture() {
    const s = api(), q = s?.Queue;
    if (!Array.isArray(q?.nextTracks) || !s?.Player) return {available:false, session};
    const all = q.nextTracks.map(row => {
      const t = row?.contextTrack ?? row, m = t?.metadata ?? {};
      return {
        uri:identity(t?.uri),uid:identity(t?.uid),title:text(m.title) || text(t?.uri),
        artist:text(m.artist_name),album:text(m.album_title),duration:text(m.duration,30),
        provider:text(row?.provider || m.provider,40),
        queued:m.is_queued === "true" || m.is_queued === true
      };
    });
    // Refuse to edit a truncated input from our own code.
    if (all.length > 120) return {available:false,session,error:"Queue exceeds bridge limit"};
    const item=q.track?.contextTrack ?? q.track ?? s.Player.data?.item;
    const now={uri:identity(item?.uri),uid:identity(item?.uid)};
    const rev=text(q.queueRevision,200);
    const signature=JSON.stringify([rev,now,all.map(t=>[t.uri,t.uid,t.provider,t.queued])]);
    if (signature!==lastSignature) {
      lastSignature=signature; stamp=session+"-"+(++serial);
    }
    const counts=new Map();
    for (const t of all) counts.set(t.uid,(counts.get(t.uid)||0)+1);
    for (const [uid, uri] of owned) {
      if (!all.some(t=>t.uid===uid && t.uri===uri)) owned.delete(uid);
    }
    for (const t of all) {
      t.manual=t.provider==="queue" || t.queued || owned.get(t.uid)===t.uri;
      t.editable=Boolean(t.manual && validUri(t.uri) && t.uid &&
                   counts.get(t.uid)===1 && t.uid!==now.uid);
    }
    return {available:Boolean(now.uri),session,stamp,revision:rev,now,rows:all,
            supports:{add:typeof s.addToQueue==="function",remove:typeof s.removeFromQueue==="function"}};
  }
  function sameTrack(a,b) { return key(a.now)===key(b.now); }
  function newCopy(before,after,uri) {
    const ids=new Set(before.rows.map(t=>t.uid));
    if(before.now.uid) ids.add(before.now.uid);
    const fresh=after.rows.filter(t=>!ids.has(t.uid));
    if(fresh.length!==1 || fresh[0].uri!==uri || !fresh[0].uid || fresh[0].uid===after.now.uid) return null;
    const rest=after.rows.filter(t=>t!==fresh[0]);
    if(order(rest)===order(before.rows)) return fresh[0];
    if(before.rows.length===80 && after.rows.length===80 && order(rest)===order(before.rows.slice(0,-1))) return fresh[0];
    return null;
  }
  function removed(before,after,target) {
    if(after.rows.some(t=>t.uid===target.uid)) return false;
    const expected=before.rows.filter(t=>t.uid!==target.uid);
    if(order(after.rows)===order(expected)) return true;
    // The Spotify preview can refill one previously hidden tail item.
    return before.rows.length===80 && after.rows.length===80 &&
           order(after.rows.slice(0,-1))===order(expected);
  }
  async function verify(before, predicate) {
    for(let i=0;i<20;i++) {
      await wait(200);
      const a=capture();
      if(!a.available || !sameTrack(before,a)) break;
      if(!predicate(a)) continue;
      await wait(300);
      const b=capture();
      if(b.available && sameTrack(before,b) && a.stamp===b.stamp && predicate(b)) return b;
    }
    fail("Outcome unverified. Refresh Spotify before trying another edit.");
  }
  async function bounded(call) {
    let timer;
    try {
      await Promise.race([call(),new Promise((_,reject)=>{
        timer=setTimeout(()=>reject(new Error("Spotify command timed out. Outcome unknown.")),5000);
      })]);
    } finally { clearTimeout(timer); }
  }
  async function execute(command) {
    const s=api(), before=capture();
    let target, entered=false;
    try {
      if(!before.available || command.stamp!==before.stamp) fail("Queue changed. Refresh before editing.");
      if(Date.now()>command.expires) fail("Command expired. No edit made.");
      if(command.action==="add") {
        if(!before.supports.add || !validUri(command.uri)) fail("Add is unavailable or song URI invalid.");
        if(!before.rows.every(t=>t.uri && t.uid)) fail("Queue has missing IDs; cannot verify an add.");
        entered=true;
        await bounded(()=>s.addToQueue([{uri:command.uri}]));
        const after=await verify(before,q=>newCopy(before,q,command.uri));
        target=newCopy(before,after,command.uri);
        owned.set(target.uid,target.uri);
        return {id:command.id,ok:true,verified:true,action:"add",uri:target.uri,uid:target.uid};
      }
      if(command.action==="remove") {
        target=before.rows.find(t=>t.uri===command.uri && t.uid===command.uid);
        if(!before.supports.remove || !target?.editable) fail("Only uniquely identified manual queue songs can be removed.");
        entered=true;
        await bounded(()=>s.removeFromQueue([{uri:target.uri,uid:target.uid}]));
        await verify(before,q=>removed(before,q,target));
        owned.delete(target.uid);
        return {id:command.id,ok:true,verified:true,action:"remove",uri:target.uri,uid:target.uid};
      }
      fail("Unsupported command.");
    } catch(e) {
      return {id:command.id,ok:false,error:String(e?.message || e).slice(0,250),outcome_unknown:entered};
    }
  }
  async function exchange(payload) {
    const controller = new AbortController(), timer=setTimeout(()=>controller.abort(),5000);
    try {
      const response = await fetch(root,{method:"POST",mode:"cors",credentials:"omit",cache:"no-store",
        headers:{"Content-Type":"application/json","X-PCDeck-Bridge":token},
        body:JSON.stringify(payload),signal:controller.signal});
      if(!response.ok) fail("HTTP "+response.status);
      return await response.json();
    } finally { clearTimeout(timer); }
  }
  async function main() {
    let interval=1500, reported=false;
    for(;;) {
      try {
        if(!api()?.Queue || !api()?.Player) {
          await wait(1500); continue;
        }
        const reply=await exchange({snapshot:capture(),result});
        result=null;
        interval=1500;
        if(!reported) {console.info("[PC Deck] Spotify bridge connected.");reported=true;}
        const c=reply.command;
        if(c && c.id!==lastCommand) {
          lastCommand=c.id;
          result=await execute(c);
          // Submit the result promptly; never run an operation twice.
          continue;
        }
      } catch(e) {
        if(reported) console.info("[PC Deck] Bridge unavailable; reconnecting.");
        reported=false;
        interval=Math.min(15000,Math.max(2500,interval*2));
      }
      await wait(interval);
    }
  }
  // PCDECK_TEST_INSERTION_POINT
  if(globalThis.__pcdeckSpotify344Loaded) return;
  globalThis.__pcdeckSpotify344Loaded=true;
  main();
})()
