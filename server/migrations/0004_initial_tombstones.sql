-- An absent ID may start as a tombstone during full reconciliation.
-- Existing tombstones remain immutable; no resurrection is permitted.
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
  CASE WHEN (NEW.base_revision=0 AND NOT EXISTS(SELECT 1 FROM sync_records WHERE id=NEW.id)) OR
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
