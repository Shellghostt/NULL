import assert from 'node:assert/strict';
import { before, after, test } from 'node:test';
import { localServer } from './harness.mjs';
let server;
before(async()=>{server=await localServer()}, {timeout:120000});
after(async()=>{await server?.close()});
test('health confirms migrated D1 and disables caching',async()=>{
 const r=await fetch(`${server.base}/health`);
 assert.equal(r.status,200);assert.equal(r.headers.get('cache-control'),'no-store');
 assert.deepEqual(await r.json(),{status:'ok',database:'ready'});
});
test('unknown routes fail closed',async()=>{
 const r=await fetch(`${server.base}/v1/unknown`);assert.equal(r.status,404);
 assert.deepEqual(await r.json(),{error:'not_found'});
 for(const route of ['/v1/accounts/config','/v1/accounts//config','/v1/devices/']){
   const malformed=await fetch(server.base+route);assert.ok([400,401,404,405].includes(malformed.status));
   assert.equal(malformed.headers.get('cache-control'),'no-store');
 }
});
test('health rejects mutations',async()=>{
 const r=await fetch(`${server.base}/health`,{method:'POST'});
 assert.equal(r.status,405);assert.equal(r.headers.get('allow'),'GET');
});
test('unmigrated storage returns a generic failure', {timeout:120000},async()=>{
 const empty=await localServer({migrate:false});
 try{const r=await fetch(`${empty.base}/health`);assert.equal(r.status,503);assert.deepEqual(await r.json(),{status:'unavailable'});}
 finally{await empty.close()}
});
test('public health cannot bypass the daily D1 admission budget',async()=>{
 await server.sql(`INSERT INTO sync_limits(scope,bucket,used) VALUES('global-day',${Math.floor(Date.now()/86400000)},2000) ON CONFLICT(scope,bucket) DO UPDATE SET used=2000`);
 const before=await server.sql("SELECT coalesce(sum(used),0) AS n FROM sync_limits WHERE scope='global-minute'");
 const r=await fetch(server.base+'/health');assert.equal(r.status,429);
 assert.deepEqual(await r.json(),{error:'rate_limited'});
 const after=await server.sql("SELECT coalesce(sum(used),0) AS n FROM sync_limits WHERE scope='global-minute'");
 assert.equal(after[0].results[0].n,before[0].results[0].n,'exhausted daily budget must not write minute counters');
});
