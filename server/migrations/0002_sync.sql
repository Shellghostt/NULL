-- Every API write uses a D1 atomic batch. Gates recheck authority inside that
-- transaction; the Rust precheck supplies runtime constant-time verification.
CREATE TABLE sync_state (
 id INTEGER PRIMARY KEY CHECK(id=1), generation TEXT NOT NULL,
 setup_hash TEXT, setup_expires INTEGER NOT NULL DEFAULT 0,
 payload_bytes INTEGER NOT NULL DEFAULT 0 CHECK(payload_bytes>=0),
 record_count INTEGER NOT NULL DEFAULT 0, change_count INTEGER NOT NULL DEFAULT 0,
 receipt_count INTEGER NOT NULL DEFAULT 0
);
INSERT INTO sync_state(id,generation) VALUES(1,lower(hex(randomblob(16))));
CREATE TABLE sync_accounts (
 id INTEGER PRIMARY KEY CHECK(id=1), vault_id TEXT NOT NULL UNIQUE,
 header TEXT NOT NULL, password_hash TEXT NOT NULL, recovery_hash TEXT NOT NULL,
 credential_generation INTEGER NOT NULL DEFAULT 1, header_revision INTEGER NOT NULL DEFAULT 1
);
CREATE TABLE sync_sessions (
 token_hash TEXT PRIMARY KEY, device_id TEXT NOT NULL UNIQUE, device_name TEXT NOT NULL,
 credential_generation INTEGER NOT NULL, server_generation TEXT NOT NULL,
 created_at INTEGER NOT NULL, expires_at INTEGER NOT NULL, revoked INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX sync_sessions_expiry ON sync_sessions(expires_at);
CREATE TABLE sync_limits(scope TEXT NOT NULL,bucket INTEGER NOT NULL,used INTEGER NOT NULL,PRIMARY KEY(scope,bucket));
CREATE INDEX sync_limits_bucket ON sync_limits(bucket);
CREATE TABLE sync_records (
 id TEXT PRIMARY KEY, type TEXT NOT NULL, revision INTEGER NOT NULL,
 deleted INTEGER NOT NULL CHECK(deleted IN(0,1)), record TEXT NOT NULL
);
CREATE TABLE sync_changes (
 sequence INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL,
 revision INTEGER NOT NULL, deleted INTEGER NOT NULL, record TEXT NOT NULL, size INTEGER NOT NULL
);
CREATE TABLE sync_receipts (
 generation TEXT NOT NULL, operation_id TEXT NOT NULL, kind TEXT NOT NULL,
 request_hash TEXT NOT NULL, status INTEGER NOT NULL, result TEXT NOT NULL,
 retired_hash TEXT, expires_at INTEGER NOT NULL DEFAULT 0,
 accounted INTEGER NOT NULL DEFAULT 0,
 PRIMARY KEY(generation,operation_id)
);
CREATE TRIGGER sync_count_records AFTER INSERT ON sync_records BEGIN UPDATE sync_state SET record_count=record_count+1 WHERE id=1; END;
CREATE TRIGGER sync_count_changes AFTER INSERT ON sync_changes BEGIN UPDATE sync_state SET change_count=change_count+1 WHERE id=1; END;
CREATE TRIGGER sync_count_receipts AFTER INSERT ON sync_receipts BEGIN UPDATE sync_state SET receipt_count=receipt_count+1 WHERE id=1; END;
CREATE TABLE sync_gate(kind TEXT NOT NULL,hash TEXT NOT NULL,generation TEXT NOT NULL,now INTEGER NOT NULL,operation_id TEXT,request_hash TEXT);
CREATE TRIGGER sync_gate_check BEFORE INSERT ON sync_gate BEGIN
 SELECT CASE WHEN NEW.generation<>(SELECT generation FROM sync_state WHERE id=1) THEN RAISE(ABORT,'generation') END;
 SELECT CASE WHEN NOT (
  (NEW.kind='session' AND EXISTS(SELECT 1 FROM sync_sessions s,sync_accounts a WHERE s.token_hash=NEW.hash AND s.revoked=0 AND s.expires_at>NEW.now AND s.server_generation=NEW.generation AND s.credential_generation=a.credential_generation)) OR
  (NEW.kind='password' AND EXISTS(SELECT 1 FROM sync_accounts WHERE password_hash=NEW.hash)) OR
  (NEW.kind='recovery' AND EXISTS(SELECT 1 FROM sync_accounts WHERE recovery_hash=NEW.hash)) OR
  (NEW.kind='setup' AND EXISTS(SELECT 1 FROM sync_state WHERE setup_hash=NEW.hash AND setup_expires>NEW.now) AND NOT EXISTS(SELECT 1 FROM sync_accounts)) OR
  (NEW.kind='receipt' AND EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND request_hash=NEW.request_hash AND retired_hash=NEW.hash AND expires_at>NEW.now))
 ) THEN RAISE(ABORT,'unauthorized') END;
END;
CREATE TRIGGER sync_gate_clear AFTER INSERT ON sync_gate BEGIN DELETE FROM sync_gate; END;
CREATE TRIGGER sync_generation_change AFTER UPDATE OF generation ON sync_state WHEN OLD.generation<>NEW.generation BEGIN
 DELETE FROM sync_sessions;
 DELETE FROM sync_receipts;
 UPDATE sync_state SET receipt_count=0 WHERE id=1;
END;

-- Commands are transient, including failed proposals. Receipts retain only the
-- accepted result or original conflict snapshot, never a second proposal copy.
CREATE TABLE sync_commands (
 generation TEXT NOT NULL, operation_id TEXT NOT NULL, request_hash TEXT NOT NULL,
 id TEXT NOT NULL, type TEXT NOT NULL, base_revision INTEGER NOT NULL,
 deleted INTEGER NOT NULL, record TEXT NOT NULL
);
CREATE TRIGGER sync_mutate AFTER INSERT ON sync_commands BEGIN
 SELECT CASE WHEN EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND (request_hash<>NEW.request_hash OR kind<>'mutation')) THEN RAISE(ABORT,'operation_reuse') END;
 SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id) AND
  ((SELECT receipt_count FROM sync_state WHERE id=1)>=20000 OR (SELECT change_count FROM sync_state WHERE id=1)>=20000 OR
   (NOT EXISTS(SELECT 1 FROM sync_records WHERE id=NEW.id) AND (SELECT record_count FROM sync_state WHERE id=1)>=10000) OR
   (SELECT payload_bytes FROM sync_state WHERE id=1)+3*max(length(NEW.record),coalesce((SELECT length(record) FROM sync_records WHERE id=NEW.id),0))+8192>67108864)
  THEN RAISE(ABORT,'storage_full') END;
 INSERT INTO sync_receipts(generation,operation_id,kind,request_hash,status,result)
 SELECT NEW.generation,NEW.operation_id,'mutation',NEW.request_hash,
  CASE WHEN (NEW.base_revision=0 AND NEW.deleted=0 AND NOT EXISTS(SELECT 1 FROM sync_records WHERE id=NEW.id)) OR
    EXISTS(SELECT 1 FROM sync_records WHERE id=NEW.id AND revision=NEW.base_revision AND deleted=0 AND type=NEW.type) THEN 200 ELSE 409 END,
  json_object('version',1,'status','conflict','operation_id',NEW.operation_id,'current',json((SELECT json_object('record',json(record),'revision',revision,'deleted',json(CASE deleted WHEN 1 THEN 'true' ELSE 'false' END)) FROM sync_records WHERE id=NEW.id)))
 WHERE NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id);
 -- A command's receipt is processed once. A temporary status marks an already
 -- finalized accepted receipt, preventing duplicate history on a network retry.
 INSERT INTO sync_changes(id,revision,deleted,record,size)
 SELECT NEW.id,NEW.base_revision+1,NEW.deleted,NEW.record,length(NEW.record)+256
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict');
 INSERT INTO sync_records(id,type,revision,deleted,record)
 SELECT NEW.id,NEW.type,NEW.base_revision+1,NEW.deleted,NEW.record
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict')
 ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,deleted=excluded.deleted,record=excluded.record;
 UPDATE sync_state SET payload_bytes=payload_bytes+3*max(length(NEW.record),coalesce((SELECT length(record) FROM sync_records WHERE id=NEW.id),0))+8192
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND accounted=0);
 UPDATE sync_receipts SET accounted=1 WHERE generation=NEW.generation AND operation_id=NEW.operation_id;
 UPDATE sync_receipts SET result=json_object('version',1,'status','accepted','operation_id',NEW.operation_id,'id',NEW.id,'revision',NEW.base_revision+1,'sequence',(SELECT max(sequence) FROM sync_changes),'deleted',json(CASE NEW.deleted WHEN 1 THEN 'true' ELSE 'false' END))
 WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict';
 DELETE FROM sync_commands;
END;

CREATE TABLE sync_credential_commands (
 generation TEXT NOT NULL,operation_id TEXT NOT NULL,request_hash TEXT NOT NULL,kind TEXT NOT NULL,
 expected_generation INTEGER NOT NULL,expected_header_revision INTEGER NOT NULL,
 header TEXT NOT NULL,password_hash TEXT NOT NULL,retired_hash TEXT NOT NULL,now INTEGER NOT NULL
);
CREATE TRIGGER sync_credentials AFTER INSERT ON sync_credential_commands BEGIN
 SELECT CASE WHEN EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND (request_hash<>NEW.request_hash OR kind<>NEW.kind)) THEN RAISE(ABORT,'operation_reuse') END;
 SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id) AND ((SELECT receipt_count FROM sync_state WHERE id=1)>=20000 OR (SELECT payload_bytes FROM sync_state WHERE id=1)+32768>67108864) THEN RAISE(ABORT,'storage_full') END;
 INSERT INTO sync_receipts(generation,operation_id,kind,request_hash,status,result,retired_hash,expires_at)
 SELECT NEW.generation,NEW.operation_id,NEW.kind,NEW.request_hash,
  CASE WHEN credential_generation=NEW.expected_generation AND header_revision=NEW.expected_header_revision AND json_extract(header,'$.recovery')=json_extract(NEW.header,'$.recovery') THEN 200 ELSE 409 END,
  json_object('version',1,'status','pending'),NEW.retired_hash,NEW.now+86400
 FROM sync_accounts WHERE NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id);
 UPDATE sync_accounts SET header=NEW.header,password_hash=NEW.password_hash,credential_generation=credential_generation+1,header_revision=header_revision+1
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='pending');
 DELETE FROM sync_sessions WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='pending');
 UPDATE sync_state SET payload_bytes=payload_bytes+32768 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND json_extract(result,'$.status')='pending');
 UPDATE sync_receipts SET result=CASE status WHEN 200 THEN json_object('version',1,'status','accepted','applied_generation',(SELECT credential_generation FROM sync_accounts),'header_revision',(SELECT header_revision FROM sync_accounts)) ELSE json_object('version',1,'status','conflict') END
 WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND json_extract(result,'$.status')='pending';
 DELETE FROM sync_credential_commands;
END;
