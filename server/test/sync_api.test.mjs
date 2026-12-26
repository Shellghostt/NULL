import assert from 'node:assert/strict';
import { before, after, test } from 'node:test';
import { randomBytes } from 'node:crypto';
import { localServer, remoteServer, opaque, credential, basic, hash, header, record } from './harness.mjs';

let server;
before(async()=>{server=await (process.env.NULL_TEST_REMOTE_CONFIG?remoteServer():localServer())}, {timeout:120000});
after(async()=>{await server?.close()});

test('versioned sync/auth contracts, atomicity and lifecycle', {timeout:480000}, async t=>{
  // Real admission limits stay enabled. Reset their fixtures between independent
  // scenarios so this concentrated test run does not exhaust a minute's budget.
  t.beforeEach(async()=>{await server.sql('DELETE FROM sync_limits')});
  const id=opaque(), setup=randomBytes(32).toString('base64url');
  const password=credential(11), recovery=credential(22), firstHeader=header(id);
  let session, second, generation;
  async function request(route,{method='GET',auth,body,headers={}}={}){
    const response=await fetch(server.base+route,{method,headers:{...(auth?{authorization:auth}:{}),...(body?{'content-type':'application/json'}:{}),...headers},
      body:body?JSON.stringify(body):undefined,redirect:'manual',signal:AbortSignal.timeout(30000)});
    assert.equal(response.headers.get('cache-control'),'no-store');
    const data=await response.json();
    return {status:response.status,data,headers:response.headers};
  }
  const bearer=()=>`Bearer ${session.token}`;
  const mutation=(rid,base,byte=1)=>({version:1,generation,operation_id:opaque(),base_revision:base,deleted:false,record:record(id,rid,byte)});
  async function login(device=opaque(), key=password){
    const result=await request('/v1/sessions',{method:'POST',auth:basic(id,key).replace('Basic ','bAsIc '),body:{version:1,device_id:device,device_name:'Synthetic test device'},headers:{'content-type':'application/json; charset=utf-8'}});
    assert.equal(result.status,201);
    assert.equal(typeof result.data.token==='string' && /^[A-Za-z0-9_-]{43}$/.test(result.data.token),true,'opaque session token shape');
    return result.data;
  }
  await t.test('one expiring setup grant creates exactly one owner under a race',async()=>{
    const body={version:1,vault_id:id,header:firstHeader,password_credential:password,recovery_credential:recovery};
    await server.sql(`UPDATE sync_state SET setup_hash='${hash(Buffer.from(setup,'base64url'))}',setup_expires=0 WHERE id=1`);
    assert.equal((await request('/v1/register',{method:'POST',auth:`Bearer ${setup}`,body})).status,401);
    await server.sql(`UPDATE sync_state SET setup_hash='${hash(Buffer.from(setup,'base64url'))}',setup_expires=${Math.floor(Date.now()/1000)+600} WHERE id=1`);
    const results=await Promise.all([request('/v1/register',{method:'POST',auth:`Bearer ${setup}`,body}),request('/v1/register',{method:'POST',auth:`Bearer ${setup}`,body})]);
    assert.deepEqual(results.map(result=>result.status).sort(),[201,401]);
    const config=await request(`/v1/accounts/${id}/config`);
    assert.equal(config.status,200);generation=config.data.generation;
    assert.equal(config.data.header.vaultId,id);
    assert.equal(JSON.stringify(config.data).includes('password_hash'),false);
  });
  await t.test('credential realms, malformed/version/origin/size controls fail closed',async()=>{
    const body={version:1,device_id:opaque(),device_name:'Synthetic test device'};
    for(const auth of [basic(id,credential(99)),basic(opaque(),password),`Bearer ${password}`,basic(id,recovery)]){
      const result=await request('/v1/sessions',{method:'POST',auth,body});assert.equal(result.status,401);assert.deepEqual(result.data,{error:'unauthorized'});
    }
    assert.equal((await request('/v1/sessions',{method:'POST',auth:basic(id,password),body:{...body,version:2}})).status,426);
    assert.equal((await request('/v1/sessions',{method:'POST',auth:basic(id,password),body:{...body,extra:'synthetic'}})).status,400);
    assert.equal((await request('/v1/sessions',{method:'POST',auth:basic(id,password),body,headers:{origin:'https://untrusted.example'}})).status,403);
    assert.equal((await request('/v1/sessions',{method:'POST',body:{...body,device_name:'x'.repeat(20000)}})).status,413);
    session=await login();second=await login();
    const devices=await request('/v1/devices',{auth:bearer()});assert.equal(devices.status,200);assert.equal(devices.data.devices.length,2);
    assert.equal(JSON.stringify(devices.data).includes('token'),false);
  });
  const rid=opaque();let op, accepted, conflict;
  await t.test('mutation retries are idempotent and payload reuse is rejected',async()=>{
    op=mutation(rid,0);const first=await request('/v1/mutations',{method:'POST',auth:bearer(),body:op});assert.equal(first.status,200);accepted=first.data;
    const retry=await request('/v1/mutations',{method:'POST',auth:bearer(),body:{...op}});assert.deepEqual(retry.data,accepted);
    const reordered=Object.fromEntries(Object.entries({...op,record:Object.fromEntries(Object.entries(op.record).reverse())}).reverse());
    assert.deepEqual((await request('/v1/mutations',{method:'POST',auth:bearer(),body:reordered})).data,accepted);
    const changed=await request('/v1/mutations',{method:'POST',auth:bearer(),body:{...op,record:record(id,rid,4)}});assert.equal(changed.status,409);
  });
  await t.test('concurrent stale revisions preserve the current ciphertext and conflict receipt',async()=>{
    const a=mutation(rid,1,2), b=mutation(rid,1,3);
    const results=await Promise.all([request('/v1/mutations',{method:'POST',auth:bearer(),body:a}),request('/v1/mutations',{method:'POST',auth:bearer(),body:b})]);
    assert.deepEqual(results.map(result=>result.status).sort(),[200,409]);
    const index=results.findIndex(result=>result.status===409);conflict={body:[a,b][index],data:results[index].data};
    assert.equal(conflict.data.current.revision,2);
    await request('/v1/mutations',{method:'POST',auth:bearer(),body:mutation(rid,2,5)});
    const retry=await request('/v1/mutations',{method:'POST',auth:bearer(),body:conflict.body});assert.equal(retry.status,409);assert.deepEqual(retry.data,conflict.data);
  });
  await t.test('paginated pulls freeze an upper sequence while new writes arrive',async()=>{
    const first=await request(`/v1/changes?generation=${generation}&after=0&limit=1`,{auth:bearer()});assert.equal(first.status,200);
    assert.deepEqual(first.data.changes[0].record,op.record);
    await request('/v1/mutations',{method:'POST',auth:bearer(),body:mutation(opaque(),0,6)});
    let page=first.data;const seen=[...page.changes];
    while(page.has_more){const next=await request(`/v1/changes?generation=${generation}&after=${page.cursor}&until=${first.data.until}&limit=1`,{auth:bearer()});assert.equal(next.status,200);page=next.data;seen.push(...page.changes)}
    assert.equal(seen.length,3);assert.equal(page.cursor,first.data.until);
    assert.equal((await request(`/v1/changes?generation=${generation}&after=99999999`,{auth:bearer()})).status,409);
  });
  await t.test('tombstones remain and deleted identifiers cannot be reused',async()=>{
    const deleted={...mutation(rid,3,5),deleted:true};assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:deleted})).status,200);
    for(const base of [0,4])assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:mutation(rid,base)})).status,409);
  });
  await t.test('an interrupted history write rolls back record and receipt',async()=>{
    await server.sql("CREATE TRIGGER synthetic_abort BEFORE INSERT ON sync_changes BEGIN SELECT RAISE(ABORT,'synthetic interruption'); END");
    const failed=mutation(opaque(),0,8);assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:failed})).status,503);
    await server.sql('DROP TRIGGER synthetic_abort');
    const retry=await request('/v1/mutations',{method:'POST',auth:bearer(),body:failed});assert.equal(retry.status,200);assert.equal(retry.data.revision,1);
  });
  await t.test('strict envelopes, operation namespaces, and bounded large pages',async()=>{
    const invalid=[{...record(id,opaque()),type:'unknown'},{...record(id,opaque()),vaultId:opaque()},
      {...record(id,opaque()),nonce:'bad='},{...record(id,opaque()),extra:'rejected'}];
    for(const envelope of invalid)assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:{...mutation(envelope.recordId,0),record:envelope}})).status,400);
    const start=await request(`/v1/changes?generation=${generation}&after=0`,{auth:bearer()});
    const after=start.data.until;
    for(let i=0;i<3;i++){
      const rid=opaque(), body={...mutation(rid,0),record:record(id,rid,10+i,12288)};
      assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body})).status,200);
    }
    const page=await request(`/v1/changes?generation=${generation}&after=${after}&limit=50`,{auth:bearer()});
    assert.equal(page.status,200);assert.equal(page.data.changes.length,1);assert.equal(page.data.has_more,true);
    assert.equal(Buffer.from(page.data.changes[0].record.ciphertext,'base64').length,12288);
    assert.ok(Buffer.byteLength(JSON.stringify(page.data))<=32768);
    const next=await request(`/v1/changes?generation=${generation}&after=${page.data.cursor}&until=${page.data.until}`,{auth:bearer()});
    assert.equal(next.data.changes.length,1);assert.equal(next.data.has_more,true);
    const last=await request(`/v1/changes?generation=${generation}&after=${next.data.cursor}&until=${page.data.until}`,{auth:bearer()});
    assert.equal(last.data.changes.length,1);assert.equal(last.data.has_more,false);
    const malformed=await fetch(server.base+'/v1/mutations',{method:'POST',headers:{authorization:bearer(),'content-type':'application/json'},body:'{"version":1,',duplex:'half'});
    assert.equal(malformed.status,400);
    const streamed=await fetch(server.base+'/v1/mutations',{method:'POST',headers:{authorization:bearer(),'content-type':'application/json'},duplex:'half',
      body:new ReadableStream({start(c){for(let i=0;i<28;i++)c.enqueue(Buffer.alloc(65536,32));c.close()}})});
    assert.equal(streamed.status,413);
  });
  await t.test('revocation and expiry reject even previously accepted operation retries',async()=>{
    const revoked=await request(`/v1/devices/${second.device_id}`,{method:'DELETE',auth:bearer()});assert.equal(revoked.status,200);
    assert.equal((await request('/v1/devices',{auth:`Bearer ${second.token}`})).status,401);
    await server.sql(`UPDATE sync_sessions SET expires_at=0 WHERE device_id='${session.device_id}'`);
    assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:op})).status,401);
    session=await login();
  });
  await t.test('password and recovery replacements are atomic, conditional and retryable',async()=>{
    const nextPassword=credential(33), nextHeader=header(id,3,firstHeader.recovery);
    const change={version:1,generation,operation_id:opaque(),expected_generation:1,expected_header_revision:1,header:nextHeader,password_credential:nextPassword};
    await server.sql("CREATE TRIGGER synthetic_credential_abort BEFORE UPDATE ON sync_accounts BEGIN SELECT RAISE(ABORT,'synthetic interruption'); END");
    assert.equal((await request('/v1/credentials/password',{method:'POST',auth:basic(id,password),body:change})).status,503);
    assert.equal((await request('/v1/devices',{auth:bearer()})).status,200);
    await server.sql('DROP TRIGGER synthetic_credential_abort');
    const applied=await request('/v1/credentials/password',{method:'POST',auth:basic(id,password),body:change});assert.equal(applied.status,200);assert.equal(applied.data.applied_generation,2);
    const retry=await request('/v1/credentials/password',{method:'POST',auth:basic(id,password),body:change});assert.deepEqual(retry.data,applied.data);
    assert.equal((await request('/v1/devices',{auth:bearer()})).status,401);
    session=await login(opaque(),nextPassword);
    const recovered={...change,operation_id:opaque(),expected_generation:2,expected_header_revision:2,header:header(id,4,firstHeader.recovery),password_credential:credential(44)};
    assert.equal((await request('/v1/credentials/recovery',{method:'POST',auth:basic(id,nextPassword),body:recovered})).status,401);
    const restored=await request('/v1/credentials/recovery',{method:'POST',auth:basic(id,recovery),body:recovered});assert.equal(restored.status,200);
    assert.equal((await request('/v1/credentials/recovery',{method:'POST',auth:basic(id,recovery),body:recovered})).data.applied_generation,3);
    session=await login(opaque(),credential(44));
    const stale={...recovered,operation_id:opaque()};assert.equal((await request('/v1/credentials/recovery',{method:'POST',auth:basic(id,recovery),body:stale})).status,409);
    const altered={...recovered,operation_id:opaque(),expected_generation:3,expected_header_revision:3,header:header(id,5,{nonce:Buffer.alloc(24,9).toString('base64'),ciphertext:Buffer.alloc(48,9).toString('base64')})};
    assert.equal((await request('/v1/credentials/recovery',{method:'POST',auth:basic(id,recovery),body:altered})).status,409);
  });
  await t.test('server generation restoration invalidates sessions and requires reconciliation',async()=>{
    const old=generation;await server.sql(`UPDATE sync_state SET generation='${opaque()}' WHERE id=1`);
    assert.equal((await request('/v1/devices',{auth:bearer()})).status,401);
    session=await login(opaque(),credential(44));generation=session.generation;
    assert.notEqual(generation,old);
    assert.equal((await request(`/v1/changes?generation=${old}&after=0`,{auth:bearer()})).status,409);
  });
  await t.test('admission budgets reject further work without leaking stored values',async()=>{
    const minute=Math.floor(Date.now()/60000);
    await server.sql(`INSERT INTO sync_limits(scope,bucket,used) VALUES ${[-1,0,1].map(offset=>`('global-minute',${minute+offset},120)`).join(',')} ON CONFLICT(scope,bucket) DO UPDATE SET used=120`);
    const response=await request('/v1/devices',{auth:bearer()});assert.equal(response.status,429);assert.deepEqual(response.data,{error:'rate_limited'});assert.ok(response.headers.get('retry-after'));
  });
  await t.test('live-device cap permits replacement and invalidates the previous token',async()=>{
    for(let i=0;i<15;i++){
      if(i===8)await server.sql('DELETE FROM sync_limits');
      await login(opaque(),credential(44));
    }
    await server.sql('DELETE FROM sync_limits');
    const full=await request('/v1/sessions',{method:'POST',auth:basic(id,credential(44)),body:{version:1,device_id:opaque(),device_name:'Synthetic excess device'}});
    assert.equal(full.status,409);
    const old=session;session=await login(session.device_id,credential(44));
    assert.equal((await request('/v1/devices',{auth:`Bearer ${old.token}`})).status,401);
    assert.equal((await request('/v1/devices',{auth:bearer()})).data.devices.length,16);
  });
  await t.test('storage bounds keep receipts retryable and reject new work atomically',async()=>{
    const retryable=mutation(opaque(),0);
    assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:retryable})).status,200);
    await server.sql('UPDATE sync_state SET payload_bytes=67108864 WHERE id=1');
    assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:retryable})).status,200);
    assert.equal((await request('/v1/mutations',{method:'POST',auth:bearer(),body:mutation(opaque(),0)})).status,507);
    assert.equal((await request(`/v1/changes?generation=${generation}&after=0&limit=1`,{auth:bearer()})).status,200);
  });
});
