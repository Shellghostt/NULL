import assert from 'node:assert/strict';
import {test,before,after} from 'node:test';
import {randomBytes} from 'node:crypto';
import {localServer,remoteServer,opaque,credential,basic,hash,header,record} from './harness.mjs';
let server;
before(async()=>{server=await (process.env.NULL_TEST_REMOTE_CONFIG?remoteServer():localServer())},{timeout:120000});
after(async()=>{await server?.close()});
test('free-only bounded chunk transport preserves complete large records', {timeout:900000},async t=>{
 const vault=opaque(),setup=randomBytes(32).toString('base64url'),key=credential(55);
 await server.sql(`UPDATE sync_state SET setup_hash='${hash(Buffer.from(setup,'base64url'))}',setup_expires=${Math.floor(Date.now()/1000)+600}`);
 async function request(route,{method='GET',body,auth}={}){
  const r=await fetch(server.base+route,{method,headers:{...(auth?{authorization:auth}:{}),...(body?{'content-type':'application/json'}:{})},body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(30000)});
  const text=await r.text();assert.ok(Buffer.byteLength(text)<=32768,'bounded response');
  assert.equal(r.headers.get('cache-control'),'no-store');return {status:r.status,data:JSON.parse(text)};
 }
 assert.equal((await request('/v1/register',{method:'POST',auth:`Bearer ${setup}`,body:{version:1,vault_id:vault,header:header(vault),password_credential:key,recovery_credential:credential(66)}})).status,201);
 const login=await request('/v1/sessions',{method:'POST',auth:basic(vault,key),body:{version:1,device_id:opaque(),device_name:'Synthetic chunk test'}});
 assert.equal(login.status,201);let session=login.data;
 const auth=()=>`Bearer ${session.token}`,generation=()=>session.generation;
 const reset=()=>server.sql('DELETE FROM sync_limits');
 const large=record(vault,opaque(),3,1048592),chunks=large.ciphertext.match(/.{1,16384}/g),operation=opaque();
 const {ciphertext,...metadata}=large;
 const commit={version:1,generation:generation(),operation_id:operation,base_revision:0,deleted:false,record:metadata,chunks:chunks.map(hash)};
 const put=(op,index,chunk,parts=chunks.length)=>request(`/v1/uploads/${op}/${index}`,{method:'PUT',auth:auth(),body:{version:1,generation:generation(),parts,chunk}});
 let accepted,conflict;
 await t.test('large direct bodies are rejected before full parsing',async()=>{
  const result=await request('/v1/mutations',{method:'POST',auth:auth(),body:{version:1,generation:generation(),operation_id:opaque(),base_revision:0,deleted:false,record:large}});
  assert.equal(result.status,413);
 });
 await t.test('staging is bounded, immutable and incomplete commits do not publish',async()=>{
  await reset();assert.equal((await put(operation,0,chunks[0])).status,200);
  assert.equal((await put(operation,0,chunks[0])).status,200);
  assert.equal((await put(operation,0,Buffer.alloc(12288,9).toString('base64'))).status,409);
  assert.equal((await put(operation,chunks.length,chunks[0])).status,400);
  assert.equal((await request('/v1/mutations/commit',{method:'POST',auth:auth(),body:commit})).status,409);
  assert.equal((await request(`/v1/changes?generation=${generation()}&after=0`,{auth:auth()})).data.changes.length,0);
 });
 await t.test('a full-size encrypted record commits atomically and retries after staging cleanup',async()=>{
  for(let start=1;start<chunks.length;start+=4){
   if((start-1)%20===0)await reset();
   const results=await Promise.all(chunks.slice(start,start+4).map((chunk,i)=>put(operation,start+i,chunk)));
   for(const result of results)assert.equal(result.status,200);
  }
  await reset();const result=await request('/v1/mutations/commit',{method:'POST',auth:auth(),body:commit});assert.equal(result.status,200);accepted=result.data;
  assert.deepEqual((await request('/v1/mutations/commit',{method:'POST',auth:auth(),body:commit})).data,accepted);
  const changed={...commit,chunks:['a'.repeat(64),...commit.chunks.slice(1)]};
  assert.equal((await request('/v1/mutations/commit',{method:'POST',auth:auth(),body:changed})).status,409);
 });
 await t.test('conflict receipts keep bounded immutable references after a later edit',async()=>{
  await reset();const stale={version:1,generation:generation(),operation_id:opaque(),base_revision:0,deleted:false,record:record(vault,large.recordId,7)};
  const result=await request('/v1/mutations',{method:'POST',auth:auth(),body:stale});assert.equal(result.status,409);conflict=result.data;
  assert.equal(conflict.current.sequence,accepted.sequence);assert.equal(conflict.current.ciphertext_parts,chunks.length);
  assert.equal('ciphertext' in conflict.current.record,false);
  const edit={...stale,operation_id:opaque(),base_revision:1};assert.equal((await request('/v1/mutations',{method:'POST',auth:auth(),body:edit})).status,200);
  assert.deepEqual((await request('/v1/mutations',{method:'POST',auth:auth(),body:stale})).data,conflict);
 });
 await t.test('bounded manifest pages and chunks reconstruct the exact original envelope',async()=>{
  await reset();const page=await request(`/v1/changes?generation=${generation()}&after=0`,{auth:auth()});assert.equal(page.status,200);
  const first=page.data.changes[0];assert.equal(first.ciphertext_parts,chunks.length);assert.equal('ciphertext' in first.record,false);
  const received=[];
  for(let start=0;start<chunks.length;start+=4){
   if(start%20===0)await reset();
   const results=await Promise.all(chunks.slice(start,start+4).map((_,i)=>request(`/v1/changes/${accepted.sequence}/chunks/${start+i}?generation=${generation()}`,{auth:auth()})));
   results.forEach((result,i)=>{assert.equal(result.status,200);assert.equal(hash(result.data.chunk),commit.chunks[start+i]);received.push(result.data.chunk)});
  }
  assert.equal(received.join('')===ciphertext,true,'exact ciphertext round trip');
  assert.deepEqual(first.record,metadata);
  assert.equal((await request(`/v1/changes/${accepted.sequence}/chunks/999?generation=${generation()}`,{auth:auth()})).status,400);
 });
 await t.test('expired uploads can restart; active staging and generation are bounded',async()=>{
  await reset();const op=opaque(),tiny=record(vault,opaque(),4),{ciphertext:part,...meta}=tiny;
  assert.equal((await put(op,0,part,1)).status,200);
  await server.sql(`UPDATE sync_uploads SET expires_at=0 WHERE id='${op}'`);
  const body={version:1,generation:generation(),operation_id:op,base_revision:0,deleted:false,record:meta,chunks:[hash(part)]};
  assert.equal((await request('/v1/mutations/commit',{method:'POST',auth:auth(),body})).status,409);
  assert.equal((await put(op,0,part,1)).status,200);
  assert.equal((await request('/v1/mutations/commit',{method:'POST',auth:auth(),body})).status,200);
  const pending=[];
  for(let i=0;i<4;i++){const id=opaque();pending.push(id);assert.equal((await put(id,0,chunks[0],2)).status,200)}
  assert.equal((await put(opaque(),0,chunks[0],2)).status,409);
  assert.equal((await request(`/v1/uploads/${pending[0]}`,{method:'DELETE',auth:auth()})).status,200);
  assert.equal((await put(opaque(),0,chunks[0],2)).status,200);
  await server.sql(`UPDATE sync_state SET generation='${opaque()}'`);
  assert.equal((await put(opaque(),0,chunks[0],2)).status,401);
  const result=await server.sql('SELECT count(*) AS n FROM sync_uploads');assert.equal(result[0].results[0].n,0);
 });
});
