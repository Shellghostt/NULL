import { spawn } from 'node:child_process';
import { mkdtemp, writeFile, rm, readFile, mkdir, readdir } from 'node:fs/promises';
import { createHash, randomBytes } from 'node:crypto';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';

const root = fileURLToPath(new URL('../', import.meta.url));
const cli = path.join(root, 'node_modules/wrangler/bin/wrangler.js');
export const hash = value => createHash('sha256').update(value).digest('hex');
export const opaque = () => randomBytes(16).toString('base64url');
export const credential = byte => Buffer.alloc(32, byte).toString('base64');
export const basic = (id, key) => `Basic ${Buffer.from(`${id}:${key}`).toString('base64')}`;
export const header = (id, byte = 1, recovery = null) => ({version:1,vaultId:id,
  kdf:{algorithm:'argon2id13',salt:Buffer.alloc(16,byte).toString('base64'),memory:67108864,operations:3},
  password:{nonce:Buffer.alloc(24,byte).toString('base64'),ciphertext:Buffer.alloc(48,byte).toString('base64')},
  recovery:recovery ?? {nonce:Buffer.alloc(24,7).toString('base64'),ciphertext:Buffer.alloc(48,7).toString('base64')}});
export const record = (vault, id, byte = 1, size = 32) => ({version:1,vaultId:vault,recordId:id,type:'login',
  nonce:Buffer.alloc(24,byte).toString('base64'),ciphertext:Buffer.alloc(size,byte).toString('base64')});

// Explicit opt-in for an isolated, disposable remote database. No automatic
// creation/deployment, credential-file reads, or production configuration.
export async function remoteServer() {
  const config=process.env.NULL_TEST_REMOTE_CONFIG;
  const base=process.env.NULL_TEST_REMOTE_BASE;
  if(!config||!base||!/^https:\/\/null-m4-test-[a-z0-9-]+\.[a-z0-9-]+\.workers\.dev$/.test(base))throw new Error('Expected disposable M4 test origin.');
  const parsed=JSON.parse(await readFile(config,'utf8'));
  const name=new URL(base).hostname.split('.')[0];
  if(parsed.name!==name||parsed.d1_databases?.[0]?.database_name!==name||parsed.vars?.PUBLIC_ORIGIN!==base)throw new Error('Remote fixture configuration mismatch.');
  const state=await mkdtemp(path.join(os.tmpdir(),'null-m4-remote-'));
  const server={base,async sql(statement){
    const file=path.join(state,'fixture.sql');await writeFile(file,statement);
    // Remote --file is a bulk-import API and returns import metadata, not SELECT
    // rows. Keep fixture writes in files; use the query API for read-only checks.
    const input=/^\s*SELECT\b/i.test(statement)?['--command',statement]:['--file',file];
    const output=await new Promise((resolve,reject)=>{
      const child=spawn(process.execPath,[cli,'--config',config,'d1','execute','NULL_DB','--remote',...input,'--yes','--json'],{cwd:root,env:{...process.env,CI:'true',WRANGLER_SEND_METRICS:'false'},windowsHide:true,stdio:['ignore','pipe','pipe']});
      let out='';child.stdout.on('data',c=>{out+=c});child.stderr.resume();child.on('error',()=>reject(new Error('Remote fixture unavailable.')));child.on('exit',code=>code===0?resolve(out):reject(new Error('Remote fixture failed.')));
    });return JSON.parse(output.slice(output.indexOf('[')));
  },async close(){
    if(path.dirname(path.resolve(state))!==path.resolve(os.tmpdir())||!path.basename(state).startsWith('null-m4-remote-'))throw new Error('Unexpected remote fixture directory.');
    await rm(state,{recursive:true,force:true,maxRetries:10,retryDelay:100});
  }};
  // This opt-in helper owns only the disposable prefix-checked fixture above.
  // Each serial test file starts with an empty synthetic account.
  await server.sql("DELETE FROM sync_uploads;DELETE FROM sync_accounts;DELETE FROM sync_sessions;DELETE FROM sync_receipts;DELETE FROM sync_changes;DELETE FROM sync_records;DELETE FROM sync_limits;UPDATE sync_state SET setup_hash=NULL,setup_expires=0,payload_bytes=0,record_count=0,change_count=0,receipt_count=0");
  return server;
}

export async function localServer({migrate = true, migrationLimit = null} = {}) {
  const state = await mkdtemp(path.join(os.tmpdir(), 'null-m4-'));
  const children = new Set();
  const socket = net.createServer();
  await new Promise(resolve => socket.listen(0,'127.0.0.1',resolve));
  const port = socket.address().port;
  await new Promise(resolve => socket.close(resolve));
  const base = `http://127.0.0.1:${port}`;
  const config = path.join(state,'wrangler.json');
  let migrations=path.join(root,'migrations');
  if(migrationLimit!==null){
    migrations=path.join(state,'migration-fixture');await mkdir(migrations);
    for(const name of await readdir(path.join(root,'migrations'))){
      if(/^\d{4}_.*\.sql$/.test(name)&&Number(name.slice(0,4))<=migrationLimit)
        await writeFile(path.join(migrations,name),await readFile(path.join(root,'migrations',name)));
    }
  }
  await writeFile(config,JSON.stringify({name:'null-m4-local-test',main:path.join(root,'build/worker/shim.mjs'),
    compatibility_date:'2026-12-22',workers_dev:false,preview_urls:false,observability:{enabled:false},
    vars:{PUBLIC_ORIGIN:base,ALLOW_LOOPBACK:'true'},
    d1_databases:[{binding:'NULL_DB',database_name:'null-m4-local-test',database_id:'00000000-0000-0000-0000-000000000000',migrations_dir:migrations}]}));
  function launch(args) {
    const child = spawn(process.execPath,[cli,'--config',config,...args],{cwd:root,
      env:{...process.env,CI:'true',WRANGLER_SEND_METRICS:'false'},windowsHide:true,stdio:['ignore','pipe','pipe']});
    children.add(child);
    let output='';
    for (const stream of [child.stdout,child.stderr]) stream.on('data',chunk=>{output=(output+chunk).slice(-10000)});
    const done=new Promise((resolve,reject)=>{child.on('error',()=>reject(new Error('Local runtime could not start.')));
      child.on('exit',code=>{children.delete(child);code===0?resolve(output):reject(new Error('Local runtime command failed.'))})});
    done.catch(()=>{});
    return {child,done};
  }
  async function sql(statement) {
    const file=path.join(state,'fixture.sql'); await writeFile(file,statement);
    const output=await launch(['d1','execute','NULL_DB','--local','--persist-to',state,'--file',file,'--yes','--json']).done;
    return JSON.parse(output.slice(output.indexOf('[')));
  }
  async function close() {
    for(const child of children){
      if(process.platform==='win32') await new Promise(resolve=>{const killer=spawn('taskkill',['/pid',String(child.pid),'/t','/f'],{windowsHide:true,stdio:'ignore'});killer.on('close',resolve);killer.on('error',resolve)});
      else {child.kill('SIGTERM');await new Promise(resolve=>child.once('exit',resolve))}
    }
    if(path.dirname(path.resolve(state))!==path.resolve(os.tmpdir()) || !path.basename(state).startsWith('null-m4-')) throw new Error('Unexpected test directory.');
    await rm(state,{recursive:true,force:true,maxRetries:10,retryDelay:100});
  }
  try {
    if (migrate) await launch(['d1','migrations','apply','NULL_DB','--local','--persist-to',state]).done;
    const dev=launch(['dev','--local','--ip','127.0.0.1','--port',String(port),'--persist-to',state,'--log-level','error']);
    let ready=false;
    for(let i=0;i<120;i++){
      if(dev.child.exitCode!==null) throw new Error('Local Worker exited.');
      try{await fetch(`${base}/health`,{signal:AbortSignal.timeout(1000)});ready=true;break}catch{await delay(300)}
    }
    if(!ready) throw new Error('Local Worker did not become ready.');
    return {base,sql,close};
  }catch(error){await close();throw error}
}
