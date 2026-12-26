use serde_json::{Value, json};
use worker::wasm_bindgen::prelude::*;
use worker::*;

// Platform implementations only. Never log arguments or propagate JS errors.
#[wasm_bindgen(inline_js = r#"
export async function digestText(s) {return digestBytes(new TextEncoder().encode(s));}
async function digestBytes(a) {return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',a)),v=>v.toString(16).padStart(2,'0')).join('');}
export async function digestKey(s,url) {let a=decode(s,url);if(url&&btoa(String.fromCharCode(...a)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=/g,'')!==s)return '';return a.length===32?digestBytes(a):'';}
function decode(s,url) {if(url)s=s.replace(/-/g,'+').replace(/_/g,'/')+'='.repeat((4-s.length%4)%4);return Uint8Array.from(atob(s),c=>c.charCodeAt(0));}
export function base64Length(s) {
 if(typeof s!=='string'||s.length%4!==0||! /^[A-Za-z0-9+/]*={0,2}$/.test(s))return -1;
 // Re-encode the last quartet to reject nonzero padding bits without allocating
 // a decoded copy of a large encrypted record.
 if(s.length&&btoa(atob(s.slice(-4)))!==s.slice(-4))return -1;
 return s.length/4*3-(s.endsWith('==')?2:s.endsWith('=')?1:0);
}
export function equalDigest(a,b) {return crypto.subtle.timingSafeEqual(new TextEncoder().encode(a),new TextEncoder().encode(b));}
export function randomToken() {return btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))).replace(/\+/g,'-').replace(/\//g,'_').replace(/=/g,'');}
export function basicParts(s) {try {const a=atob(s);if(btoa(a)!==s)return '';return a;} catch{return '';}}
export async function boundedBody(req,max) {
 const length=req.headers.get('content-length');if(length!==null&&(!/^\d+$/.test(length)||Number(length)>max))throw 413;
 if(!req.body)return '';const reader=req.body.getReader();let size=0;const chunks=[];
 try {while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>max){await reader.cancel();throw 413;}chunks.push(value);}}
 finally {reader.releaseLock();}
 const all=new Uint8Array(size);let offset=0;for(const c of chunks){all.set(c,offset);offset+=c.length;}return new TextDecoder('utf-8',{fatal:true}).decode(all);
}
function canonical(v) {
 if(Array.isArray(v))return v.map(canonical);
 if(v!==null&&typeof v==='object')return Object.fromEntries(Object.keys(v).sort().map(k=>[k,canonical(v[k])]));
 return v;
}
export async function prepareMutation(req,max) {
 let v;try {v=JSON.parse(await boundedBody(req,max));}catch(e){throw e===413?413:400;}
 if(v===null||typeof v!=='object'||Array.isArray(v))throw 400;
 if(v.version!==1)throw 426;
 if(v.record===null||typeof v.record!=='object'||Array.isArray(v.record))throw 400;
 const length=base64Length(v.record.ciphertext);if(length<16)throw 400;if(length>12288)throw 413;
 const record=JSON.stringify(canonical(v.record));
 const hash=await digestText(JSON.stringify(canonical(v)));
 // Rust validates every metadata field. Ciphertext bytes are opaque and their
 // canonical encoding/length was checked above, without a second MiB parse.
 v.record.ciphertext='AAAAAAAAAAAAAAAAAAAAAA==';
 return [JSON.stringify(v),record,hash];
}
export function encodeChanges(metadata,headers,records) {
 const rows=Array.from(headers,(header,i)=>header.slice(0,-1)+',"record":'+records[i]+'}');
 return metadata.slice(0,-1)+',"changes":['+rows.join(',')+']}';
}
export function nativeResponse(body,status) {return new Response(body,{status});}
"#)]
extern "C" {
    #[wasm_bindgen(catch, js_name=digestText)]
    async fn digest_text(s: &str) -> std::result::Result<JsValue, JsValue>;
    #[wasm_bindgen(catch, js_name=digestKey)]
    async fn digest_key(s: &str, url: bool) -> std::result::Result<JsValue, JsValue>;
    #[wasm_bindgen(catch, js_name=base64Length)]
    fn base64_length(s: &str) -> std::result::Result<i32, JsValue>;
    #[wasm_bindgen(catch, js_name=equalDigest)]
    fn equal_digest(a: &str, b: &str) -> std::result::Result<bool, JsValue>;
    #[wasm_bindgen(catch, js_name=randomToken)]
    fn random_token() -> std::result::Result<String, JsValue>;
    #[wasm_bindgen(js_name=basicParts)]
    fn basic_parts(s: &str) -> String;
    #[wasm_bindgen(catch, js_name=boundedBody)]
    async fn bounded_body(
        req: &web_sys::Request,
        max: u32,
    ) -> std::result::Result<JsValue, JsValue>;
    #[wasm_bindgen(catch, js_name=prepareMutation)]
    async fn prepare_mutation(
        req: &web_sys::Request,
        max: u32,
    ) -> std::result::Result<js_sys::Array, JsValue>;
    #[wasm_bindgen(catch, js_name=encodeChanges)]
    fn encode_changes(
        metadata: &str,
        headers: &js_sys::Array,
        records: &js_sys::Array,
    ) -> std::result::Result<JsValue, JsValue>;
    #[wasm_bindgen(catch, js_name=nativeResponse)]
    fn native_response(
        body: &JsValue,
        status: u16,
    ) -> std::result::Result<web_sys::Response, JsValue>;
}

const DUMMY: &str = "0000000000000000000000000000000000000000000000000000000000000000";
type ApiResult<T> = std::result::Result<T, Failure>;
enum Payload {
    Json(Value),
    Native(JsValue),
}
impl From<Value> for Payload {
    fn from(value: Value) -> Self {
        Self::Json(value)
    }
}
#[derive(Debug)]
struct Failure(u16, &'static str);
impl From<worker::Error> for Failure {
    fn from(_: worker::Error) -> Self {
        Self(503, "unavailable")
    }
}
fn bad() -> Failure {
    Failure(400, "invalid_request")
}
fn unauth() -> Failure {
    Failure(401, "unauthorized")
}
fn now() -> i64 {
    (Date::now().as_millis() / 1000) as i64
}
fn string<'a>(v: &'a Value, k: &str) -> ApiResult<&'a str> {
    v.get(k).and_then(Value::as_str).ok_or_else(bad)
}
fn integer(v: &Value, k: &str) -> ApiResult<i64> {
    v.get(k)
        .and_then(Value::as_i64)
        .filter(|n| *n >= 0 && *n <= 9_007_199_254_740_991)
        .ok_or_else(bad)
}
fn fields(v: &Value, names: &[&str]) -> ApiResult<()> {
    let o = v.as_object().ok_or_else(bad)?;
    if o.len() != names.len() || !names.iter().all(|k| o.contains_key(*k)) {
        return Err(bad());
    }
    Ok(())
}
fn opaque(s: &str) -> bool {
    (22..=64).contains(&s.len())
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}
fn id(v: &Value, k: &str) -> ApiResult<String> {
    let s = string(v, k)?;
    if !opaque(s) {
        return Err(bad());
    }
    Ok(s.into())
}
fn b64(v: &Value, k: &str, min: i32, max: i32) -> ApiResult<()> {
    let n = base64_length(string(v, k)?).map_err(|_| bad())?;
    if n < min || n > max {
        return Err(bad());
    }
    Ok(())
}
fn validate_header(h: &Value, vault: &str) -> ApiResult<()> {
    fields(h, &["version", "vaultId", "kdf", "password", "recovery"])?;
    if h["version"] != 1 || string(h, "vaultId")? != vault {
        return Err(bad());
    }
    let k = &h["kdf"];
    fields(k, &["algorithm", "salt", "memory", "operations"])?;
    if k["algorithm"] != "argon2id13" || k["memory"] != 67108864 || k["operations"] != 3 {
        return Err(bad());
    }
    b64(k, "salt", 16, 16)?;
    for name in ["password", "recovery"] {
        let b = &h[name];
        fields(b, &["nonce", "ciphertext"])?;
        b64(b, "nonce", 24, 24)?;
        b64(b, "ciphertext", 48, 48)?;
    }
    if h.to_string().len() > 8192 {
        return Err(Failure(413, "too_large"));
    }
    Ok(())
}
fn validate_record(r: &Value, vault: &str) -> ApiResult<()> {
    fields(
        r,
        &[
            "version",
            "vaultId",
            "recordId",
            "type",
            "nonce",
            "ciphertext",
        ],
    )?;
    if r["version"] != 1
        || string(r, "vaultId")? != vault
        || !opaque(string(r, "recordId")?)
        || !["login", "note", "apiKey", "sshKey", "folder"].contains(&string(r, "type")?)
    {
        return Err(bad());
    }
    b64(r, "nonce", 24, 24)?;
    b64(r, "ciphertext", 16, 1048592)
}
async fn text_hash(s: &str) -> ApiResult<String> {
    digest_text(s)
        .await
        .map_err(|_| Failure(503, "unavailable"))?
        .as_string()
        .ok_or(Failure(503, "unavailable"))
}
async fn key_hash(s: &str, url: bool) -> ApiResult<String> {
    if (!url && base64_length(s).map_err(|_| unauth())? != 32)
        || (url && (s.len() != 43 || !opaque(s)))
    {
        return Err(unauth());
    }
    let h = digest_key(s, url)
        .await
        .map_err(|_| unauth())?
        .as_string()
        .ok_or_else(unauth)?;
    if h.len() != 64 {
        return Err(unauth());
    }
    Ok(h)
}
fn eq(a: &str, b: &str) -> bool {
    a.len() == 64 && b.len() == 64 && equal_digest(a, b).unwrap_or(false)
}
fn stmt(db: &D1Database, sql: &str, values: Vec<JsValue>) -> ApiResult<D1PreparedStatement> {
    Ok(db.prepare(sql).bind(&values)?)
}
fn js(s: &str) -> JsValue {
    JsValue::from_str(s)
}
fn num(n: i64) -> JsValue {
    JsValue::from_f64(n as f64)
}
async fn first(db: &D1Database, sql: &str, values: Vec<JsValue>) -> ApiResult<Option<Value>> {
    Ok(stmt(db, sql, values)?.first::<Value>(None).await?)
}
fn gate(
    db: &D1Database,
    kind: &str,
    hash: &str,
    generation: &str,
    op: &str,
    request_hash: &str,
) -> ApiResult<D1PreparedStatement> {
    stmt(
        db,
        "INSERT INTO sync_gate(kind,hash,generation,now,operation_id,request_hash) VALUES(?,?,?,?,?,?)",
        vec![
            js(kind),
            js(hash),
            js(generation),
            num(now()),
            js(op),
            js(request_hash),
        ],
    )
}
async fn batch(db: &D1Database, statements: Vec<D1PreparedStatement>) -> ApiResult<Vec<D1Result>> {
    db.batch(statements).await.map_err(|e| {
        // Classify only known trigger messages. Never expose provider SQL/errors.
        let s = e.to_string();
        if s.contains("unauthorized") {
            unauth()
        } else if s.contains("operation_reuse") {
            Failure(409, "operation_reuse")
        } else if s.contains("upload_limit") {
            Failure(409, "upload_limit")
        } else if s.contains("upload_incomplete") {
            Failure(409, "upload_incomplete")
        } else if s.contains("generation") {
            Failure(409, "generation_changed")
        } else if s.contains("storage_full") {
            Failure(507, "storage_full")
        } else {
            Failure(503, "unavailable")
        }
    })
}
fn results(r: &D1Result) -> ApiResult<Vec<Value>> {
    Ok(r.results::<Value>()?)
}
fn response(value: Payload, status: u16) -> Result<Response> {
    let h = Headers::new();
    h.set("Content-Type", "application/json")?;
    h.set("Cache-Control", "no-store")?;
    h.set("X-Content-Type-Options", "nosniff")?;
    h.set("Referrer-Policy", "no-referrer")?;
    if status == 429 {
        h.set("Retry-After", "60")?
    }
    let result = match value {
        Payload::Json(v) => Response::ok(v.to_string())?,
        Payload::Native(v) => Response::from(
            native_response(&v, status)
                .map_err(|_| worker::Error::RustError("Response unavailable".into()))?,
        ),
    };
    Ok(result.with_status(status).with_headers(h))
}
async fn body(req: &Request, max: u32) -> ApiResult<Value> {
    json_type(req)?;
    let raw = bounded_body(req.inner(), max)
        .await
        .map_err(|e| {
            if e.as_f64() == Some(413.0) {
                Failure(413, "too_large")
            } else {
                bad()
            }
        })?
        .as_string()
        .ok_or_else(bad)?;
    let v: Value = serde_json::from_str(&raw).map_err(|_| bad())?;
    if v.get("version").and_then(Value::as_u64) != Some(1) {
        return Err(Failure(426, "unsupported_version"));
    }
    Ok(v)
}
fn json_type(req: &Request) -> ApiResult<()> {
    let value = req.headers().get("Content-Type")?.ok_or_else(bad)?;
    if !value
        .split(';')
        .next()
        .unwrap_or("")
        .trim()
        .eq_ignore_ascii_case("application/json")
    {
        return Err(bad());
    }
    Ok(())
}
fn auth_header(req: &Request, scheme: &str) -> ApiResult<String> {
    let h = req.headers().get("Authorization")?.ok_or_else(unauth)?;
    if h.len() > 512 {
        return Err(unauth());
    }
    let mut parts = h.split_ascii_whitespace();
    let name = parts.next().ok_or_else(unauth)?;
    let credential = parts.next().ok_or_else(unauth)?;
    if !name.eq_ignore_ascii_case(scheme.trim()) || parts.next().is_some() {
        return Err(unauth());
    }
    Ok(credential.to_owned())
}
async fn limit(db: &D1Database, scope: &str, bucket: i64, max: i64) -> ApiResult<()> {
    let r=first(db,"INSERT INTO sync_limits(scope,bucket,used) VALUES(?,?,1) ON CONFLICT(scope,bucket) DO UPDATE SET used=used+1 WHERE used<? RETURNING used",vec![js(scope),num(bucket),num(max)]).await?;
    if r.is_none() {
        return Err(Failure(429, "rate_limited"));
    }
    Ok(())
}
async fn admit(db: &D1Database, req: &Request) -> ApiResult<()> {
    // Exhausting the daily budget must also stop subsequent counter writes.
    limit(db, "global-day", now() / 86400, 2000).await?;
    limit(db, "global-minute", now() / 60, 120).await?;
    let ip = req
        .headers()
        .get("CF-Connecting-IP")?
        .unwrap_or_else(|| "local".into());
    limit(db, &format!("ip:{}", text_hash(&ip).await?), now() / 60, 60).await?;
    // Bounded admission means at most 2,000 new IP counters/day. Remove minute
    // counters after two minutes and daily counters after two days.
    stmt(db,"DELETE FROM sync_limits WHERE (scope<>'global-day' AND bucket<?) OR (scope='global-day' AND bucket<?)",vec![num(now()/60-2),num(now()/86400-2)])?.run().await?;
    Ok(())
}
fn path_number(s: &str) -> ApiResult<i64> {
    if s.is_empty() || s.len() > 16 || !s.bytes().all(|b| b.is_ascii_digit()) {
        return Err(bad());
    }
    s.parse::<i64>()
        .ok()
        .filter(|n| *n <= 9_007_199_254_740_991)
        .ok_or_else(bad)
}
struct Service {
    db: D1Database,
    state: Value,
    account: Option<Value>,
}
impl Service {
    fn generation(&self) -> &str {
        self.state["generation"].as_str().unwrap_or("")
    }
    async fn limit(&self, scope: &str, bucket: i64, max: i64) -> ApiResult<()> {
        limit(&self.db, scope, bucket, max).await
    }
    async fn basic(&self, req: &Request, kind: &str) -> ApiResult<String> {
        let raw = basic_parts(&auth_header(req, "Basic ")?);
        let (vault, key) = raw.split_once(':').ok_or_else(unauth)?;
        self.limit("credential-account", now() / 60, 12).await?;
        let supplied = key_hash(key, false).await?;
        let field = if kind == "recovery" {
            "recovery_hash"
        } else {
            "password_hash"
        };
        let target = self
            .account
            .as_ref()
            .and_then(|a| a[field].as_str())
            .unwrap_or(DUMMY);
        let matches = eq(&supplied, target);
        if !matches || self.account.as_ref().and_then(|a| a["vault_id"].as_str()) != Some(vault) {
            return Err(unauth());
        }
        Ok(supplied)
    }
    async fn session(&self, req: &Request) -> ApiResult<String> {
        let h = key_hash(&auth_header(req, "Bearer ")?, true).await?;
        let s=first(&self.db,"SELECT token_hash FROM sync_sessions s,sync_accounts a WHERE s.token_hash=? AND revoked=0 AND expires_at>? AND server_generation=? AND s.credential_generation=a.credential_generation",vec![js(&h),num(now()),js(self.generation())]).await?;
        let matches = eq(
            &h,
            s.as_ref()
                .and_then(|s| s["token_hash"].as_str())
                .unwrap_or(DUMMY),
        );
        if !matches {
            return Err(unauth());
        }
        self.limit("account-api", now() / 60, 90).await?;
        Ok(h)
    }
    fn account(&self) -> ApiResult<&Value> {
        self.account.as_ref().ok_or_else(unauth)
    }
    async fn register(&self, req: &Request) -> ApiResult<(Payload, u16)> {
        let v = body(req, 16384).await?;
        fields(
            &v,
            &[
                "version",
                "vault_id",
                "header",
                "password_credential",
                "recovery_credential",
            ],
        )?;
        let vault = id(&v, "vault_id")?;
        validate_header(&v["header"], &vault)?;
        let hash = key_hash(&auth_header(req, "Bearer ")?, true).await?;
        if !eq(&hash, self.state["setup_hash"].as_str().unwrap_or(DUMMY))
            || self.account.is_some()
            || self.state["setup_expires"].as_i64().unwrap_or(0) <= now()
        {
            return Err(unauth());
        }
        let password = key_hash(string(&v, "password_credential")?, false).await?;
        let recovery = key_hash(string(&v, "recovery_credential")?, false).await?;
        batch(&self.db,vec![gate(&self.db,"setup",&hash,self.generation(),"","")?,stmt(&self.db,"INSERT INTO sync_accounts(id,vault_id,header,password_hash,recovery_hash) VALUES(1,?,?,?,?)",vec![js(&vault),js(&v["header"].to_string()),js(&password),js(&recovery)])?,self.db.prepare("UPDATE sync_state SET setup_hash=NULL,setup_expires=0 WHERE id=1")]).await?;
        Ok((
            json!({"version":1,"status":"registered","generation":self.generation()}).into(),
            201,
        ))
    }
    async fn login(&self, req: &Request) -> ApiResult<(Payload, u16)> {
        let v = body(req, 8192).await?;
        fields(&v, &["version", "device_id", "device_name"])?;
        let device = id(&v, "device_id")?;
        let name = string(&v, "device_name")?;
        if name.is_empty() || name.len() > 80 || name.chars().any(char::is_control) {
            return Err(bad());
        }
        let h = self.basic(req, "password").await?;
        let token = random_token().map_err(|_| Failure(503, "unavailable"))?;
        let token_hash = key_hash(&token, true).await?;
        let expires = now() + 30 * 24 * 3600;
        let r=batch(&self.db,vec![gate(&self.db,"password",&h,self.generation(),"","")?,stmt(&self.db,"DELETE FROM sync_sessions WHERE device_id=? OR expires_at<=? OR revoked=1",vec![js(&device),num(now())])?,stmt(&self.db,"INSERT INTO sync_sessions(token_hash,device_id,device_name,credential_generation,server_generation,created_at,expires_at) SELECT ?,?,?,credential_generation,?,?,? FROM sync_accounts WHERE (SELECT count(*) FROM sync_sessions)<16 RETURNING device_id,credential_generation",vec![js(&token_hash),js(&device),js(name),js(self.generation()),num(now()),num(expires)])?]).await?;
        let rows = results(&r[2])?;
        let Some(row) = rows.first() else {
            return Err(Failure(409, "device_limit"));
        };
        Ok((
            json!({"version":1,"token":token,"device_id":device,"generation":self.generation(),"credential_generation":row["credential_generation"],"expires_at":expires}).into(),
            201,
        ))
    }
    async fn devices(&self, req: &Request, revoke: Option<&str>) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        let q = if let Some(device) = revoke {
            if !opaque(device) {
                return Err(bad());
            }
            stmt(
                &self.db,
                "UPDATE sync_sessions SET revoked=1 WHERE device_id=?",
                vec![js(device)],
            )?
        } else {
            stmt(
                &self.db,
                "SELECT device_id,device_name,created_at,expires_at FROM sync_sessions WHERE revoked=0 AND expires_at>? AND server_generation=? ORDER BY created_at,device_id",
                vec![num(now()), js(self.generation())],
            )?
        };
        let r = batch(
            &self.db,
            vec![gate(&self.db, "session", &h, self.generation(), "", "")?, q],
        )
        .await?;
        Ok((
            if revoke.is_some() {
                json!({"version":1,"status":"revoked"})
            } else {
                json!({"version":1,"devices":results(&r[1])?})
            }
            .into(),
            200,
        ))
    }
    async fn mutate(&self, req: &Request) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        json_type(req)?;
        let prepared =
            prepare_mutation(req.inner(), 32768)
                .await
                .map_err(|e| match e.as_f64() {
                    Some(413.0) => Failure(413, "too_large"),
                    Some(426.0) => Failure(426, "unsupported_version"),
                    _ => bad(),
                })?;
        let v: Value = serde_json::from_str(&prepared.get(0).as_string().ok_or_else(bad)?)
            .map_err(|_| bad())?;
        let encoded_record = prepared.get(1);
        let request_hash = prepared.get(2).as_string().ok_or_else(bad)?;
        fields(
            &v,
            &[
                "version",
                "generation",
                "operation_id",
                "base_revision",
                "deleted",
                "record",
            ],
        )?;
        if string(&v, "generation")? != self.generation() {
            return Err(Failure(409, "generation_changed"));
        }
        let op = id(&v, "operation_id")?;
        let base = integer(&v, "base_revision")?;
        let deleted = v["deleted"].as_bool().ok_or_else(bad)?;
        let vault = string(self.account()?, "vault_id")?;
        let record = &v["record"];
        validate_record(record, vault)?;
        let r=batch(&self.db,vec![gate(&self.db,"session",&h,self.generation(),"","")?,stmt(&self.db,"INSERT INTO sync_commands(generation,operation_id,request_hash,id,type,base_revision,deleted,record) VALUES(?,?,?,?,?,?,?,?)",vec![js(self.generation()),js(&op),js(&request_hash),js(string(record,"recordId")?),js(string(record,"type")?),num(base),num(i64::from(deleted)),encoded_record])?,stmt(&self.db,"SELECT status,result FROM sync_receipts WHERE generation=? AND operation_id=?",vec![js(self.generation()),js(&op)])?]).await?;
        receipt(&r[2])
    }
    async fn changes(&self, req: &Request) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        let url = req.url()?;
        let pairs: Vec<_> = url.query_pairs().collect();
        if pairs.len() > 4
            || pairs
                .iter()
                .any(|(k, _)| !["generation", "after", "until", "limit"].contains(&k.as_ref()))
        {
            return Err(bad());
        }
        let get = |key: &str| -> ApiResult<Option<String>> {
            let vs: Vec<_> = pairs.iter().filter(|(k, _)| k == key).collect();
            if vs.len() > 1 {
                return Err(bad());
            }
            Ok(vs.first().map(|(_, v)| v.to_string()))
        };
        if get("generation")?.as_deref() != Some(self.generation()) {
            return Err(Failure(409, "generation_changed"));
        }
        let number = |key: &str, default: i64| -> ApiResult<i64> {
            let Some(s) = get(key)? else {
                return Ok(default);
            };
            if s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()) {
                return Err(bad());
            }
            s.parse::<i64>()
                .ok()
                .filter(|n| *n <= 9_007_199_254_740_991)
                .ok_or_else(bad)
        };
        let after = number("after", 0)?;
        let until = number("until", 9_007_199_254_740_991)?;
        let limit = number("limit", 50)?;
        if !(1..=50).contains(&limit) {
            return Err(bad());
        }
        let r=batch(&self.db,vec![gate(&self.db,"session",&h,self.generation(),"","")?,self.db.prepare("SELECT coalesce(max(sequence),0) AS maximum FROM sync_changes"),stmt(&self.db,"WITH candidates AS (SELECT sequence,size FROM sync_changes WHERE sequence>? AND sequence<=? ORDER BY sequence LIMIT ?), selected AS (SELECT sequence,sum(size) OVER(ORDER BY sequence) AS bytes FROM candidates) SELECT c.sequence,c.id,c.revision,c.deleted,CASE WHEN length(json_extract(c.record,'$.ciphertext'))<=16384 THEN c.record ELSE json_remove(c.record,'$.ciphertext') END AS record,CASE WHEN length(json_extract(c.record,'$.ciphertext'))<=16384 THEN 0 ELSE (length(json_extract(c.record,'$.ciphertext'))+16383)/16384 END AS parts,length(json_extract(c.record,'$.ciphertext')) AS characters FROM selected s JOIN sync_changes c ON c.sequence=s.sequence WHERE s.bytes<=32768 ORDER BY c.sequence",vec![num(after),num(until),num(limit)])?]).await?;
        let max = results(&r[1])?[0]["maximum"]
            .as_i64()
            .ok_or(Failure(503, "unavailable"))?;
        if after > max || after > until || (get("until")?.is_some() && until > max) {
            return Err(Failure(409, "cursor_regression"));
        }
        let upper = until.min(max);
        #[derive(serde::Deserialize)]
        #[serde(deny_unknown_fields)]
        struct StoredChange {
            sequence: i64,
            id: String,
            revision: i64,
            deleted: i64,
            parts: i64,
            characters: i64,
            #[serde(with = "worker::d1::serde_wasm_bindgen::preserve")]
            record: JsValue,
        }
        let rows = r[2].results::<StoredChange>()?;
        let headers = js_sys::Array::new();
        let records = js_sys::Array::new();
        let mut cursor = after;
        for row in rows {
            cursor = row.sequence;
            headers.push(&js(&json!({"sequence":cursor,"id":row.id,"revision":row.revision,"deleted":row.deleted==1,"ciphertext_parts":row.parts,"ciphertext_chars":row.characters}).to_string()));
            records.push(&row.record);
        }
        // SQL already bounded the page and stored records were strictly
        // validated at admission. Keep ciphertext in native JS strings instead
        // of copying MiB payloads across the Wasm boundary in both directions.
        let metadata = json!({"version":1,"generation":self.generation(),"until":upper,"cursor":cursor,"has_more":cursor<upper});
        let encoded = encode_changes(&metadata.to_string(), &headers, &records)
            .map_err(|_| Failure(503, "unavailable"))?;
        Ok((Payload::Native(encoded), 200))
    }

    async fn stage(&self, req: &Request, tail: &str) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        let parts: Vec<_> = tail.split('/').collect();
        if parts.len() != 2 || !opaque(parts[0]) {
            return Err(bad());
        }
        let index = path_number(parts[1])?;
        let v = body(req, 32768).await?;
        fields(&v, &["version", "generation", "parts", "chunk"])?;
        if string(&v, "generation")? != self.generation() {
            return Err(Failure(409, "generation_changed"));
        }
        let count = integer(&v, "parts")?;
        let chunk = string(&v, "chunk")?;
        if !(1..=86).contains(&count) || index >= count || chunk.len() > 16384 {
            return Err(bad());
        }
        let decoded = base64_length(chunk).map_err(|_| bad())?;
        if !(1..=12288).contains(&decoded)
            || (index < count - 1 && (chunk.len() != 16384 || chunk.contains('=')))
        {
            return Err(bad());
        }
        let hash = text_hash(chunk).await?;
        batch(&self.db,vec![gate(&self.db,"session",&h,self.generation(),"","")?,stmt(&self.db,
          "INSERT INTO sync_stage_commands(generation,id,parts,part,hash,chunk,decoded_bytes,now) VALUES(?,?,?,?,?,?,?,?)",
          vec![js(self.generation()),js(parts[0]),num(count),num(index),js(&hash),js(chunk),num(i64::from(decoded)),num(now())])?]).await?;
        Ok((
            json!({"version":1,"status":"staged","operation_id":parts[0],"index":index}).into(),
            200,
        ))
    }
    async fn discard_upload(&self, req: &Request, operation: &str) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        if !opaque(operation) {
            return Err(bad());
        }
        batch(
            &self.db,
            vec![
                gate(&self.db, "session", &h, self.generation(), "", "")?,
                stmt(
                    &self.db,
                    "DELETE FROM sync_uploads WHERE generation=? AND id=?",
                    vec![js(self.generation()), js(operation)],
                )?,
            ],
        )
        .await?;
        Ok((
            json!({"version":1,"status":"discarded","operation_id":operation}).into(),
            200,
        ))
    }
    async fn commit_upload(&self, req: &Request) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        let v = body(req, 16384).await?;
        fields(
            &v,
            &[
                "version",
                "generation",
                "operation_id",
                "base_revision",
                "deleted",
                "record",
                "chunks",
            ],
        )?;
        if string(&v, "generation")? != self.generation() {
            return Err(Failure(409, "generation_changed"));
        }
        let op = id(&v, "operation_id")?;
        let base = integer(&v, "base_revision")?;
        let deleted = v["deleted"].as_bool().ok_or_else(bad)?;
        let record = &v["record"];
        fields(record, &["version", "vaultId", "recordId", "type", "nonce"])?;
        let mut complete = record.clone();
        complete["ciphertext"] = json!("AAAAAAAAAAAAAAAAAAAAAA==");
        validate_record(&complete, string(self.account()?, "vault_id")?)?;
        let hashes = v["chunks"].as_array().ok_or_else(bad)?;
        if hashes.is_empty()
            || hashes.len() > 86
            || hashes.iter().any(|h| {
                h.as_str().is_none_or(|s| {
                    s.len() != 64
                        || !s
                            .bytes()
                            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
                })
            })
        {
            return Err(bad());
        }
        let request_hash = text_hash(&format!("chunks:{}", v)).await?;
        let r=batch(&self.db,vec![gate(&self.db,"session",&h,self.generation(),"","")?,stmt(&self.db,
         "INSERT INTO sync_commit_commands(generation,operation_id,request_hash,id,type,base_revision,deleted,record,hashes,now) VALUES(?,?,?,?,?,?,?,?,?,?)",
         vec![js(self.generation()),js(&op),js(&request_hash),js(string(record,"recordId")?),js(string(record,"type")?),num(base),num(i64::from(deleted)),js(&record.to_string()),js(&v["chunks"].to_string()),num(now())])?,stmt(&self.db,"SELECT status,result FROM sync_receipts WHERE generation=? AND operation_id=?",vec![js(self.generation()),js(&op)])?]).await?;
        receipt(&r[2])
    }
    async fn download_chunk(&self, req: &Request, tail: &str) -> ApiResult<(Payload, u16)> {
        let h = self.session(req).await?;
        let parts: Vec<_> = tail.split('/').collect();
        if parts.len() != 3 || parts[1] != "chunks" {
            return Err(bad());
        }
        let sequence = path_number(parts[0])?;
        let index = path_number(parts[2])?;
        if sequence == 0 || index >= 86 {
            return Err(bad());
        }
        let url = req.url()?;
        let query: Vec<_> = url.query_pairs().collect();
        if query.len() != 1 || query[0].0 != "generation" {
            return Err(bad());
        }
        if query[0].1 != self.generation() {
            return Err(Failure(409, "generation_changed"));
        }
        let r=batch(&self.db,vec![gate(&self.db,"session",&h,self.generation(),"","")?,stmt(&self.db,
         "SELECT substr(json_extract(record,'$.ciphertext'),?,16384) AS chunk,length(json_extract(record,'$.ciphertext')) AS characters FROM sync_changes WHERE sequence=?",
         vec![num(index*16384+1),num(sequence)])?]).await?;
        let rows = results(&r[1])?;
        let row = rows.first().ok_or(Failure(404, "not_found"))?;
        let count = (integer(row, "characters")? + 16383) / 16384;
        if index >= count {
            return Err(bad());
        }
        Ok((json!({"version":1,"generation":self.generation(),"sequence":sequence,"index":index,"parts":count,"chunk":row["chunk"]}).into(),200))
    }
    async fn credentials(&self, req: &Request, kind: &str) -> ApiResult<(Payload, u16)> {
        let v = body(req, 16384).await?;
        fields(
            &v,
            &[
                "version",
                "generation",
                "operation_id",
                "expected_generation",
                "expected_header_revision",
                "header",
                "password_credential",
            ],
        )?;
        if string(&v, "generation")? != self.generation() {
            return Err(Failure(409, "generation_changed"));
        }
        let vault = string(self.account()?, "vault_id")?;
        validate_header(&v["header"], vault)?;
        let op = id(&v, "operation_id")?;
        let expected = integer(&v, "expected_generation")?;
        let revision = integer(&v, "expected_header_revision")?;
        let request_hash = text_hash(&format!("{kind}:{}", v)).await?;
        // Only this exact operation may authenticate with its retired verifier.
        // Such a retry returns the receipt; it never grants current account access.
        let receipt_row=first(&self.db,"SELECT * FROM sync_receipts WHERE generation=? AND operation_id=? AND kind=? AND request_hash=? AND expires_at>?",vec![js(self.generation()),js(&op),js(kind),js(&request_hash),num(now())]).await?;
        let (authority, h) = if let Some(row) = receipt_row {
            self.limit("credential-account", now() / 60, 12).await?;
            let raw = basic_parts(&auth_header(req, "Basic ")?);
            let (supplied_vault, key) = raw.split_once(':').ok_or_else(unauth)?;
            let hash = key_hash(key, false).await?;
            if supplied_vault != vault || !eq(&hash, string(&row, "retired_hash")?) {
                return Err(unauth());
            }
            ("receipt", hash)
        } else {
            (kind, self.basic(req, kind).await?)
        };
        let password = key_hash(string(&v, "password_credential")?, false).await?;
        let mut commands = vec![gate(
            &self.db,
            authority,
            &h,
            self.generation(),
            &op,
            &request_hash,
        )?];
        if authority != "receipt" {
            commands.push(stmt(&self.db,"INSERT INTO sync_credential_commands(generation,operation_id,request_hash,kind,expected_generation,expected_header_revision,header,password_hash,retired_hash,now) VALUES(?,?,?,?,?,?,?,?,?,?)",vec![js(self.generation()),js(&op),js(&request_hash),js(kind),num(expected),num(revision),js(&v["header"].to_string()),js(&password),js(&h),num(now())])?)
        }
        commands.push(stmt(
            &self.db,
            "SELECT status,result FROM sync_receipts WHERE generation=? AND operation_id=?",
            vec![js(self.generation()), js(&op)],
        )?);
        let r = batch(&self.db, commands).await?;
        receipt(r.last().ok_or(Failure(503, "unavailable"))?)
    }
}
fn receipt(r: &D1Result) -> ApiResult<(Payload, u16)> {
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields)]
    struct StoredReceipt {
        status: u16,
        #[serde(with = "worker::d1::serde_wasm_bindgen::preserve")]
        result: JsValue,
    }
    let row = r
        .results::<StoredReceipt>()?
        .into_iter()
        .next()
        .ok_or(Failure(503, "unavailable"))?;
    // Results are JSON generated by our SQL triggers, not caller-provided text.
    Ok((Payload::Native(row.result), row.status))
}
async fn dispatch(req: &Request, env: &Env) -> ApiResult<(Payload, u16)> {
    if req.path() == "/health" {
        if req.method() != Method::Get {
            return Err(Failure(405, "method_not_allowed"));
        }
        let db = env.d1("NULL_DB")?;
        admit(&db, req).await?;
        let ready = db
            .prepare("SELECT value FROM foundation_health WHERE id=1")
            .first::<String>(Some("value"))
            .await?
            .as_deref()
            == Some("NULL foundation");
        return Ok(if ready {
            (json!({"status":"ok","database":"ready"}).into(), 200)
        } else {
            (json!({"status":"unavailable"}).into(), 503)
        });
    }
    let url = req.url()?;
    let configured = env.var("PUBLIC_ORIGIN")?.to_string();
    let parsed = Url::parse(&configured).map_err(|_| Failure(503, "unavailable"))?;
    let origin = url.origin().ascii_serialization();
    let loopback = env
        .var("ALLOW_LOOPBACK")
        .is_ok_and(|v| v.to_string() == "true")
        && ["127.0.0.1", "localhost", "[::1]"].contains(&url.host_str().unwrap_or(""));
    if origin != configured
        || configured != parsed.origin().ascii_serialization()
        || (url.scheme() != "https" && !loopback)
    {
        return Err(Failure(403, "untrusted_origin"));
    }
    if req
        .headers()
        .get("Origin")?
        .is_some_and(|o| o != configured)
    {
        return Err(Failure(403, "untrusted_origin"));
    }
    let db = env.d1("NULL_DB")?;
    admit(&db, req).await?;
    // Read configuration together to reduce per-request binding overhead and
    // avoid mixing generations if an administrator restores the database.
    let snapshot = batch(
        &db,
        vec![
            db.prepare("SELECT generation,setup_hash,setup_expires FROM sync_state WHERE id=1"),
            db.prepare("SELECT * FROM sync_accounts WHERE id=1"),
        ],
    )
    .await?;
    let state = results(&snapshot[0])?
        .into_iter()
        .next()
        .ok_or(Failure(503, "unavailable"))?;
    let account = results(&snapshot[1])?.into_iter().next();
    let service = Service { db, state, account };
    let path = req.path();
    let method = req.method();
    match (method, path.as_str()) {
        (Method::Post, "/v1/register") => service.register(req).await,
        (Method::Post, "/v1/sessions") => service.login(req).await,
        (Method::Get, "/v1/devices") => service.devices(req, None).await,
        (Method::Delete, p) if p.starts_with("/v1/devices/") => {
            service.devices(req, Some(&p[12..])).await
        }
        (Method::Post, "/v1/mutations") => service.mutate(req).await,
        (Method::Post, "/v1/mutations/commit") => service.commit_upload(req).await,
        (Method::Delete, p) if p.starts_with("/v1/uploads/") => {
            service.discard_upload(req, &p[12..]).await
        }
        (Method::Put, p) if p.starts_with("/v1/uploads/") => service.stage(req, &p[12..]).await,
        (Method::Get, p) if p.starts_with("/v1/changes/") => {
            service.download_chunk(req, &p[12..]).await
        }
        (Method::Get, "/v1/changes") => service.changes(req).await,
        (Method::Post, "/v1/credentials/password") => service.credentials(req, "password").await,
        (Method::Post, "/v1/credentials/recovery") => service.credentials(req, "recovery").await,
        (Method::Get, p)
            if p.len() >= 20 && p.starts_with("/v1/accounts/") && p.ends_with("/config") =>
        {
            let vault = &p[13..p.len() - 7];
            let a = service.account()?;
            if !opaque(vault) || a["vault_id"] != vault {
                return Err(unauth());
            }
            Ok((
                json!({"version":1,"generation":service.generation(),"credential_generation":a["credential_generation"],"header_revision":a["header_revision"],"transport":{"mode":"free-chunks-v1","direct_ciphertext_bytes":12288,"chunk_characters":16384,"maximum_ciphertext_bytes":1048592,"page_bytes":32768},"header":serde_json::from_str::<Value>(string(a,"header")?).map_err(|_|Failure(503,"unavailable"))?}).into(),
                200,
            ))
        }
        (_, p)
            if [
                "/v1/register",
                "/v1/sessions",
                "/v1/devices",
                "/v1/mutations",
                "/v1/mutations/commit",
                "/v1/changes",
                "/v1/credentials/password",
                "/v1/credentials/recovery",
            ]
            .contains(&p) =>
        {
            Err(Failure(405, "method_not_allowed"))
        }
        _ => Err(Failure(404, "not_found")),
    }
}
#[event(fetch)]
pub async fn main(req: Request, env: Env, _ctx: Context) -> Result<Response> {
    let mut result = match dispatch(&req, &env).await {
        Ok((value, status)) => response(value, status)?,
        Err(Failure(status, message)) => response(
            if req.path() == "/health" && status == 503 {
                json!({"status":"unavailable"})
            } else {
                json!({"error":message})
            }
            .into(),
            status,
        )?,
    };
    if req.path() == "/health" && result.status_code() == 405 {
        result.headers_mut().set("Allow", "GET")?
    }
    if result.status_code() == 401 {
        result.headers_mut().set(
            "WWW-Authenticate",
            if req.path() == "/v1/credentials/recovery" {
                "Basic realm=\"NULL recovery\", charset=\"UTF-8\""
            } else if ["/v1/sessions", "/v1/credentials/password"].contains(&req.path().as_str()) {
                "Basic realm=\"NULL password\", charset=\"UTF-8\""
            } else {
                "Bearer realm=\"NULL\""
            },
        )?
    }
    Ok(result)
}
