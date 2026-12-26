-- Free-only transport: all Worker payloads/pages stay small; D1 assembles
-- large ciphertext after verifying an immutable manifest of bounded parts.
ALTER TABLE sync_records ADD COLUMN sequence INTEGER NOT NULL DEFAULT 0;
CREATE INDEX sync_changes_record_sequence ON sync_changes(id,sequence);
UPDATE sync_records SET sequence=coalesce((SELECT max(sequence) FROM sync_changes WHERE sync_changes.id=sync_records.id),0);
UPDATE sync_changes SET size=CASE WHEN length(json_extract(record,'$.ciphertext'))<=16384 THEN length(record)+384 ELSE length(json_remove(record,'$.ciphertext'))+384 END;
DROP TRIGGER sync_mutate;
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
  json_object('version',1,'status','conflict','operation_id',NEW.operation_id,'current',json((SELECT json_object('record',json(CASE WHEN length(json_extract(record,'$.ciphertext'))<=16384 THEN record ELSE json_remove(record,'$.ciphertext') END),'revision',revision,'sequence',sequence,'ciphertext_parts',CASE WHEN length(json_extract(record,'$.ciphertext'))<=16384 THEN 0 ELSE (length(json_extract(record,'$.ciphertext'))+16383)/16384 END,'ciphertext_chars',length(json_extract(record,'$.ciphertext')),'deleted',json(CASE deleted WHEN 1 THEN 'true' ELSE 'false' END)) FROM sync_records WHERE id=NEW.id)))
 WHERE NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id);
 -- A command's receipt is processed once. A temporary status marks an already
 -- finalized accepted receipt, preventing duplicate history on a network retry.
 INSERT INTO sync_changes(id,revision,deleted,record,size)
 SELECT NEW.id,NEW.base_revision+1,NEW.deleted,NEW.record,CASE WHEN length(json_extract(NEW.record,'$.ciphertext'))<=16384 THEN length(NEW.record)+384 ELSE length(json_remove(NEW.record,'$.ciphertext'))+384 END
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict');
 INSERT INTO sync_records(id,type,revision,deleted,record,sequence)
 SELECT NEW.id,NEW.type,NEW.base_revision+1,NEW.deleted,NEW.record,(SELECT max(sequence) FROM sync_changes)
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict')
 ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,deleted=excluded.deleted,record=excluded.record,sequence=excluded.sequence;
 UPDATE sync_state SET payload_bytes=payload_bytes+3*max(length(NEW.record),coalesce((SELECT length(record) FROM sync_records WHERE id=NEW.id),0))+8192
 WHERE EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND accounted=0);
 UPDATE sync_receipts SET accounted=1 WHERE generation=NEW.generation AND operation_id=NEW.operation_id;
 UPDATE sync_receipts SET result=json_object('version',1,'status','accepted','operation_id',NEW.operation_id,'id',NEW.id,'revision',NEW.base_revision+1,'sequence',(SELECT max(sequence) FROM sync_changes),'deleted',json(CASE NEW.deleted WHEN 1 THEN 'true' ELSE 'false' END))
 WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND status=200 AND json_extract(result,'$.status')='conflict';
 DELETE FROM sync_commands;
END;

CREATE TABLE sync_uploads (
 generation TEXT NOT NULL,id TEXT NOT NULL,parts INTEGER NOT NULL CHECK(parts BETWEEN 1 AND 86),
 expires_at INTEGER NOT NULL,PRIMARY KEY(generation,id)
);
CREATE INDEX sync_uploads_expiry ON sync_uploads(expires_at);
CREATE TABLE sync_upload_parts (
 generation TEXT NOT NULL,upload_id TEXT NOT NULL,part INTEGER NOT NULL CHECK(part BETWEEN 0 AND 85),
 hash TEXT NOT NULL,chunk TEXT NOT NULL,decoded_bytes INTEGER NOT NULL,
 PRIMARY KEY(generation,upload_id,part),
 FOREIGN KEY(generation,upload_id) REFERENCES sync_uploads(generation,id) ON DELETE CASCADE
);
DROP TRIGGER sync_generation_change;
CREATE TRIGGER sync_generation_change AFTER UPDATE OF generation ON sync_state WHEN OLD.generation<>NEW.generation BEGIN
 DELETE FROM sync_sessions;DELETE FROM sync_receipts;DELETE FROM sync_uploads;
 UPDATE sync_state SET receipt_count=0 WHERE id=1;
END;
CREATE TABLE sync_stage_commands (
 generation TEXT NOT NULL,id TEXT NOT NULL,parts INTEGER NOT NULL,part INTEGER NOT NULL,
 hash TEXT NOT NULL,chunk TEXT NOT NULL,decoded_bytes INTEGER NOT NULL,now INTEGER NOT NULL
);
CREATE TRIGGER sync_stage AFTER INSERT ON sync_stage_commands BEGIN
 DELETE FROM sync_uploads WHERE expires_at<=NEW.now;
 SELECT CASE WHEN EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.id)
  OR EXISTS(SELECT 1 FROM sync_uploads WHERE generation=NEW.generation AND id=NEW.id AND parts<>NEW.parts)
  OR EXISTS(SELECT 1 FROM sync_upload_parts WHERE generation=NEW.generation AND upload_id=NEW.id AND part=NEW.part AND hash<>NEW.hash)
  THEN RAISE(ABORT,'operation_reuse') END;
 SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM sync_uploads WHERE generation=NEW.generation AND id=NEW.id)
  AND (SELECT count(*) FROM sync_uploads)>=4 THEN RAISE(ABORT,'upload_limit') END;
 INSERT INTO sync_uploads(generation,id,parts,expires_at) VALUES(NEW.generation,NEW.id,NEW.parts,NEW.now+86400) ON CONFLICT DO NOTHING;
 INSERT INTO sync_upload_parts(generation,upload_id,part,hash,chunk,decoded_bytes)
 VALUES(NEW.generation,NEW.id,NEW.part,NEW.hash,NEW.chunk,NEW.decoded_bytes) ON CONFLICT DO NOTHING;
 DELETE FROM sync_stage_commands;
END;
CREATE TABLE sync_commit_commands (
 generation TEXT NOT NULL,operation_id TEXT NOT NULL,request_hash TEXT NOT NULL,
 id TEXT NOT NULL,type TEXT NOT NULL,base_revision INTEGER NOT NULL,deleted INTEGER NOT NULL,
 record TEXT NOT NULL,hashes TEXT NOT NULL,now INTEGER NOT NULL
);
CREATE TRIGGER sync_commit AFTER INSERT ON sync_commit_commands BEGIN
 SELECT CASE WHEN EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id AND (request_hash<>NEW.request_hash OR kind<>'mutation')) THEN RAISE(ABORT,'operation_reuse') END;
 SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id) AND NOT (
  EXISTS(SELECT 1 FROM sync_uploads WHERE generation=NEW.generation AND id=NEW.operation_id AND expires_at>NEW.now AND parts=json_array_length(NEW.hashes))
  AND (SELECT count(*) FROM sync_upload_parts WHERE generation=NEW.generation AND upload_id=NEW.operation_id)=json_array_length(NEW.hashes)
  AND (SELECT coalesce(sum(decoded_bytes),0) FROM sync_upload_parts WHERE generation=NEW.generation AND upload_id=NEW.operation_id) BETWEEN 16 AND 1048592
  AND NOT EXISTS(SELECT 1 FROM sync_upload_parts WHERE generation=NEW.generation AND upload_id=NEW.operation_id AND hash<>json_extract(NEW.hashes,'$['||part||']'))
 ) THEN RAISE(ABORT,'upload_incomplete') END;
 INSERT INTO sync_commands(generation,operation_id,request_hash,id,type,base_revision,deleted,record)
 SELECT NEW.generation,NEW.operation_id,NEW.request_hash,NEW.id,NEW.type,NEW.base_revision,NEW.deleted,
  json_set(NEW.record,'$.ciphertext',(SELECT group_concat(chunk,'') FROM (SELECT chunk FROM sync_upload_parts WHERE generation=NEW.generation AND upload_id=NEW.operation_id ORDER BY part)))
 WHERE NOT EXISTS(SELECT 1 FROM sync_receipts WHERE generation=NEW.generation AND operation_id=NEW.operation_id);
 DELETE FROM sync_uploads WHERE generation=NEW.generation AND id=NEW.operation_id;
 DELETE FROM sync_commit_commands;
END;

-- Transport migration invalidates receipts produced by the old unbounded
-- response format. Preserve encrypted records/history, require reconciliation.
UPDATE sync_state SET generation=lower(hex(randomblob(16))) WHERE id=1;
