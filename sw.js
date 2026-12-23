/* 인터넷이 있으면 새 화면을, 없으면 저장해 둔 화면을 보여준다 */
const C='new-calendar-1',F=['./','manifest.webmanifest','icon-192.png','icon-512.png','icon-180.png'];
self.addEventListener('install',e=>e.waitUntil(caches.open(C).then(c=>c.addAll(F)).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x.startsWith('new-calendar-')&&x!==C).map(x=>caches.delete(x)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{const r=e.request,u=new URL(r.url);if(r.method!=='GET')return;
 if(u.origin===location.origin){const k=r.mode==='navigate'?'./':r;e.respondWith(fetch(r.mode==='navigate'?r.url:r,{cache:'no-cache'}).then(a=>{if(a.ok&&!a.redirected){const b=a.clone();e.waitUntil(caches.open(C).then(c=>c.put(k,b)))}return a}).catch(()=>caches.open(C).then(c=>c.match(k)).then(a=>a||Response.error())))}
 else if(/^fonts\.(googleapis|gstatic)\.com$/.test(u.hostname))e.respondWith(caches.open(C).then(async c=>await c.match(r)||fetch(r).then(a=>{e.waitUntil(c.put(r,a.clone()));return a})))});
