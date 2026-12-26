import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {test} from 'node:test';
import {localServer,opaque,credential,basic,hash,header,record} from './harness.mjs';

test('free transport upgrade retains old ciphertext/history and retires old sessions/receipts',{timeout:120000},async()=>{
  const server=await localServer({migrationLimit:2});
  try {
    const vault=opaque(),rid=opaque(),key=credential(77),oldToken=Buffer.alloc(32,9).toString('base64url');
    const small=record(vault,rid,1),sqlText=value=>"'"+JSON.stringify(value).replaceAll("'","''")+"'";
    // Build a public synthetic large envelope within SQLite so the fixture SQL
    // stays below D1's statement-size limit. No plaintext or encryption keys.
    await server.sql(`INSERT INTO sync_accounts(id,vault_id,header,password_hash,recovery_hash) VALUES(1,'${vault}',${sqlText(header(vault))},'${hash(Buffer.from(key,'base64'))}','${hash(Buffer.alloc(32,88))}');
      INSERT INTO sync_sessions(token_hash,device_id,device_name,credential_generation,server_generation,created_at,expires_at)
      SELECT '${hash(Buffer.from(oldToken,'base64url'))}','${opaque()}','Synthetic old device',1,generation,0,9999999999 FROM sync_state;
      INSERT INTO sync_commands(generation,operation_id,request_hash,id,type,base_revision,deleted,record)
      SELECT generation,'${opaque()}','${hash('synthetic old operation')}','${rid}','login',0,0,
      json_set(${sqlText(small)},'$.ciphertext',substr(replace(hex(zeroblob(699062)),'0','A'),1,1398123)||'=') FROM sync_state;`);
    const before=await server.sql('SELECT generation FROM sync_state');
    await server.sql(await readFile(new URL('../migrations/0003_free_transport.sql',import.meta.url),'utf8'));
    const state=await server.sql('SELECT generation,(SELECT count(*) FROM sync_sessions) AS sessions,(SELECT count(*) FROM sync_receipts) AS receipts,(SELECT count(*) FROM sync_records) AS records,(SELECT count(*) FROM sync_changes) AS changes FROM sync_state');
    const migrated=state[0].results[0];assert.notEqual(migrated.generation,before[0].results[0].generation);
    assert.equal(migrated.sessions,0);assert.equal(migrated.receipts,0);assert.equal(migrated.records,1);assert.equal(migrated.changes,1);
    const stale=await fetch(server.base+'/v1/devices',{headers:{authorization:`Bearer ${oldToken}`}});assert.equal(stale.status,401);
    const login=await fetch(server.base+'/v1/sessions',{method:'POST',headers:{authorization:basic(vault,key),'content-type':'application/json'},body:JSON.stringify({version:1,device_id:opaque(),device_name:'Synthetic upgraded device'})});
    assert.equal(login.status,201);const session=await login.json();
    const response=await fetch(`${server.base}/v1/changes?generation=${session.generation}&after=0`,{headers:{authorization:`Bearer ${session.token}`}});
    const text=await response.text();assert.ok(Buffer.byteLength(text)<=32768);const item=JSON.parse(text).changes[0];
    assert.equal(item.id,rid);assert.equal(item.sequence,1);assert.equal(item.ciphertext_parts,86);assert.equal('ciphertext' in item.record,false);
    const chunk=await fetch(`${server.base}/v1/changes/1/chunks/85?generation=${session.generation}`,{headers:{authorization:`Bearer ${session.token}`}});
    assert.equal(chunk.status,200);assert.equal((await chunk.json()).chunk.endsWith('='),true);
  }finally{await server.close()}
});
