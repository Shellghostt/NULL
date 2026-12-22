// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'foundation.dart';

// ignore_for_file: type=lint
class $FoundationMarkersTable extends FoundationMarkers
    with TableInfo<$FoundationMarkersTable, FoundationMarker> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FoundationMarkersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'foundation_markers';
  @override
  VerificationContext validateIntegrity(
    Insertable<FoundationMarker> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FoundationMarker map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FoundationMarker(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $FoundationMarkersTable createAlias(String alias) {
    return $FoundationMarkersTable(attachedDatabase, alias);
  }
}

class FoundationMarker extends DataClass
    implements Insertable<FoundationMarker> {
  final int id;
  final String value;
  const FoundationMarker({required this.id, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['value'] = Variable<String>(value);
    return map;
  }

  FoundationMarkersCompanion toCompanion(bool nullToAbsent) {
    return FoundationMarkersCompanion(id: Value(id), value: Value(value));
  }

  factory FoundationMarker.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FoundationMarker(
      id: serializer.fromJson<int>(json['id']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'value': serializer.toJson<String>(value),
    };
  }

  FoundationMarker copyWith({int? id, String? value}) =>
      FoundationMarker(id: id ?? this.id, value: value ?? this.value);
  FoundationMarker copyWithCompanion(FoundationMarkersCompanion data) {
    return FoundationMarker(
      id: data.id.present ? data.id.value : this.id,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FoundationMarker(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FoundationMarker &&
          other.id == this.id &&
          other.value == this.value);
}

class FoundationMarkersCompanion extends UpdateCompanion<FoundationMarker> {
  final Value<int> id;
  final Value<String> value;
  const FoundationMarkersCompanion({
    this.id = const Value.absent(),
    this.value = const Value.absent(),
  });
  FoundationMarkersCompanion.insert({
    this.id = const Value.absent(),
    required String value,
  }) : value = Value(value);
  static Insertable<FoundationMarker> custom({
    Expression<int>? id,
    Expression<String>? value,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (value != null) 'value': value,
    });
  }

  FoundationMarkersCompanion copyWith({Value<int>? id, Value<String>? value}) {
    return FoundationMarkersCompanion(
      id: id ?? this.id,
      value: value ?? this.value,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FoundationMarkersCompanion(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }
}

abstract class _$FoundationDatabase extends GeneratedDatabase {
  _$FoundationDatabase(QueryExecutor e) : super(e);
  $FoundationDatabaseManager get managers => $FoundationDatabaseManager(this);
  late final $FoundationMarkersTable foundationMarkers =
      $FoundationMarkersTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [foundationMarkers];
}

typedef $$FoundationMarkersTableCreateCompanionBuilder =
    FoundationMarkersCompanion Function({Value<int> id, required String value});
typedef $$FoundationMarkersTableUpdateCompanionBuilder =
    FoundationMarkersCompanion Function({Value<int> id, Value<String> value});

class $$FoundationMarkersTableFilterComposer
    extends Composer<_$FoundationDatabase, $FoundationMarkersTable> {
  $$FoundationMarkersTableFilterComposer({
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

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FoundationMarkersTableOrderingComposer
    extends Composer<_$FoundationDatabase, $FoundationMarkersTable> {
  $$FoundationMarkersTableOrderingComposer({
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

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FoundationMarkersTableAnnotationComposer
    extends Composer<_$FoundationDatabase, $FoundationMarkersTable> {
  $$FoundationMarkersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$FoundationMarkersTableTableManager
    extends
        RootTableManager<
          _$FoundationDatabase,
          $FoundationMarkersTable,
          FoundationMarker,
          $$FoundationMarkersTableFilterComposer,
          $$FoundationMarkersTableOrderingComposer,
          $$FoundationMarkersTableAnnotationComposer,
          $$FoundationMarkersTableCreateCompanionBuilder,
          $$FoundationMarkersTableUpdateCompanionBuilder,
          (
            FoundationMarker,
            BaseReferences<
              _$FoundationDatabase,
              $FoundationMarkersTable,
              FoundationMarker
            >,
          ),
          FoundationMarker,
          PrefetchHooks Function()
        > {
  $$FoundationMarkersTableTableManager(
    _$FoundationDatabase db,
    $FoundationMarkersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FoundationMarkersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FoundationMarkersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FoundationMarkersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> value = const Value.absent(),
          }) => FoundationMarkersCompanion(id: id, value: value),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String value,
          }) => FoundationMarkersCompanion.insert(id: id, value: value),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FoundationMarkersTable, FoundationMarker>(table),
                  BaseReferences<
                    _$FoundationDatabase,
                    $FoundationMarkersTable,
                    FoundationMarker
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FoundationMarkersTableProcessedTableManager =
    ProcessedTableManager<
      _$FoundationDatabase,
      $FoundationMarkersTable,
      FoundationMarker,
      $$FoundationMarkersTableFilterComposer,
      $$FoundationMarkersTableOrderingComposer,
      $$FoundationMarkersTableAnnotationComposer,
      $$FoundationMarkersTableCreateCompanionBuilder,
      $$FoundationMarkersTableUpdateCompanionBuilder,
      (
        FoundationMarker,
        BaseReferences<
          _$FoundationDatabase,
          $FoundationMarkersTable,
          FoundationMarker
        >,
      ),
      FoundationMarker,
      PrefetchHooks Function()
    >;

class $FoundationDatabaseManager {
  final _$FoundationDatabase _db;
  $FoundationDatabaseManager(this._db);
  $$FoundationMarkersTableTableManager get foundationMarkers =>
      $$FoundationMarkersTableTableManager(_db, _db.foundationMarkers);
}
