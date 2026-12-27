import assert from 'node:assert/strict';
import {test} from 'node:test';
import {randomBytes} from 'node:crypto';
import {localServer,opaque,credential,basic,hash,header,record} from './harness.mjs';
test('reconciliation can seed a missing tombstone but can never resurrect it',{timeout:120000},async()=>{
 const server=await localServer();
 try{
  const id=opaque(),setup=randomBytes(32).toString('base64url'),key=credential(91);
  await server.sql(`UPDATE sync_state SET setup_hash='${hash(Buffer.from(setup,'base64url'))}',setup_expires=${Math.floor(Date.now()/1000)+600}`);
  async function post(path,body,auth){const r=await fetch(server.base+path,{method:'POST',headers:{authorization:auth,'content-type':'application/json'},body:JSON.stringify(body)});return{status:r.status,data:await r.json()};}
  assert.equal((await post('/v1/register',{version:1,vault_id:id,header:header(id),password_credential:key,recovery_credential:credential(92)},`Bearer ${setup}`)).status,201);
  const session=(await post('/v1/sessions',{version:1,device_id:opaque(),device_name:'Synthetic reconciliation'},basic(id,key))).data;
  const rid=opaque(),body={version:1,generation:session.generation,operation_id:opaque(),base_revision:0,deleted:true,record:record(id,rid)};
  const result=await post('/v1/mutations',body,`Bearer ${session.token}`);assert.equal(result.status,200);assert.equal(result.data.deleted,true);
  assert.deepEqual((await post('/v1/mutations',body,`Bearer ${session.token}`)).data,result.data);
  assert.equal((await post('/v1/mutations',{...body,operation_id:opaque(),base_revision:1,deleted:false},`Bearer ${session.token}`)).status,409);
 }finally{await server.close()}
});
