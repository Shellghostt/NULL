// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_vault_database.dart';

// ignore_for_file: type=lint
class $LocalVaultHeadersTable extends LocalVaultHeaders
    with TableInfo<$LocalVaultHeadersTable, LocalVaultHeader> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalVaultHeadersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _headerMeta = const VerificationMeta('header');
  @override
  late final GeneratedColumn<String> header = GeneratedColumn<String>(
    'header',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _generationMeta = const VerificationMeta(
    'generation',
  );
  @override
  late final GeneratedColumn<int> generation = GeneratedColumn<int>(
    'generation',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, header, generation];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_vault_headers';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalVaultHeader> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('header')) {
      context.handle(
        _headerMeta,
        header.isAcceptableOrUnknown(data['header']!, _headerMeta),
      );
    } else if (isInserting) {
      context.missing(_headerMeta);
    }
    if (data.containsKey('generation')) {
      context.handle(
        _generationMeta,
        generation.isAcceptableOrUnknown(data['generation']!, _generationMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalVaultHeader map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalVaultHeader(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      header: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}header'],
      )!,
      generation: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}generation'],
      )!,
    );
  }

  @override
  $LocalVaultHeadersTable createAlias(String alias) {
    return $LocalVaultHeadersTable(attachedDatabase, alias);
  }
}

class LocalVaultHeader extends DataClass
    implements Insertable<LocalVaultHeader> {
  final int id;
  final String header;
  final int generation;
  const LocalVaultHeader({
    required this.id,
    required this.header,
    required this.generation,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['header'] = Variable<String>(header);
    map['generation'] = Variable<int>(generation);
    return map;
  }

  LocalVaultHeadersCompanion toCompanion(bool nullToAbsent) {
    return LocalVaultHeadersCompanion(
      id: Value(id),
      header: Value(header),
      generation: Value(generation),
    );
  }

  factory LocalVaultHeader.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalVaultHeader(
      id: serializer.fromJson<int>(json['id']),
      header: serializer.fromJson<String>(json['header']),
      generation: serializer.fromJson<int>(json['generation']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'header': serializer.toJson<String>(header),
      'generation': serializer.toJson<int>(generation),
    };
  }

  LocalVaultHeader copyWith({int? id, String? header, int? generation}) =>
      LocalVaultHeader(
        id: id ?? this.id,
        header: header ?? this.header,
        generation: generation ?? this.generation,
      );
  LocalVaultHeader copyWithCompanion(LocalVaultHeadersCompanion data) {
    return LocalVaultHeader(
      id: data.id.present ? data.id.value : this.id,
      header: data.header.present ? data.header.value : this.header,
      generation: data.generation.present
          ? data.generation.value
          : this.generation,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultHeader(')
          ..write('id: $id, ')
          ..write('header: $header, ')
          ..write('generation: $generation')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, header, generation);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalVaultHeader &&
          other.id == this.id &&
          other.header == this.header &&
          other.generation == this.generation);
}

class LocalVaultHeadersCompanion extends UpdateCompanion<LocalVaultHeader> {
  final Value<int> id;
  final Value<String> header;
  final Value<int> generation;
  const LocalVaultHeadersCompanion({
    this.id = const Value.absent(),
    this.header = const Value.absent(),
    this.generation = const Value.absent(),
  });
  LocalVaultHeadersCompanion.insert({
    this.id = const Value.absent(),
    required String header,
    this.generation = const Value.absent(),
  }) : header = Value(header);
  static Insertable<LocalVaultHeader> custom({
    Expression<int>? id,
    Expression<String>? header,
    Expression<int>? generation,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (header != null) 'header': header,
      if (generation != null) 'generation': generation,
    });
  }

  LocalVaultHeadersCompanion copyWith({
    Value<int>? id,
    Value<String>? header,
    Value<int>? generation,
  }) {
    return LocalVaultHeadersCompanion(
      id: id ?? this.id,
      header: header ?? this.header,
      generation: generation ?? this.generation,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (header.present) {
      map['header'] = Variable<String>(header.value);
    }
    if (generation.present) {
      map['generation'] = Variable<int>(generation.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultHeadersCompanion(')
          ..write('id: $id, ')
          ..write('header: $header, ')
          ..write('generation: $generation')
          ..write(')'))
        .toString();
  }
}

class $LocalVaultRecordsTable extends LocalVaultRecords
    with TableInfo<$LocalVaultRecordsTable, LocalVaultRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalVaultRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _envelopeMeta = const VerificationMeta(
    'envelope',
  );
  @override
  late final GeneratedColumn<String> envelope = GeneratedColumn<String>(
    'envelope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, envelope, revision, deleted];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_vault_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalVaultRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('envelope')) {
      context.handle(
        _envelopeMeta,
        envelope.isAcceptableOrUnknown(data['envelope']!, _envelopeMeta),
      );
    } else if (isInserting) {
      context.missing(_envelopeMeta);
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalVaultRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalVaultRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      envelope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}envelope'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
    );
  }

  @override
  $LocalVaultRecordsTable createAlias(String alias) {
    return $LocalVaultRecordsTable(attachedDatabase, alias);
  }
}

class LocalVaultRecord extends DataClass
    implements Insertable<LocalVaultRecord> {
  final String id;
  final String envelope;
  final int revision;
  final bool deleted;
  const LocalVaultRecord({
    required this.id,
    required this.envelope,
    required this.revision,
    required this.deleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['envelope'] = Variable<String>(envelope);
    map['revision'] = Variable<int>(revision);
    map['deleted'] = Variable<bool>(deleted);
    return map;
  }

  LocalVaultRecordsCompanion toCompanion(bool nullToAbsent) {
    return LocalVaultRecordsCompanion(
      id: Value(id),
      envelope: Value(envelope),
      revision: Value(revision),
      deleted: Value(deleted),
    );
  }

  factory LocalVaultRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalVaultRecord(
      id: serializer.fromJson<String>(json['id']),
      envelope: serializer.fromJson<String>(json['envelope']),
      revision: serializer.fromJson<int>(json['revision']),
      deleted: serializer.fromJson<bool>(json['deleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'envelope': serializer.toJson<String>(envelope),
      'revision': serializer.toJson<int>(revision),
      'deleted': serializer.toJson<bool>(deleted),
    };
  }

  LocalVaultRecord copyWith({
    String? id,
    String? envelope,
    int? revision,
    bool? deleted,
  }) => LocalVaultRecord(
    id: id ?? this.id,
    envelope: envelope ?? this.envelope,
    revision: revision ?? this.revision,
    deleted: deleted ?? this.deleted,
  );
  LocalVaultRecord copyWithCompanion(LocalVaultRecordsCompanion data) {
    return LocalVaultRecord(
      id: data.id.present ? data.id.value : this.id,
      envelope: data.envelope.present ? data.envelope.value : this.envelope,
      revision: data.revision.present ? data.revision.value : this.revision,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultRecord(')
          ..write('id: $id, ')
          ..write('envelope: $envelope, ')
          ..write('revision: $revision, ')
          ..write('deleted: $deleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, envelope, revision, deleted);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalVaultRecord &&
          other.id == this.id &&
          other.envelope == this.envelope &&
          other.revision == this.revision &&
          other.deleted == this.deleted);
}

class LocalVaultRecordsCompanion extends UpdateCompanion<LocalVaultRecord> {
  final Value<String> id;
  final Value<String> envelope;
  final Value<int> revision;
  final Value<bool> deleted;
  final Value<int> rowid;
  const LocalVaultRecordsCompanion({
    this.id = const Value.absent(),
    this.envelope = const Value.absent(),
    this.revision = const Value.absent(),
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalVaultRecordsCompanion.insert({
    required String id,
    required String envelope,
    required int revision,
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       envelope = Value(envelope),
       revision = Value(revision);
  static Insertable<LocalVaultRecord> custom({
    Expression<String>? id,
    Expression<String>? envelope,
    Expression<int>? revision,
    Expression<bool>? deleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (envelope != null) 'envelope': envelope,
      if (revision != null) 'revision': revision,
      if (deleted != null) 'deleted': deleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalVaultRecordsCompanion copyWith({
    Value<String>? id,
    Value<String>? envelope,
    Value<int>? revision,
    Value<bool>? deleted,
    Value<int>? rowid,
  }) {
    return LocalVaultRecordsCompanion(
      id: id ?? this.id,
      envelope: envelope ?? this.envelope,
      revision: revision ?? this.revision,
      deleted: deleted ?? this.deleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (envelope.present) {
      map['envelope'] = Variable<String>(envelope.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultRecordsCompanion(')
          ..write('id: $id, ')
          ..write('envelope: $envelope, ')
          ..write('revision: $revision, ')
          ..write('deleted: $deleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalVaultOutboxTable extends LocalVaultOutbox
    with TableInfo<$LocalVaultOutboxTable, LocalVaultOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalVaultOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  @override
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordIdMeta = const VerificationMeta(
    'recordId',
  );
  @override
  late final GeneratedColumn<String> recordId = GeneratedColumn<String>(
    'record_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _envelopeMeta = const VerificationMeta(
    'envelope',
  );
  @override
  late final GeneratedColumn<String> envelope = GeneratedColumn<String>(
    'envelope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    operationId,
    recordId,
    envelope,
    revision,
    deleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_vault_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalVaultOutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('record_id')) {
      context.handle(
        _recordIdMeta,
        recordId.isAcceptableOrUnknown(data['record_id']!, _recordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIdMeta);
    }
    if (data.containsKey('envelope')) {
      context.handle(
        _envelopeMeta,
        envelope.isAcceptableOrUnknown(data['envelope']!, _envelopeMeta),
      );
    } else if (isInserting) {
      context.missing(_envelopeMeta);
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    } else if (isInserting) {
      context.missing(_deletedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {operationId};
  @override
  LocalVaultOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalVaultOutboxData(
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      recordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_id'],
      )!,
      envelope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}envelope'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
    );
  }

  @override
  $LocalVaultOutboxTable createAlias(String alias) {
    return $LocalVaultOutboxTable(attachedDatabase, alias);
  }
}

class LocalVaultOutboxData extends DataClass
    implements Insertable<LocalVaultOutboxData> {
  final String operationId;
  final String recordId;
  final String envelope;
  final int revision;
  final bool deleted;
  const LocalVaultOutboxData({
    required this.operationId,
    required this.recordId,
    required this.envelope,
    required this.revision,
    required this.deleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['operation_id'] = Variable<String>(operationId);
    map['record_id'] = Variable<String>(recordId);
    map['envelope'] = Variable<String>(envelope);
    map['revision'] = Variable<int>(revision);
    map['deleted'] = Variable<bool>(deleted);
    return map;
  }

  LocalVaultOutboxCompanion toCompanion(bool nullToAbsent) {
    return LocalVaultOutboxCompanion(
      operationId: Value(operationId),
      recordId: Value(recordId),
      envelope: Value(envelope),
      revision: Value(revision),
      deleted: Value(deleted),
    );
  }

  factory LocalVaultOutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalVaultOutboxData(
      operationId: serializer.fromJson<String>(json['operationId']),
      recordId: serializer.fromJson<String>(json['recordId']),
      envelope: serializer.fromJson<String>(json['envelope']),
      revision: serializer.fromJson<int>(json['revision']),
      deleted: serializer.fromJson<bool>(json['deleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'operationId': serializer.toJson<String>(operationId),
      'recordId': serializer.toJson<String>(recordId),
      'envelope': serializer.toJson<String>(envelope),
      'revision': serializer.toJson<int>(revision),
      'deleted': serializer.toJson<bool>(deleted),
    };
  }

  LocalVaultOutboxData copyWith({
    String? operationId,
    String? recordId,
    String? envelope,
    int? revision,
    bool? deleted,
  }) => LocalVaultOutboxData(
    operationId: operationId ?? this.operationId,
    recordId: recordId ?? this.recordId,
    envelope: envelope ?? this.envelope,
    revision: revision ?? this.revision,
    deleted: deleted ?? this.deleted,
  );
  LocalVaultOutboxData copyWithCompanion(LocalVaultOutboxCompanion data) {
    return LocalVaultOutboxData(
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      recordId: data.recordId.present ? data.recordId.value : this.recordId,
      envelope: data.envelope.present ? data.envelope.value : this.envelope,
      revision: data.revision.present ? data.revision.value : this.revision,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultOutboxData(')
          ..write('operationId: $operationId, ')
          ..write('recordId: $recordId, ')
          ..write('envelope: $envelope, ')
          ..write('revision: $revision, ')
          ..write('deleted: $deleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(operationId, recordId, envelope, revision, deleted);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalVaultOutboxData &&
          other.operationId == this.operationId &&
          other.recordId == this.recordId &&
          other.envelope == this.envelope &&
          other.revision == this.revision &&
          other.deleted == this.deleted);
}

class LocalVaultOutboxCompanion extends UpdateCompanion<LocalVaultOutboxData> {
  final Value<String> operationId;
  final Value<String> recordId;
  final Value<String> envelope;
  final Value<int> revision;
  final Value<bool> deleted;
  final Value<int> rowid;
  const LocalVaultOutboxCompanion({
    this.operationId = const Value.absent(),
    this.recordId = const Value.absent(),
    this.envelope = const Value.absent(),
    this.revision = const Value.absent(),
    this.deleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalVaultOutboxCompanion.insert({
    required String operationId,
    required String recordId,
    required String envelope,
    required int revision,
    required bool deleted,
    this.rowid = const Value.absent(),
  }) : operationId = Value(operationId),
       recordId = Value(recordId),
       envelope = Value(envelope),
       revision = Value(revision),
       deleted = Value(deleted);
  static Insertable<LocalVaultOutboxData> custom({
    Expression<String>? operationId,
    Expression<String>? recordId,
    Expression<String>? envelope,
    Expression<int>? revision,
    Expression<bool>? deleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (operationId != null) 'operation_id': operationId,
      if (recordId != null) 'record_id': recordId,
      if (envelope != null) 'envelope': envelope,
      if (revision != null) 'revision': revision,
      if (deleted != null) 'deleted': deleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalVaultOutboxCompanion copyWith({
    Value<String>? operationId,
    Value<String>? recordId,
    Value<String>? envelope,
    Value<int>? revision,
    Value<bool>? deleted,
    Value<int>? rowid,
  }) {
    return LocalVaultOutboxCompanion(
      operationId: operationId ?? this.operationId,
      recordId: recordId ?? this.recordId,
      envelope: envelope ?? this.envelope,
      revision: revision ?? this.revision,
      deleted: deleted ?? this.deleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (recordId.present) {
      map['record_id'] = Variable<String>(recordId.value);
    }
    if (envelope.present) {
      map['envelope'] = Variable<String>(envelope.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalVaultOutboxCompanion(')
          ..write('operationId: $operationId, ')
          ..write('recordId: $recordId, ')
          ..write('envelope: $envelope, ')
          ..write('revision: $revision, ')
          ..write('deleted: $deleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$LocalVaultDatabase extends GeneratedDatabase {
  _$LocalVaultDatabase(QueryExecutor e) : super(e);
  $LocalVaultDatabaseManager get managers => $LocalVaultDatabaseManager(this);
  late final $LocalVaultHeadersTable localVaultHeaders =
      $LocalVaultHeadersTable(this);
  late final $LocalVaultRecordsTable localVaultRecords =
      $LocalVaultRecordsTable(this);
  late final $LocalVaultOutboxTable localVaultOutbox = $LocalVaultOutboxTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    localVaultHeaders,
    localVaultRecords,
    localVaultOutbox,
  ];
}

typedef $$LocalVaultHeadersTableCreateCompanionBuilder =
    LocalVaultHeadersCompanion Function({
      Value<int> id,
      required String header,
      Value<int> generation,
    });
typedef $$LocalVaultHeadersTableUpdateCompanionBuilder =
    LocalVaultHeadersCompanion Function({
      Value<int> id,
      Value<String> header,
      Value<int> generation,
    });

class $$LocalVaultHeadersTableFilterComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultHeadersTable> {
  $$LocalVaultHeadersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get header => $composableBuilder(
    column: $table.header,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalVaultHeadersTableOrderingComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultHeadersTable> {
  $$LocalVaultHeadersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get header => $composableBuilder(
    column: $table.header,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalVaultHeadersTableAnnotationComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultHeadersTable> {
  $$LocalVaultHeadersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get header =>
      $composableBuilder(column: $table.header, builder: (column) => column);

  GeneratedColumn<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => column,
  );
}

class $$LocalVaultHeadersTableTableManager
    extends
        RootTableManager<
          _$LocalVaultDatabase,
          $LocalVaultHeadersTable,
          LocalVaultHeader,
          $$LocalVaultHeadersTableFilterComposer,
          $$LocalVaultHeadersTableOrderingComposer,
          $$LocalVaultHeadersTableAnnotationComposer,
          $$LocalVaultHeadersTableCreateCompanionBuilder,
          $$LocalVaultHeadersTableUpdateCompanionBuilder,
          (
            LocalVaultHeader,
            BaseReferences<
              _$LocalVaultDatabase,
              $LocalVaultHeadersTable,
              LocalVaultHeader
            >,
          ),
          LocalVaultHeader,
          PrefetchHooks Function()
        > {
  $$LocalVaultHeadersTableTableManager(
    _$LocalVaultDatabase db,
    $LocalVaultHeadersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalVaultHeadersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalVaultHeadersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalVaultHeadersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> header = const Value.absent(),
                Value<int> generation = const Value.absent(),
              }) => LocalVaultHeadersCompanion(
                id: id,
                header: header,
                generation: generation,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String header,
                Value<int> generation = const Value.absent(),
              }) => LocalVaultHeadersCompanion.insert(
                id: id,
                header: header,
                generation: generation,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalVaultHeadersTable, LocalVaultHeader>(table),
                  BaseReferences<
                    _$LocalVaultDatabase,
                    $LocalVaultHeadersTable,
                    LocalVaultHeader
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalVaultHeadersTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalVaultDatabase,
      $LocalVaultHeadersTable,
      LocalVaultHeader,
      $$LocalVaultHeadersTableFilterComposer,
      $$LocalVaultHeadersTableOrderingComposer,
      $$LocalVaultHeadersTableAnnotationComposer,
      $$LocalVaultHeadersTableCreateCompanionBuilder,
      $$LocalVaultHeadersTableUpdateCompanionBuilder,
      (
        LocalVaultHeader,
        BaseReferences<
          _$LocalVaultDatabase,
          $LocalVaultHeadersTable,
          LocalVaultHeader
        >,
      ),
      LocalVaultHeader,
      PrefetchHooks Function()
    >;
typedef $$LocalVaultRecordsTableCreateCompanionBuilder =
    LocalVaultRecordsCompanion Function({
      required String id,
      required String envelope,
      required int revision,
      Value<bool> deleted,
      Value<int> rowid,
    });
typedef $$LocalVaultRecordsTableUpdateCompanionBuilder =
    LocalVaultRecordsCompanion Function({
      Value<String> id,
      Value<String> envelope,
      Value<int> revision,
      Value<bool> deleted,
      Value<int> rowid,
    });

class $$LocalVaultRecordsTableFilterComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultRecordsTable> {
  $$LocalVaultRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get envelope => $composableBuilder(
    column: $table.envelope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalVaultRecordsTableOrderingComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultRecordsTable> {
  $$LocalVaultRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get envelope => $composableBuilder(
    column: $table.envelope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalVaultRecordsTableAnnotationComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultRecordsTable> {
  $$LocalVaultRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get envelope =>
      $composableBuilder(column: $table.envelope, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);
}

class $$LocalVaultRecordsTableTableManager
    extends
        RootTableManager<
          _$LocalVaultDatabase,
          $LocalVaultRecordsTable,
          LocalVaultRecord,
          $$LocalVaultRecordsTableFilterComposer,
          $$LocalVaultRecordsTableOrderingComposer,
          $$LocalVaultRecordsTableAnnotationComposer,
          $$LocalVaultRecordsTableCreateCompanionBuilder,
          $$LocalVaultRecordsTableUpdateCompanionBuilder,
          (
            LocalVaultRecord,
            BaseReferences<
              _$LocalVaultDatabase,
              $LocalVaultRecordsTable,
              LocalVaultRecord
            >,
          ),
          LocalVaultRecord,
          PrefetchHooks Function()
        > {
  $$LocalVaultRecordsTableTableManager(
    _$LocalVaultDatabase db,
    $LocalVaultRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalVaultRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalVaultRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalVaultRecordsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> envelope = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalVaultRecordsCompanion(
                id: id,
                envelope: envelope,
                revision: revision,
                deleted: deleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String envelope,
                required int revision,
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalVaultRecordsCompanion.insert(
                id: id,
                envelope: envelope,
                revision: revision,
                deleted: deleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalVaultRecordsTable, LocalVaultRecord>(table),
                  BaseReferences<
                    _$LocalVaultDatabase,
                    $LocalVaultRecordsTable,
                    LocalVaultRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalVaultRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalVaultDatabase,
      $LocalVaultRecordsTable,
      LocalVaultRecord,
      $$LocalVaultRecordsTableFilterComposer,
      $$LocalVaultRecordsTableOrderingComposer,
      $$LocalVaultRecordsTableAnnotationComposer,
      $$LocalVaultRecordsTableCreateCompanionBuilder,
      $$LocalVaultRecordsTableUpdateCompanionBuilder,
      (
        LocalVaultRecord,
        BaseReferences<
          _$LocalVaultDatabase,
          $LocalVaultRecordsTable,
          LocalVaultRecord
        >,
      ),
      LocalVaultRecord,
      PrefetchHooks Function()
    >;
typedef $$LocalVaultOutboxTableCreateCompanionBuilder =
    LocalVaultOutboxCompanion Function({
      required String operationId,
      required String recordId,
      required String envelope,
      required int revision,
      required bool deleted,
      Value<int> rowid,
    });
typedef $$LocalVaultOutboxTableUpdateCompanionBuilder =
    LocalVaultOutboxCompanion Function({
      Value<String> operationId,
      Value<String> recordId,
      Value<String> envelope,
      Value<int> revision,
      Value<bool> deleted,
      Value<int> rowid,
    });

class $$LocalVaultOutboxTableFilterComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultOutboxTable> {
  $$LocalVaultOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get envelope => $composableBuilder(
    column: $table.envelope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalVaultOutboxTableOrderingComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultOutboxTable> {
  $$LocalVaultOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get envelope => $composableBuilder(
    column: $table.envelope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalVaultOutboxTableAnnotationComposer
    extends Composer<_$LocalVaultDatabase, $LocalVaultOutboxTable> {
  $$LocalVaultOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordId =>
      $composableBuilder(column: $table.recordId, builder: (column) => column);

  GeneratedColumn<String> get envelope =>
      $composableBuilder(column: $table.envelope, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);
}

class $$LocalVaultOutboxTableTableManager
    extends
        RootTableManager<
          _$LocalVaultDatabase,
          $LocalVaultOutboxTable,
          LocalVaultOutboxData,
          $$LocalVaultOutboxTableFilterComposer,
          $$LocalVaultOutboxTableOrderingComposer,
          $$LocalVaultOutboxTableAnnotationComposer,
          $$LocalVaultOutboxTableCreateCompanionBuilder,
          $$LocalVaultOutboxTableUpdateCompanionBuilder,
          (
            LocalVaultOutboxData,
            BaseReferences<
              _$LocalVaultDatabase,
              $LocalVaultOutboxTable,
              LocalVaultOutboxData
            >,
          ),
          LocalVaultOutboxData,
          PrefetchHooks Function()
        > {
  $$LocalVaultOutboxTableTableManager(
    _$LocalVaultDatabase db,
    $LocalVaultOutboxTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalVaultOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalVaultOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalVaultOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> operationId = const Value.absent(),
                Value<String> recordId = const Value.absent(),
                Value<String> envelope = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalVaultOutboxCompanion(
                operationId: operationId,
                recordId: recordId,
                envelope: envelope,
                revision: revision,
                deleted: deleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String operationId,
                required String recordId,
                required String envelope,
                required int revision,
                required bool deleted,
                Value<int> rowid = const Value.absent(),
              }) => LocalVaultOutboxCompanion.insert(
                operationId: operationId,
                recordId: recordId,
                envelope: envelope,
                revision: revision,
                deleted: deleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalVaultOutboxTable, LocalVaultOutboxData>(
                    table,
                  ),
                  BaseReferences<
                    _$LocalVaultDatabase,
                    $LocalVaultOutboxTable,
                    LocalVaultOutboxData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalVaultOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalVaultDatabase,
      $LocalVaultOutboxTable,
      LocalVaultOutboxData,
      $$LocalVaultOutboxTableFilterComposer,
      $$LocalVaultOutboxTableOrderingComposer,
      $$LocalVaultOutboxTableAnnotationComposer,
      $$LocalVaultOutboxTableCreateCompanionBuilder,
      $$LocalVaultOutboxTableUpdateCompanionBuilder,
      (
        LocalVaultOutboxData,
        BaseReferences<
          _$LocalVaultDatabase,
          $LocalVaultOutboxTable,
          LocalVaultOutboxData
        >,
      ),
      LocalVaultOutboxData,
      PrefetchHooks Function()
    >;

class $LocalVaultDatabaseManager {
  final _$LocalVaultDatabase _db;
  $LocalVaultDatabaseManager(this._db);
  $$LocalVaultHeadersTableTableManager get localVaultHeaders =>
      $$LocalVaultHeadersTableTableManager(_db, _db.localVaultHeaders);
  $$LocalVaultRecordsTableTableManager get localVaultRecords =>
      $$LocalVaultRecordsTableTableManager(_db, _db.localVaultRecords);
  $$LocalVaultOutboxTableTableManager get localVaultOutbox =>
      $$LocalVaultOutboxTableTableManager(_db, _db.localVaultOutbox);
}
