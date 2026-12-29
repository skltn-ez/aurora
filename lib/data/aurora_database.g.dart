// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'aurora_database.dart';

// ignore_for_file: type=lint
class $TaskGroupsTable extends TaskGroups
    with TableInfo<$TaskGroupsTable, TaskGroup> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<int> color = GeneratedColumn<int>(
    'color',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    color,
    position,
    createdAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskGroup> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    } else if (isInserting) {
      context.missing(_colorMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TaskGroup map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskGroup(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
    );
  }

  @override
  $TaskGroupsTable createAlias(String alias) {
    return $TaskGroupsTable(attachedDatabase, alias);
  }
}

class TaskGroup extends DataClass implements Insertable<TaskGroup> {
  final String id;

  /// 1 to 20 characters, unique without regard to case.
  final String name;

  /// ARGB colour, one of the seven group colours.
  final int color;
  final int position;
  final String createdAtUtc;
  const TaskGroup({
    required this.id,
    required this.name,
    required this.color,
    required this.position,
    required this.createdAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['color'] = Variable<int>(color);
    map['position'] = Variable<int>(position);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    return map;
  }

  TaskGroupsCompanion toCompanion(bool nullToAbsent) {
    return TaskGroupsCompanion(
      id: Value(id),
      name: Value(name),
      color: Value(color),
      position: Value(position),
      createdAtUtc: Value(createdAtUtc),
    );
  }

  factory TaskGroup.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskGroup(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<int>(json['color']),
      position: serializer.fromJson<int>(json['position']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<int>(color),
      'position': serializer.toJson<int>(position),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
    };
  }

  TaskGroup copyWith({
    String? id,
    String? name,
    int? color,
    int? position,
    String? createdAtUtc,
  }) => TaskGroup(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    position: position ?? this.position,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
  );
  TaskGroup copyWithCompanion(TaskGroupsCompanion data) {
    return TaskGroup(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      position: data.position.present ? data.position.value : this.position,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskGroup(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('position: $position, ')
          ..write('createdAtUtc: $createdAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, color, position, createdAtUtc);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskGroup &&
          other.id == this.id &&
          other.name == this.name &&
          other.color == this.color &&
          other.position == this.position &&
          other.createdAtUtc == this.createdAtUtc);
}

class TaskGroupsCompanion extends UpdateCompanion<TaskGroup> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> color;
  final Value<int> position;
  final Value<String> createdAtUtc;
  final Value<int> rowid;
  const TaskGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.position = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskGroupsCompanion.insert({
    required String id,
    required String name,
    required int color,
    this.position = const Value.absent(),
    required String createdAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       color = Value(color),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<TaskGroup> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? color,
    Expression<int>? position,
    Expression<String>? createdAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (position != null) 'position': position,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskGroupsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? color,
    Value<int>? position,
    Value<String>? createdAtUtc,
    Value<int>? rowid,
  }) {
    return TaskGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      position: position ?? this.position,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<int>(color.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('position: $position, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TasksTable extends Tasks with TableInfo<$TasksTable, Task> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timeMinutesMeta = const VerificationMeta(
    'timeMinutes',
  );
  @override
  late final GeneratedColumn<int> timeMinutes = GeneratedColumn<int>(
    'time_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _timeZoneMeta = const VerificationMeta(
    'timeZone',
  );
  @override
  late final GeneratedColumn<String> timeZone = GeneratedColumn<String>(
    'time_zone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reminderLeadMinutesMeta =
      const VerificationMeta('reminderLeadMinutes');
  @override
  late final GeneratedColumn<int> reminderLeadMinutes = GeneratedColumn<int>(
    'reminder_lead_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _repeatMeta = const VerificationMeta('repeat');
  @override
  late final GeneratedColumn<String> repeat = GeneratedColumn<String>(
    'repeat',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _doneMeta = const VerificationMeta('done');
  @override
  late final GeneratedColumn<bool> done = GeneratedColumn<bool>(
    'done',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("done" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtUtcMeta = const VerificationMeta(
    'updatedAtUtc',
  );
  @override
  late final GeneratedColumn<String> updatedAtUtc = GeneratedColumn<String>(
    'updated_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    day,
    timeMinutes,
    timeZone,
    reminderLeadMinutes,
    repeat,
    groupId,
    done,
    source,
    createdAtUtc,
    updatedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<Task> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('time_minutes')) {
      context.handle(
        _timeMinutesMeta,
        timeMinutes.isAcceptableOrUnknown(
          data['time_minutes']!,
          _timeMinutesMeta,
        ),
      );
    }
    if (data.containsKey('time_zone')) {
      context.handle(
        _timeZoneMeta,
        timeZone.isAcceptableOrUnknown(data['time_zone']!, _timeZoneMeta),
      );
    }
    if (data.containsKey('reminder_lead_minutes')) {
      context.handle(
        _reminderLeadMinutesMeta,
        reminderLeadMinutes.isAcceptableOrUnknown(
          data['reminder_lead_minutes']!,
          _reminderLeadMinutesMeta,
        ),
      );
    }
    if (data.containsKey('repeat')) {
      context.handle(
        _repeatMeta,
        repeat.isAcceptableOrUnknown(data['repeat']!, _repeatMeta),
      );
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    }
    if (data.containsKey('done')) {
      context.handle(
        _doneMeta,
        done.isAcceptableOrUnknown(data['done']!, _doneMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('updated_at_utc')) {
      context.handle(
        _updatedAtUtcMeta,
        updatedAtUtc.isAcceptableOrUnknown(
          data['updated_at_utc']!,
          _updatedAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Task map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Task(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      timeMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}time_minutes'],
      ),
      timeZone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}time_zone'],
      ),
      reminderLeadMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_lead_minutes'],
      )!,
      repeat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}repeat'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      ),
      done: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}done'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      updatedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at_utc'],
      )!,
    );
  }

  @override
  $TasksTable createAlias(String alias) {
    return $TasksTable(attachedDatabase, alias);
  }
}

class Task extends DataClass implements Insertable<Task> {
  /// UUID-like id.
  final String id;
  final String title;

  /// Anchor day `yyyy-MM-dd`. For repeating tasks this is the first day the
  /// rule applies from; occurrences are expanded from it.
  final String day;

  /// Wall-clock minute of day (0..1439) in [timeZone], null = no time.
  final int? timeMinutes;

  /// IANA zone the wall time is read in. Null falls back to the settings zone.
  final String? timeZone;

  /// How many minutes before the start to remind. 0 = at the start.
  final int reminderLeadMinutes;

  /// '', 'day', 'weekday' or 'week'.
  final String repeat;

  /// The [TaskGroups] row this task is in, null for none. Not a foreign key:
  /// undoing an old change may name a group that is gone, which reads as none.
  final String? groupId;

  /// Done state for the [day] occurrence of a one-off task. Repeating tasks
  /// track completion per occurrence in [TaskCompletions].
  final bool done;

  /// 'user' or 'aurora'.
  final String source;
  final String createdAtUtc;
  final String updatedAtUtc;
  const Task({
    required this.id,
    required this.title,
    required this.day,
    this.timeMinutes,
    this.timeZone,
    required this.reminderLeadMinutes,
    required this.repeat,
    this.groupId,
    required this.done,
    required this.source,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['day'] = Variable<String>(day);
    if (!nullToAbsent || timeMinutes != null) {
      map['time_minutes'] = Variable<int>(timeMinutes);
    }
    if (!nullToAbsent || timeZone != null) {
      map['time_zone'] = Variable<String>(timeZone);
    }
    map['reminder_lead_minutes'] = Variable<int>(reminderLeadMinutes);
    map['repeat'] = Variable<String>(repeat);
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<String>(groupId);
    }
    map['done'] = Variable<bool>(done);
    map['source'] = Variable<String>(source);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    map['updated_at_utc'] = Variable<String>(updatedAtUtc);
    return map;
  }

  TasksCompanion toCompanion(bool nullToAbsent) {
    return TasksCompanion(
      id: Value(id),
      title: Value(title),
      day: Value(day),
      timeMinutes: timeMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(timeMinutes),
      timeZone: timeZone == null && nullToAbsent
          ? const Value.absent()
          : Value(timeZone),
      reminderLeadMinutes: Value(reminderLeadMinutes),
      repeat: Value(repeat),
      groupId: groupId == null && nullToAbsent
          ? const Value.absent()
          : Value(groupId),
      done: Value(done),
      source: Value(source),
      createdAtUtc: Value(createdAtUtc),
      updatedAtUtc: Value(updatedAtUtc),
    );
  }

  factory Task.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Task(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      day: serializer.fromJson<String>(json['day']),
      timeMinutes: serializer.fromJson<int?>(json['timeMinutes']),
      timeZone: serializer.fromJson<String?>(json['timeZone']),
      reminderLeadMinutes: serializer.fromJson<int>(
        json['reminderLeadMinutes'],
      ),
      repeat: serializer.fromJson<String>(json['repeat']),
      groupId: serializer.fromJson<String?>(json['groupId']),
      done: serializer.fromJson<bool>(json['done']),
      source: serializer.fromJson<String>(json['source']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      updatedAtUtc: serializer.fromJson<String>(json['updatedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'day': serializer.toJson<String>(day),
      'timeMinutes': serializer.toJson<int?>(timeMinutes),
      'timeZone': serializer.toJson<String?>(timeZone),
      'reminderLeadMinutes': serializer.toJson<int>(reminderLeadMinutes),
      'repeat': serializer.toJson<String>(repeat),
      'groupId': serializer.toJson<String?>(groupId),
      'done': serializer.toJson<bool>(done),
      'source': serializer.toJson<String>(source),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'updatedAtUtc': serializer.toJson<String>(updatedAtUtc),
    };
  }

  Task copyWith({
    String? id,
    String? title,
    String? day,
    Value<int?> timeMinutes = const Value.absent(),
    Value<String?> timeZone = const Value.absent(),
    int? reminderLeadMinutes,
    String? repeat,
    Value<String?> groupId = const Value.absent(),
    bool? done,
    String? source,
    String? createdAtUtc,
    String? updatedAtUtc,
  }) => Task(
    id: id ?? this.id,
    title: title ?? this.title,
    day: day ?? this.day,
    timeMinutes: timeMinutes.present ? timeMinutes.value : this.timeMinutes,
    timeZone: timeZone.present ? timeZone.value : this.timeZone,
    reminderLeadMinutes: reminderLeadMinutes ?? this.reminderLeadMinutes,
    repeat: repeat ?? this.repeat,
    groupId: groupId.present ? groupId.value : this.groupId,
    done: done ?? this.done,
    source: source ?? this.source,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );
  Task copyWithCompanion(TasksCompanion data) {
    return Task(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      day: data.day.present ? data.day.value : this.day,
      timeMinutes: data.timeMinutes.present
          ? data.timeMinutes.value
          : this.timeMinutes,
      timeZone: data.timeZone.present ? data.timeZone.value : this.timeZone,
      reminderLeadMinutes: data.reminderLeadMinutes.present
          ? data.reminderLeadMinutes.value
          : this.reminderLeadMinutes,
      repeat: data.repeat.present ? data.repeat.value : this.repeat,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      done: data.done.present ? data.done.value : this.done,
      source: data.source.present ? data.source.value : this.source,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      updatedAtUtc: data.updatedAtUtc.present
          ? data.updatedAtUtc.value
          : this.updatedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Task(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('timeMinutes: $timeMinutes, ')
          ..write('timeZone: $timeZone, ')
          ..write('reminderLeadMinutes: $reminderLeadMinutes, ')
          ..write('repeat: $repeat, ')
          ..write('groupId: $groupId, ')
          ..write('done: $done, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    day,
    timeMinutes,
    timeZone,
    reminderLeadMinutes,
    repeat,
    groupId,
    done,
    source,
    createdAtUtc,
    updatedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Task &&
          other.id == this.id &&
          other.title == this.title &&
          other.day == this.day &&
          other.timeMinutes == this.timeMinutes &&
          other.timeZone == this.timeZone &&
          other.reminderLeadMinutes == this.reminderLeadMinutes &&
          other.repeat == this.repeat &&
          other.groupId == this.groupId &&
          other.done == this.done &&
          other.source == this.source &&
          other.createdAtUtc == this.createdAtUtc &&
          other.updatedAtUtc == this.updatedAtUtc);
}

class TasksCompanion extends UpdateCompanion<Task> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> day;
  final Value<int?> timeMinutes;
  final Value<String?> timeZone;
  final Value<int> reminderLeadMinutes;
  final Value<String> repeat;
  final Value<String?> groupId;
  final Value<bool> done;
  final Value<String> source;
  final Value<String> createdAtUtc;
  final Value<String> updatedAtUtc;
  final Value<int> rowid;
  const TasksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.day = const Value.absent(),
    this.timeMinutes = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.reminderLeadMinutes = const Value.absent(),
    this.repeat = const Value.absent(),
    this.groupId = const Value.absent(),
    this.done = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.updatedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TasksCompanion.insert({
    required String id,
    required String title,
    required String day,
    this.timeMinutes = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.reminderLeadMinutes = const Value.absent(),
    this.repeat = const Value.absent(),
    this.groupId = const Value.absent(),
    this.done = const Value.absent(),
    this.source = const Value.absent(),
    required String createdAtUtc,
    required String updatedAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       day = Value(day),
       createdAtUtc = Value(createdAtUtc),
       updatedAtUtc = Value(updatedAtUtc);
  static Insertable<Task> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? day,
    Expression<int>? timeMinutes,
    Expression<String>? timeZone,
    Expression<int>? reminderLeadMinutes,
    Expression<String>? repeat,
    Expression<String>? groupId,
    Expression<bool>? done,
    Expression<String>? source,
    Expression<String>? createdAtUtc,
    Expression<String>? updatedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (day != null) 'day': day,
      if (timeMinutes != null) 'time_minutes': timeMinutes,
      if (timeZone != null) 'time_zone': timeZone,
      if (reminderLeadMinutes != null)
        'reminder_lead_minutes': reminderLeadMinutes,
      if (repeat != null) 'repeat': repeat,
      if (groupId != null) 'group_id': groupId,
      if (done != null) 'done': done,
      if (source != null) 'source': source,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (updatedAtUtc != null) 'updated_at_utc': updatedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TasksCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? day,
    Value<int?>? timeMinutes,
    Value<String?>? timeZone,
    Value<int>? reminderLeadMinutes,
    Value<String>? repeat,
    Value<String?>? groupId,
    Value<bool>? done,
    Value<String>? source,
    Value<String>? createdAtUtc,
    Value<String>? updatedAtUtc,
    Value<int>? rowid,
  }) {
    return TasksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      day: day ?? this.day,
      timeMinutes: timeMinutes ?? this.timeMinutes,
      timeZone: timeZone ?? this.timeZone,
      reminderLeadMinutes: reminderLeadMinutes ?? this.reminderLeadMinutes,
      repeat: repeat ?? this.repeat,
      groupId: groupId ?? this.groupId,
      done: done ?? this.done,
      source: source ?? this.source,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (timeMinutes.present) {
      map['time_minutes'] = Variable<int>(timeMinutes.value);
    }
    if (timeZone.present) {
      map['time_zone'] = Variable<String>(timeZone.value);
    }
    if (reminderLeadMinutes.present) {
      map['reminder_lead_minutes'] = Variable<int>(reminderLeadMinutes.value);
    }
    if (repeat.present) {
      map['repeat'] = Variable<String>(repeat.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (done.present) {
      map['done'] = Variable<bool>(done.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (updatedAtUtc.present) {
      map['updated_at_utc'] = Variable<String>(updatedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TasksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('timeMinutes: $timeMinutes, ')
          ..write('timeZone: $timeZone, ')
          ..write('reminderLeadMinutes: $reminderLeadMinutes, ')
          ..write('repeat: $repeat, ')
          ..write('groupId: $groupId, ')
          ..write('done: $done, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TaskCompletionsTable extends TaskCompletions
    with TableInfo<$TaskCompletionsTable, TaskCompletion> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskCompletionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _doneMeta = const VerificationMeta('done');
  @override
  late final GeneratedColumn<bool> done = GeneratedColumn<bool>(
    'done',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("done" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _atUtcMeta = const VerificationMeta('atUtc');
  @override
  late final GeneratedColumn<String> atUtc = GeneratedColumn<String>(
    'at_utc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [taskId, day, done, atUtc];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_completions';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskCompletion> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('done')) {
      context.handle(
        _doneMeta,
        done.isAcceptableOrUnknown(data['done']!, _doneMeta),
      );
    }
    if (data.containsKey('at_utc')) {
      context.handle(
        _atUtcMeta,
        atUtc.isAcceptableOrUnknown(data['at_utc']!, _atUtcMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {taskId, day};
  @override
  TaskCompletion map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskCompletion(
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      done: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}done'],
      )!,
      atUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}at_utc'],
      ),
    );
  }

  @override
  $TaskCompletionsTable createAlias(String alias) {
    return $TaskCompletionsTable(attachedDatabase, alias);
  }
}

class TaskCompletion extends DataClass implements Insertable<TaskCompletion> {
  final String taskId;
  final String day;
  final bool done;
  final String? atUtc;
  const TaskCompletion({
    required this.taskId,
    required this.day,
    required this.done,
    this.atUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['task_id'] = Variable<String>(taskId);
    map['day'] = Variable<String>(day);
    map['done'] = Variable<bool>(done);
    if (!nullToAbsent || atUtc != null) {
      map['at_utc'] = Variable<String>(atUtc);
    }
    return map;
  }

  TaskCompletionsCompanion toCompanion(bool nullToAbsent) {
    return TaskCompletionsCompanion(
      taskId: Value(taskId),
      day: Value(day),
      done: Value(done),
      atUtc: atUtc == null && nullToAbsent
          ? const Value.absent()
          : Value(atUtc),
    );
  }

  factory TaskCompletion.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskCompletion(
      taskId: serializer.fromJson<String>(json['taskId']),
      day: serializer.fromJson<String>(json['day']),
      done: serializer.fromJson<bool>(json['done']),
      atUtc: serializer.fromJson<String?>(json['atUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'taskId': serializer.toJson<String>(taskId),
      'day': serializer.toJson<String>(day),
      'done': serializer.toJson<bool>(done),
      'atUtc': serializer.toJson<String?>(atUtc),
    };
  }

  TaskCompletion copyWith({
    String? taskId,
    String? day,
    bool? done,
    Value<String?> atUtc = const Value.absent(),
  }) => TaskCompletion(
    taskId: taskId ?? this.taskId,
    day: day ?? this.day,
    done: done ?? this.done,
    atUtc: atUtc.present ? atUtc.value : this.atUtc,
  );
  TaskCompletion copyWithCompanion(TaskCompletionsCompanion data) {
    return TaskCompletion(
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      day: data.day.present ? data.day.value : this.day,
      done: data.done.present ? data.done.value : this.done,
      atUtc: data.atUtc.present ? data.atUtc.value : this.atUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskCompletion(')
          ..write('taskId: $taskId, ')
          ..write('day: $day, ')
          ..write('done: $done, ')
          ..write('atUtc: $atUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(taskId, day, done, atUtc);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskCompletion &&
          other.taskId == this.taskId &&
          other.day == this.day &&
          other.done == this.done &&
          other.atUtc == this.atUtc);
}

class TaskCompletionsCompanion extends UpdateCompanion<TaskCompletion> {
  final Value<String> taskId;
  final Value<String> day;
  final Value<bool> done;
  final Value<String?> atUtc;
  final Value<int> rowid;
  const TaskCompletionsCompanion({
    this.taskId = const Value.absent(),
    this.day = const Value.absent(),
    this.done = const Value.absent(),
    this.atUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskCompletionsCompanion.insert({
    required String taskId,
    required String day,
    this.done = const Value.absent(),
    this.atUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : taskId = Value(taskId),
       day = Value(day);
  static Insertable<TaskCompletion> custom({
    Expression<String>? taskId,
    Expression<String>? day,
    Expression<bool>? done,
    Expression<String>? atUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (taskId != null) 'task_id': taskId,
      if (day != null) 'day': day,
      if (done != null) 'done': done,
      if (atUtc != null) 'at_utc': atUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskCompletionsCompanion copyWith({
    Value<String>? taskId,
    Value<String>? day,
    Value<bool>? done,
    Value<String?>? atUtc,
    Value<int>? rowid,
  }) {
    return TaskCompletionsCompanion(
      taskId: taskId ?? this.taskId,
      day: day ?? this.day,
      done: done ?? this.done,
      atUtc: atUtc ?? this.atUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (done.present) {
      map['done'] = Variable<bool>(done.value);
    }
    if (atUtc.present) {
      map['at_utc'] = Variable<String>(atUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskCompletionsCompanion(')
          ..write('taskId: $taskId, ')
          ..write('day: $day, ')
          ..write('done: $done, ')
          ..write('atUtc: $atUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitsTable extends Habits with TableInfo<$HabitsTable, Habit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _goalMeta = const VerificationMeta('goal');
  @override
  late final GeneratedColumn<int> goal = GeneratedColumn<int>(
    'goal',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _unitMeta = const VerificationMeta('unit');
  @override
  late final GeneratedColumn<String> unit = GeneratedColumn<String>(
    'unit',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _weekdaysMeta = const VerificationMeta(
    'weekdays',
  );
  @override
  late final GeneratedColumn<String> weekdays = GeneratedColumn<String>(
    'weekdays',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0,1,2,3,4,5,6'),
  );
  static const VerificationMeta _reminderMinutesMeta = const VerificationMeta(
    'reminderMinutes',
  );
  @override
  late final GeneratedColumn<int> reminderMinutes = GeneratedColumn<int>(
    'reminder_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _timeZoneMeta = const VerificationMeta(
    'timeZone',
  );
  @override
  late final GeneratedColumn<String> timeZone = GeneratedColumn<String>(
    'time_zone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reminderEveryMinutesMeta =
      const VerificationMeta('reminderEveryMinutes');
  @override
  late final GeneratedColumn<int> reminderEveryMinutes = GeneratedColumn<int>(
    'reminder_every_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reminderUntilMinutesMeta =
      const VerificationMeta('reminderUntilMinutes');
  @override
  late final GeneratedColumn<int> reminderUntilMinutes = GeneratedColumn<int>(
    'reminder_until_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _autoMeta = const VerificationMeta('auto');
  @override
  late final GeneratedColumn<bool> auto = GeneratedColumn<bool>(
    'auto',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("auto" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _atMostMeta = const VerificationMeta('atMost');
  @override
  late final GeneratedColumn<bool> atMost = GeneratedColumn<bool>(
    'at_most',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("at_most" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _gapNudgeMeta = const VerificationMeta(
    'gapNudge',
  );
  @override
  late final GeneratedColumn<bool> gapNudge = GeneratedColumn<bool>(
    'gap_nudge',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("gap_nudge" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtUtcMeta = const VerificationMeta(
    'updatedAtUtc',
  );
  @override
  late final GeneratedColumn<String> updatedAtUtc = GeneratedColumn<String>(
    'updated_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    kind,
    goal,
    unit,
    weekdays,
    reminderMinutes,
    timeZone,
    reminderEveryMinutes,
    reminderUntilMinutes,
    auto,
    note,
    atMost,
    gapNudge,
    source,
    createdAtUtc,
    updatedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habits';
  @override
  VerificationContext validateIntegrity(
    Insertable<Habit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('goal')) {
      context.handle(
        _goalMeta,
        goal.isAcceptableOrUnknown(data['goal']!, _goalMeta),
      );
    }
    if (data.containsKey('unit')) {
      context.handle(
        _unitMeta,
        unit.isAcceptableOrUnknown(data['unit']!, _unitMeta),
      );
    }
    if (data.containsKey('weekdays')) {
      context.handle(
        _weekdaysMeta,
        weekdays.isAcceptableOrUnknown(data['weekdays']!, _weekdaysMeta),
      );
    }
    if (data.containsKey('reminder_minutes')) {
      context.handle(
        _reminderMinutesMeta,
        reminderMinutes.isAcceptableOrUnknown(
          data['reminder_minutes']!,
          _reminderMinutesMeta,
        ),
      );
    }
    if (data.containsKey('time_zone')) {
      context.handle(
        _timeZoneMeta,
        timeZone.isAcceptableOrUnknown(data['time_zone']!, _timeZoneMeta),
      );
    }
    if (data.containsKey('reminder_every_minutes')) {
      context.handle(
        _reminderEveryMinutesMeta,
        reminderEveryMinutes.isAcceptableOrUnknown(
          data['reminder_every_minutes']!,
          _reminderEveryMinutesMeta,
        ),
      );
    }
    if (data.containsKey('reminder_until_minutes')) {
      context.handle(
        _reminderUntilMinutesMeta,
        reminderUntilMinutes.isAcceptableOrUnknown(
          data['reminder_until_minutes']!,
          _reminderUntilMinutesMeta,
        ),
      );
    }
    if (data.containsKey('auto')) {
      context.handle(
        _autoMeta,
        auto.isAcceptableOrUnknown(data['auto']!, _autoMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('at_most')) {
      context.handle(
        _atMostMeta,
        atMost.isAcceptableOrUnknown(data['at_most']!, _atMostMeta),
      );
    }
    if (data.containsKey('gap_nudge')) {
      context.handle(
        _gapNudgeMeta,
        gapNudge.isAcceptableOrUnknown(data['gap_nudge']!, _gapNudgeMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('updated_at_utc')) {
      context.handle(
        _updatedAtUtcMeta,
        updatedAtUtc.isAcceptableOrUnknown(
          data['updated_at_utc']!,
          _updatedAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Habit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Habit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      goal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}goal'],
      ),
      unit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unit'],
      ),
      weekdays: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}weekdays'],
      )!,
      reminderMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_minutes'],
      ),
      timeZone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}time_zone'],
      ),
      reminderEveryMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_every_minutes'],
      ),
      reminderUntilMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_until_minutes'],
      ),
      auto: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      atMost: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}at_most'],
      )!,
      gapNudge: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}gap_nudge'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      updatedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at_utc'],
      )!,
    );
  }

  @override
  $HabitsTable createAlias(String alias) {
    return $HabitsTable(attachedDatabase, alias);
  }
}

class Habit extends DataClass implements Insertable<Habit> {
  final String id;
  final String name;

  /// 'check', 'count' or 'steps' (routine).
  final String kind;

  /// Target amount for 'count' habits; null otherwise.
  final int? goal;

  /// Unit for 'count' habits: 'glasses', 'pages', 'minutes', 'steps'...
  final String? unit;

  /// Comma-separated ISO weekdays (0 = Monday .. 6 = Sunday).
  final String weekdays;

  /// Wall-clock minute of day for the reminder, null = none.
  final int? reminderMinutes;
  final String? timeZone;

  /// Minutes between reminders on one day, null = one reminder a day. The
  /// first one is at [reminderMinutes].
  final int? reminderEveryMinutes;

  /// Wall-clock minute of day after which repeats stop, null when there are
  /// no repeats.
  final int? reminderUntilMinutes;

  /// True when progress is filled automatically (e.g. step counter).
  final bool auto;

  /// Why the habit exists or how to keep it, at most 200 characters, trimmed.
  /// Added in schema version 4.
  final String note;

  /// For 'count' habits: [goal] is the most a day may have, not a target.
  /// Added in schema version 4.
  final bool atMost;

  /// Remind about long gaps between logs (repeating reminders only).
  /// Added in schema version 4.
  final bool gapNudge;

  /// 'user' or 'aurora'.
  final String source;
  final String createdAtUtc;
  final String updatedAtUtc;
  const Habit({
    required this.id,
    required this.name,
    required this.kind,
    this.goal,
    this.unit,
    required this.weekdays,
    this.reminderMinutes,
    this.timeZone,
    this.reminderEveryMinutes,
    this.reminderUntilMinutes,
    required this.auto,
    required this.note,
    required this.atMost,
    required this.gapNudge,
    required this.source,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || goal != null) {
      map['goal'] = Variable<int>(goal);
    }
    if (!nullToAbsent || unit != null) {
      map['unit'] = Variable<String>(unit);
    }
    map['weekdays'] = Variable<String>(weekdays);
    if (!nullToAbsent || reminderMinutes != null) {
      map['reminder_minutes'] = Variable<int>(reminderMinutes);
    }
    if (!nullToAbsent || timeZone != null) {
      map['time_zone'] = Variable<String>(timeZone);
    }
    if (!nullToAbsent || reminderEveryMinutes != null) {
      map['reminder_every_minutes'] = Variable<int>(reminderEveryMinutes);
    }
    if (!nullToAbsent || reminderUntilMinutes != null) {
      map['reminder_until_minutes'] = Variable<int>(reminderUntilMinutes);
    }
    map['auto'] = Variable<bool>(auto);
    map['note'] = Variable<String>(note);
    map['at_most'] = Variable<bool>(atMost);
    map['gap_nudge'] = Variable<bool>(gapNudge);
    map['source'] = Variable<String>(source);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    map['updated_at_utc'] = Variable<String>(updatedAtUtc);
    return map;
  }

  HabitsCompanion toCompanion(bool nullToAbsent) {
    return HabitsCompanion(
      id: Value(id),
      name: Value(name),
      kind: Value(kind),
      goal: goal == null && nullToAbsent ? const Value.absent() : Value(goal),
      unit: unit == null && nullToAbsent ? const Value.absent() : Value(unit),
      weekdays: Value(weekdays),
      reminderMinutes: reminderMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(reminderMinutes),
      timeZone: timeZone == null && nullToAbsent
          ? const Value.absent()
          : Value(timeZone),
      reminderEveryMinutes: reminderEveryMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(reminderEveryMinutes),
      reminderUntilMinutes: reminderUntilMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(reminderUntilMinutes),
      auto: Value(auto),
      note: Value(note),
      atMost: Value(atMost),
      gapNudge: Value(gapNudge),
      source: Value(source),
      createdAtUtc: Value(createdAtUtc),
      updatedAtUtc: Value(updatedAtUtc),
    );
  }

  factory Habit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Habit(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      goal: serializer.fromJson<int?>(json['goal']),
      unit: serializer.fromJson<String?>(json['unit']),
      weekdays: serializer.fromJson<String>(json['weekdays']),
      reminderMinutes: serializer.fromJson<int?>(json['reminderMinutes']),
      timeZone: serializer.fromJson<String?>(json['timeZone']),
      reminderEveryMinutes: serializer.fromJson<int?>(
        json['reminderEveryMinutes'],
      ),
      reminderUntilMinutes: serializer.fromJson<int?>(
        json['reminderUntilMinutes'],
      ),
      auto: serializer.fromJson<bool>(json['auto']),
      note: serializer.fromJson<String>(json['note']),
      atMost: serializer.fromJson<bool>(json['atMost']),
      gapNudge: serializer.fromJson<bool>(json['gapNudge']),
      source: serializer.fromJson<String>(json['source']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      updatedAtUtc: serializer.fromJson<String>(json['updatedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'goal': serializer.toJson<int?>(goal),
      'unit': serializer.toJson<String?>(unit),
      'weekdays': serializer.toJson<String>(weekdays),
      'reminderMinutes': serializer.toJson<int?>(reminderMinutes),
      'timeZone': serializer.toJson<String?>(timeZone),
      'reminderEveryMinutes': serializer.toJson<int?>(reminderEveryMinutes),
      'reminderUntilMinutes': serializer.toJson<int?>(reminderUntilMinutes),
      'auto': serializer.toJson<bool>(auto),
      'note': serializer.toJson<String>(note),
      'atMost': serializer.toJson<bool>(atMost),
      'gapNudge': serializer.toJson<bool>(gapNudge),
      'source': serializer.toJson<String>(source),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'updatedAtUtc': serializer.toJson<String>(updatedAtUtc),
    };
  }

  Habit copyWith({
    String? id,
    String? name,
    String? kind,
    Value<int?> goal = const Value.absent(),
    Value<String?> unit = const Value.absent(),
    String? weekdays,
    Value<int?> reminderMinutes = const Value.absent(),
    Value<String?> timeZone = const Value.absent(),
    Value<int?> reminderEveryMinutes = const Value.absent(),
    Value<int?> reminderUntilMinutes = const Value.absent(),
    bool? auto,
    String? note,
    bool? atMost,
    bool? gapNudge,
    String? source,
    String? createdAtUtc,
    String? updatedAtUtc,
  }) => Habit(
    id: id ?? this.id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    goal: goal.present ? goal.value : this.goal,
    unit: unit.present ? unit.value : this.unit,
    weekdays: weekdays ?? this.weekdays,
    reminderMinutes: reminderMinutes.present
        ? reminderMinutes.value
        : this.reminderMinutes,
    timeZone: timeZone.present ? timeZone.value : this.timeZone,
    reminderEveryMinutes: reminderEveryMinutes.present
        ? reminderEveryMinutes.value
        : this.reminderEveryMinutes,
    reminderUntilMinutes: reminderUntilMinutes.present
        ? reminderUntilMinutes.value
        : this.reminderUntilMinutes,
    auto: auto ?? this.auto,
    note: note ?? this.note,
    atMost: atMost ?? this.atMost,
    gapNudge: gapNudge ?? this.gapNudge,
    source: source ?? this.source,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );
  Habit copyWithCompanion(HabitsCompanion data) {
    return Habit(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      goal: data.goal.present ? data.goal.value : this.goal,
      unit: data.unit.present ? data.unit.value : this.unit,
      weekdays: data.weekdays.present ? data.weekdays.value : this.weekdays,
      reminderMinutes: data.reminderMinutes.present
          ? data.reminderMinutes.value
          : this.reminderMinutes,
      timeZone: data.timeZone.present ? data.timeZone.value : this.timeZone,
      reminderEveryMinutes: data.reminderEveryMinutes.present
          ? data.reminderEveryMinutes.value
          : this.reminderEveryMinutes,
      reminderUntilMinutes: data.reminderUntilMinutes.present
          ? data.reminderUntilMinutes.value
          : this.reminderUntilMinutes,
      auto: data.auto.present ? data.auto.value : this.auto,
      note: data.note.present ? data.note.value : this.note,
      atMost: data.atMost.present ? data.atMost.value : this.atMost,
      gapNudge: data.gapNudge.present ? data.gapNudge.value : this.gapNudge,
      source: data.source.present ? data.source.value : this.source,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      updatedAtUtc: data.updatedAtUtc.present
          ? data.updatedAtUtc.value
          : this.updatedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Habit(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('goal: $goal, ')
          ..write('unit: $unit, ')
          ..write('weekdays: $weekdays, ')
          ..write('reminderMinutes: $reminderMinutes, ')
          ..write('timeZone: $timeZone, ')
          ..write('reminderEveryMinutes: $reminderEveryMinutes, ')
          ..write('reminderUntilMinutes: $reminderUntilMinutes, ')
          ..write('auto: $auto, ')
          ..write('note: $note, ')
          ..write('atMost: $atMost, ')
          ..write('gapNudge: $gapNudge, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    kind,
    goal,
    unit,
    weekdays,
    reminderMinutes,
    timeZone,
    reminderEveryMinutes,
    reminderUntilMinutes,
    auto,
    note,
    atMost,
    gapNudge,
    source,
    createdAtUtc,
    updatedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Habit &&
          other.id == this.id &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.goal == this.goal &&
          other.unit == this.unit &&
          other.weekdays == this.weekdays &&
          other.reminderMinutes == this.reminderMinutes &&
          other.timeZone == this.timeZone &&
          other.reminderEveryMinutes == this.reminderEveryMinutes &&
          other.reminderUntilMinutes == this.reminderUntilMinutes &&
          other.auto == this.auto &&
          other.note == this.note &&
          other.atMost == this.atMost &&
          other.gapNudge == this.gapNudge &&
          other.source == this.source &&
          other.createdAtUtc == this.createdAtUtc &&
          other.updatedAtUtc == this.updatedAtUtc);
}

class HabitsCompanion extends UpdateCompanion<Habit> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> kind;
  final Value<int?> goal;
  final Value<String?> unit;
  final Value<String> weekdays;
  final Value<int?> reminderMinutes;
  final Value<String?> timeZone;
  final Value<int?> reminderEveryMinutes;
  final Value<int?> reminderUntilMinutes;
  final Value<bool> auto;
  final Value<String> note;
  final Value<bool> atMost;
  final Value<bool> gapNudge;
  final Value<String> source;
  final Value<String> createdAtUtc;
  final Value<String> updatedAtUtc;
  final Value<int> rowid;
  const HabitsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.goal = const Value.absent(),
    this.unit = const Value.absent(),
    this.weekdays = const Value.absent(),
    this.reminderMinutes = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.reminderEveryMinutes = const Value.absent(),
    this.reminderUntilMinutes = const Value.absent(),
    this.auto = const Value.absent(),
    this.note = const Value.absent(),
    this.atMost = const Value.absent(),
    this.gapNudge = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.updatedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitsCompanion.insert({
    required String id,
    required String name,
    required String kind,
    this.goal = const Value.absent(),
    this.unit = const Value.absent(),
    this.weekdays = const Value.absent(),
    this.reminderMinutes = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.reminderEveryMinutes = const Value.absent(),
    this.reminderUntilMinutes = const Value.absent(),
    this.auto = const Value.absent(),
    this.note = const Value.absent(),
    this.atMost = const Value.absent(),
    this.gapNudge = const Value.absent(),
    this.source = const Value.absent(),
    required String createdAtUtc,
    required String updatedAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       kind = Value(kind),
       createdAtUtc = Value(createdAtUtc),
       updatedAtUtc = Value(updatedAtUtc);
  static Insertable<Habit> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<int>? goal,
    Expression<String>? unit,
    Expression<String>? weekdays,
    Expression<int>? reminderMinutes,
    Expression<String>? timeZone,
    Expression<int>? reminderEveryMinutes,
    Expression<int>? reminderUntilMinutes,
    Expression<bool>? auto,
    Expression<String>? note,
    Expression<bool>? atMost,
    Expression<bool>? gapNudge,
    Expression<String>? source,
    Expression<String>? createdAtUtc,
    Expression<String>? updatedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (goal != null) 'goal': goal,
      if (unit != null) 'unit': unit,
      if (weekdays != null) 'weekdays': weekdays,
      if (reminderMinutes != null) 'reminder_minutes': reminderMinutes,
      if (timeZone != null) 'time_zone': timeZone,
      if (reminderEveryMinutes != null)
        'reminder_every_minutes': reminderEveryMinutes,
      if (reminderUntilMinutes != null)
        'reminder_until_minutes': reminderUntilMinutes,
      if (auto != null) 'auto': auto,
      if (note != null) 'note': note,
      if (atMost != null) 'at_most': atMost,
      if (gapNudge != null) 'gap_nudge': gapNudge,
      if (source != null) 'source': source,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (updatedAtUtc != null) 'updated_at_utc': updatedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? kind,
    Value<int?>? goal,
    Value<String?>? unit,
    Value<String>? weekdays,
    Value<int?>? reminderMinutes,
    Value<String?>? timeZone,
    Value<int?>? reminderEveryMinutes,
    Value<int?>? reminderUntilMinutes,
    Value<bool>? auto,
    Value<String>? note,
    Value<bool>? atMost,
    Value<bool>? gapNudge,
    Value<String>? source,
    Value<String>? createdAtUtc,
    Value<String>? updatedAtUtc,
    Value<int>? rowid,
  }) {
    return HabitsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      goal: goal ?? this.goal,
      unit: unit ?? this.unit,
      weekdays: weekdays ?? this.weekdays,
      reminderMinutes: reminderMinutes ?? this.reminderMinutes,
      timeZone: timeZone ?? this.timeZone,
      reminderEveryMinutes: reminderEveryMinutes ?? this.reminderEveryMinutes,
      reminderUntilMinutes: reminderUntilMinutes ?? this.reminderUntilMinutes,
      auto: auto ?? this.auto,
      note: note ?? this.note,
      atMost: atMost ?? this.atMost,
      gapNudge: gapNudge ?? this.gapNudge,
      source: source ?? this.source,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (goal.present) {
      map['goal'] = Variable<int>(goal.value);
    }
    if (unit.present) {
      map['unit'] = Variable<String>(unit.value);
    }
    if (weekdays.present) {
      map['weekdays'] = Variable<String>(weekdays.value);
    }
    if (reminderMinutes.present) {
      map['reminder_minutes'] = Variable<int>(reminderMinutes.value);
    }
    if (timeZone.present) {
      map['time_zone'] = Variable<String>(timeZone.value);
    }
    if (reminderEveryMinutes.present) {
      map['reminder_every_minutes'] = Variable<int>(reminderEveryMinutes.value);
    }
    if (reminderUntilMinutes.present) {
      map['reminder_until_minutes'] = Variable<int>(reminderUntilMinutes.value);
    }
    if (auto.present) {
      map['auto'] = Variable<bool>(auto.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (atMost.present) {
      map['at_most'] = Variable<bool>(atMost.value);
    }
    if (gapNudge.present) {
      map['gap_nudge'] = Variable<bool>(gapNudge.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (updatedAtUtc.present) {
      map['updated_at_utc'] = Variable<String>(updatedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HabitsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('goal: $goal, ')
          ..write('unit: $unit, ')
          ..write('weekdays: $weekdays, ')
          ..write('reminderMinutes: $reminderMinutes, ')
          ..write('timeZone: $timeZone, ')
          ..write('reminderEveryMinutes: $reminderEveryMinutes, ')
          ..write('reminderUntilMinutes: $reminderUntilMinutes, ')
          ..write('auto: $auto, ')
          ..write('note: $note, ')
          ..write('atMost: $atMost, ')
          ..write('gapNudge: $gapNudge, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitStepsTable extends HabitSteps
    with TableInfo<$HabitStepsTable, HabitStep> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitStepsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [habitId, position, body];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_steps';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitStep> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {habitId, position};
  @override
  HabitStep map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitStep(
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
    );
  }

  @override
  $HabitStepsTable createAlias(String alias) {
    return $HabitStepsTable(attachedDatabase, alias);
  }
}

class HabitStep extends DataClass implements Insertable<HabitStep> {
  final String habitId;
  final int position;
  final String body;
  const HabitStep({
    required this.habitId,
    required this.position,
    required this.body,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['habit_id'] = Variable<String>(habitId);
    map['position'] = Variable<int>(position);
    map['body'] = Variable<String>(body);
    return map;
  }

  HabitStepsCompanion toCompanion(bool nullToAbsent) {
    return HabitStepsCompanion(
      habitId: Value(habitId),
      position: Value(position),
      body: Value(body),
    );
  }

  factory HabitStep.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitStep(
      habitId: serializer.fromJson<String>(json['habitId']),
      position: serializer.fromJson<int>(json['position']),
      body: serializer.fromJson<String>(json['body']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'habitId': serializer.toJson<String>(habitId),
      'position': serializer.toJson<int>(position),
      'body': serializer.toJson<String>(body),
    };
  }

  HabitStep copyWith({String? habitId, int? position, String? body}) =>
      HabitStep(
        habitId: habitId ?? this.habitId,
        position: position ?? this.position,
        body: body ?? this.body,
      );
  HabitStep copyWithCompanion(HabitStepsCompanion data) {
    return HabitStep(
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      position: data.position.present ? data.position.value : this.position,
      body: data.body.present ? data.body.value : this.body,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitStep(')
          ..write('habitId: $habitId, ')
          ..write('position: $position, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(habitId, position, body);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitStep &&
          other.habitId == this.habitId &&
          other.position == this.position &&
          other.body == this.body);
}

class HabitStepsCompanion extends UpdateCompanion<HabitStep> {
  final Value<String> habitId;
  final Value<int> position;
  final Value<String> body;
  final Value<int> rowid;
  const HabitStepsCompanion({
    this.habitId = const Value.absent(),
    this.position = const Value.absent(),
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitStepsCompanion.insert({
    required String habitId,
    required int position,
    required String body,
    this.rowid = const Value.absent(),
  }) : habitId = Value(habitId),
       position = Value(position),
       body = Value(body);
  static Insertable<HabitStep> custom({
    Expression<String>? habitId,
    Expression<int>? position,
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (habitId != null) 'habit_id': habitId,
      if (position != null) 'position': position,
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitStepsCompanion copyWith({
    Value<String>? habitId,
    Value<int>? position,
    Value<String>? body,
    Value<int>? rowid,
  }) {
    return HabitStepsCompanion(
      habitId: habitId ?? this.habitId,
      position: position ?? this.position,
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HabitStepsCompanion(')
          ..write('habitId: $habitId, ')
          ..write('position: $position, ')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitEntriesTable extends HabitEntries
    with TableInfo<$HabitEntriesTable, HabitEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<int> value = GeneratedColumn<int>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _doneStepsMeta = const VerificationMeta(
    'doneSteps',
  );
  @override
  late final GeneratedColumn<String> doneSteps = GeneratedColumn<String>(
    'done_steps',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _atUtcMeta = const VerificationMeta('atUtc');
  @override
  late final GeneratedColumn<String> atUtc = GeneratedColumn<String>(
    'at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [habitId, day, value, doneSteps, atUtc];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    }
    if (data.containsKey('done_steps')) {
      context.handle(
        _doneStepsMeta,
        doneSteps.isAcceptableOrUnknown(data['done_steps']!, _doneStepsMeta),
      );
    }
    if (data.containsKey('at_utc')) {
      context.handle(
        _atUtcMeta,
        atUtc.isAcceptableOrUnknown(data['at_utc']!, _atUtcMeta),
      );
    } else if (isInserting) {
      context.missing(_atUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {habitId, day};
  @override
  HabitEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitEntry(
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}value'],
      )!,
      doneSteps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}done_steps'],
      ),
      atUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}at_utc'],
      )!,
    );
  }

  @override
  $HabitEntriesTable createAlias(String alias) {
    return $HabitEntriesTable(attachedDatabase, alias);
  }
}

class HabitEntry extends DataClass implements Insertable<HabitEntry> {
  final String habitId;
  final String day;
  final int value;
  final String? doneSteps;
  final String atUtc;
  const HabitEntry({
    required this.habitId,
    required this.day,
    required this.value,
    this.doneSteps,
    required this.atUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['habit_id'] = Variable<String>(habitId);
    map['day'] = Variable<String>(day);
    map['value'] = Variable<int>(value);
    if (!nullToAbsent || doneSteps != null) {
      map['done_steps'] = Variable<String>(doneSteps);
    }
    map['at_utc'] = Variable<String>(atUtc);
    return map;
  }

  HabitEntriesCompanion toCompanion(bool nullToAbsent) {
    return HabitEntriesCompanion(
      habitId: Value(habitId),
      day: Value(day),
      value: Value(value),
      doneSteps: doneSteps == null && nullToAbsent
          ? const Value.absent()
          : Value(doneSteps),
      atUtc: Value(atUtc),
    );
  }

  factory HabitEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitEntry(
      habitId: serializer.fromJson<String>(json['habitId']),
      day: serializer.fromJson<String>(json['day']),
      value: serializer.fromJson<int>(json['value']),
      doneSteps: serializer.fromJson<String?>(json['doneSteps']),
      atUtc: serializer.fromJson<String>(json['atUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'habitId': serializer.toJson<String>(habitId),
      'day': serializer.toJson<String>(day),
      'value': serializer.toJson<int>(value),
      'doneSteps': serializer.toJson<String?>(doneSteps),
      'atUtc': serializer.toJson<String>(atUtc),
    };
  }

  HabitEntry copyWith({
    String? habitId,
    String? day,
    int? value,
    Value<String?> doneSteps = const Value.absent(),
    String? atUtc,
  }) => HabitEntry(
    habitId: habitId ?? this.habitId,
    day: day ?? this.day,
    value: value ?? this.value,
    doneSteps: doneSteps.present ? doneSteps.value : this.doneSteps,
    atUtc: atUtc ?? this.atUtc,
  );
  HabitEntry copyWithCompanion(HabitEntriesCompanion data) {
    return HabitEntry(
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      day: data.day.present ? data.day.value : this.day,
      value: data.value.present ? data.value.value : this.value,
      doneSteps: data.doneSteps.present ? data.doneSteps.value : this.doneSteps,
      atUtc: data.atUtc.present ? data.atUtc.value : this.atUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitEntry(')
          ..write('habitId: $habitId, ')
          ..write('day: $day, ')
          ..write('value: $value, ')
          ..write('doneSteps: $doneSteps, ')
          ..write('atUtc: $atUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(habitId, day, value, doneSteps, atUtc);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitEntry &&
          other.habitId == this.habitId &&
          other.day == this.day &&
          other.value == this.value &&
          other.doneSteps == this.doneSteps &&
          other.atUtc == this.atUtc);
}

class HabitEntriesCompanion extends UpdateCompanion<HabitEntry> {
  final Value<String> habitId;
  final Value<String> day;
  final Value<int> value;
  final Value<String?> doneSteps;
  final Value<String> atUtc;
  final Value<int> rowid;
  const HabitEntriesCompanion({
    this.habitId = const Value.absent(),
    this.day = const Value.absent(),
    this.value = const Value.absent(),
    this.doneSteps = const Value.absent(),
    this.atUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitEntriesCompanion.insert({
    required String habitId,
    required String day,
    this.value = const Value.absent(),
    this.doneSteps = const Value.absent(),
    required String atUtc,
    this.rowid = const Value.absent(),
  }) : habitId = Value(habitId),
       day = Value(day),
       atUtc = Value(atUtc);
  static Insertable<HabitEntry> custom({
    Expression<String>? habitId,
    Expression<String>? day,
    Expression<int>? value,
    Expression<String>? doneSteps,
    Expression<String>? atUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (habitId != null) 'habit_id': habitId,
      if (day != null) 'day': day,
      if (value != null) 'value': value,
      if (doneSteps != null) 'done_steps': doneSteps,
      if (atUtc != null) 'at_utc': atUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitEntriesCompanion copyWith({
    Value<String>? habitId,
    Value<String>? day,
    Value<int>? value,
    Value<String?>? doneSteps,
    Value<String>? atUtc,
    Value<int>? rowid,
  }) {
    return HabitEntriesCompanion(
      habitId: habitId ?? this.habitId,
      day: day ?? this.day,
      value: value ?? this.value,
      doneSteps: doneSteps ?? this.doneSteps,
      atUtc: atUtc ?? this.atUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (value.present) {
      map['value'] = Variable<int>(value.value);
    }
    if (doneSteps.present) {
      map['done_steps'] = Variable<String>(doneSteps.value);
    }
    if (atUtc.present) {
      map['at_utc'] = Variable<String>(atUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HabitEntriesCompanion(')
          ..write('habitId: $habitId, ')
          ..write('day: $day, ')
          ..write('value: $value, ')
          ..write('doneSteps: $doneSteps, ')
          ..write('atUtc: $atUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MealsTable extends Meals with TableInfo<$MealsTable, Meal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MealsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mealTypeMeta = const VerificationMeta(
    'mealType',
  );
  @override
  late final GeneratedColumn<String> mealType = GeneratedColumn<String>(
    'meal_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtUtcMeta = const VerificationMeta(
    'updatedAtUtc',
  );
  @override
  late final GeneratedColumn<String> updatedAtUtc = GeneratedColumn<String>(
    'updated_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    day,
    mealType,
    note,
    source,
    createdAtUtc,
    updatedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meals';
  @override
  VerificationContext validateIntegrity(
    Insertable<Meal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('meal_type')) {
      context.handle(
        _mealTypeMeta,
        mealType.isAcceptableOrUnknown(data['meal_type']!, _mealTypeMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('updated_at_utc')) {
      context.handle(
        _updatedAtUtcMeta,
        updatedAtUtc.isAcceptableOrUnknown(
          data['updated_at_utc']!,
          _updatedAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Meal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Meal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      mealType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meal_type'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      updatedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at_utc'],
      )!,
    );
  }

  @override
  $MealsTable createAlias(String alias) {
    return $MealsTable(attachedDatabase, alias);
  }
}

class Meal extends DataClass implements Insertable<Meal> {
  final String id;
  final String day;

  /// 'Breakfast', 'Lunch', 'Dinner', 'Snack' or free text.
  final String mealType;
  final String note;

  /// 'user', 'aurora' or 'photo'.
  final String source;
  final String createdAtUtc;
  final String updatedAtUtc;
  const Meal({
    required this.id,
    required this.day,
    required this.mealType,
    required this.note,
    required this.source,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['day'] = Variable<String>(day);
    map['meal_type'] = Variable<String>(mealType);
    map['note'] = Variable<String>(note);
    map['source'] = Variable<String>(source);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    map['updated_at_utc'] = Variable<String>(updatedAtUtc);
    return map;
  }

  MealsCompanion toCompanion(bool nullToAbsent) {
    return MealsCompanion(
      id: Value(id),
      day: Value(day),
      mealType: Value(mealType),
      note: Value(note),
      source: Value(source),
      createdAtUtc: Value(createdAtUtc),
      updatedAtUtc: Value(updatedAtUtc),
    );
  }

  factory Meal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Meal(
      id: serializer.fromJson<String>(json['id']),
      day: serializer.fromJson<String>(json['day']),
      mealType: serializer.fromJson<String>(json['mealType']),
      note: serializer.fromJson<String>(json['note']),
      source: serializer.fromJson<String>(json['source']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      updatedAtUtc: serializer.fromJson<String>(json['updatedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'day': serializer.toJson<String>(day),
      'mealType': serializer.toJson<String>(mealType),
      'note': serializer.toJson<String>(note),
      'source': serializer.toJson<String>(source),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'updatedAtUtc': serializer.toJson<String>(updatedAtUtc),
    };
  }

  Meal copyWith({
    String? id,
    String? day,
    String? mealType,
    String? note,
    String? source,
    String? createdAtUtc,
    String? updatedAtUtc,
  }) => Meal(
    id: id ?? this.id,
    day: day ?? this.day,
    mealType: mealType ?? this.mealType,
    note: note ?? this.note,
    source: source ?? this.source,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );
  Meal copyWithCompanion(MealsCompanion data) {
    return Meal(
      id: data.id.present ? data.id.value : this.id,
      day: data.day.present ? data.day.value : this.day,
      mealType: data.mealType.present ? data.mealType.value : this.mealType,
      note: data.note.present ? data.note.value : this.note,
      source: data.source.present ? data.source.value : this.source,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      updatedAtUtc: data.updatedAtUtc.present
          ? data.updatedAtUtc.value
          : this.updatedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Meal(')
          ..write('id: $id, ')
          ..write('day: $day, ')
          ..write('mealType: $mealType, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, day, mealType, note, source, createdAtUtc, updatedAtUtc);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Meal &&
          other.id == this.id &&
          other.day == this.day &&
          other.mealType == this.mealType &&
          other.note == this.note &&
          other.source == this.source &&
          other.createdAtUtc == this.createdAtUtc &&
          other.updatedAtUtc == this.updatedAtUtc);
}

class MealsCompanion extends UpdateCompanion<Meal> {
  final Value<String> id;
  final Value<String> day;
  final Value<String> mealType;
  final Value<String> note;
  final Value<String> source;
  final Value<String> createdAtUtc;
  final Value<String> updatedAtUtc;
  final Value<int> rowid;
  const MealsCompanion({
    this.id = const Value.absent(),
    this.day = const Value.absent(),
    this.mealType = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.updatedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MealsCompanion.insert({
    required String id,
    required String day,
    this.mealType = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    required String createdAtUtc,
    required String updatedAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       day = Value(day),
       createdAtUtc = Value(createdAtUtc),
       updatedAtUtc = Value(updatedAtUtc);
  static Insertable<Meal> custom({
    Expression<String>? id,
    Expression<String>? day,
    Expression<String>? mealType,
    Expression<String>? note,
    Expression<String>? source,
    Expression<String>? createdAtUtc,
    Expression<String>? updatedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (day != null) 'day': day,
      if (mealType != null) 'meal_type': mealType,
      if (note != null) 'note': note,
      if (source != null) 'source': source,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (updatedAtUtc != null) 'updated_at_utc': updatedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MealsCompanion copyWith({
    Value<String>? id,
    Value<String>? day,
    Value<String>? mealType,
    Value<String>? note,
    Value<String>? source,
    Value<String>? createdAtUtc,
    Value<String>? updatedAtUtc,
    Value<int>? rowid,
  }) {
    return MealsCompanion(
      id: id ?? this.id,
      day: day ?? this.day,
      mealType: mealType ?? this.mealType,
      note: note ?? this.note,
      source: source ?? this.source,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (mealType.present) {
      map['meal_type'] = Variable<String>(mealType.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (updatedAtUtc.present) {
      map['updated_at_utc'] = Variable<String>(updatedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MealsCompanion(')
          ..write('id: $id, ')
          ..write('day: $day, ')
          ..write('mealType: $mealType, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MealItemsTable extends MealItems
    with TableInfo<$MealItemsTable, MealItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MealItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mealIdMeta = const VerificationMeta('mealId');
  @override
  late final GeneratedColumn<String> mealId = GeneratedColumn<String>(
    'meal_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES meals (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kcalMeta = const VerificationMeta('kcal');
  @override
  late final GeneratedColumn<int> kcal = GeneratedColumn<int>(
    'kcal',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _proteinGMeta = const VerificationMeta(
    'proteinG',
  );
  @override
  late final GeneratedColumn<double> proteinG = GeneratedColumn<double>(
    'protein_g',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _carbsGMeta = const VerificationMeta('carbsG');
  @override
  late final GeneratedColumn<double> carbsG = GeneratedColumn<double>(
    'carbs_g',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fatGMeta = const VerificationMeta('fatG');
  @override
  late final GeneratedColumn<double> fatG = GeneratedColumn<double>(
    'fat_g',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _servingsMeta = const VerificationMeta(
    'servings',
  );
  @override
  late final GeneratedColumn<double> servings = GeneratedColumn<double>(
    'servings',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    mealId,
    name,
    kcal,
    proteinG,
    carbsG,
    fatG,
    servings,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meal_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<MealItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('meal_id')) {
      context.handle(
        _mealIdMeta,
        mealId.isAcceptableOrUnknown(data['meal_id']!, _mealIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mealIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kcal')) {
      context.handle(
        _kcalMeta,
        kcal.isAcceptableOrUnknown(data['kcal']!, _kcalMeta),
      );
    }
    if (data.containsKey('protein_g')) {
      context.handle(
        _proteinGMeta,
        proteinG.isAcceptableOrUnknown(data['protein_g']!, _proteinGMeta),
      );
    }
    if (data.containsKey('carbs_g')) {
      context.handle(
        _carbsGMeta,
        carbsG.isAcceptableOrUnknown(data['carbs_g']!, _carbsGMeta),
      );
    }
    if (data.containsKey('fat_g')) {
      context.handle(
        _fatGMeta,
        fatG.isAcceptableOrUnknown(data['fat_g']!, _fatGMeta),
      );
    }
    if (data.containsKey('servings')) {
      context.handle(
        _servingsMeta,
        servings.isAcceptableOrUnknown(data['servings']!, _servingsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MealItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MealItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      mealId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meal_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kcal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}kcal'],
      )!,
      proteinG: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}protein_g'],
      )!,
      carbsG: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}carbs_g'],
      )!,
      fatG: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fat_g'],
      )!,
      servings: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}servings'],
      )!,
    );
  }

  @override
  $MealItemsTable createAlias(String alias) {
    return $MealItemsTable(attachedDatabase, alias);
  }
}

class MealItem extends DataClass implements Insertable<MealItem> {
  final String id;
  final String mealId;
  final String name;

  /// Per-serving nutrition. kcal is whole calories; macros are grams.
  final int kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double servings;
  const MealItem({
    required this.id,
    required this.mealId,
    required this.name,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.servings,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['meal_id'] = Variable<String>(mealId);
    map['name'] = Variable<String>(name);
    map['kcal'] = Variable<int>(kcal);
    map['protein_g'] = Variable<double>(proteinG);
    map['carbs_g'] = Variable<double>(carbsG);
    map['fat_g'] = Variable<double>(fatG);
    map['servings'] = Variable<double>(servings);
    return map;
  }

  MealItemsCompanion toCompanion(bool nullToAbsent) {
    return MealItemsCompanion(
      id: Value(id),
      mealId: Value(mealId),
      name: Value(name),
      kcal: Value(kcal),
      proteinG: Value(proteinG),
      carbsG: Value(carbsG),
      fatG: Value(fatG),
      servings: Value(servings),
    );
  }

  factory MealItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MealItem(
      id: serializer.fromJson<String>(json['id']),
      mealId: serializer.fromJson<String>(json['mealId']),
      name: serializer.fromJson<String>(json['name']),
      kcal: serializer.fromJson<int>(json['kcal']),
      proteinG: serializer.fromJson<double>(json['proteinG']),
      carbsG: serializer.fromJson<double>(json['carbsG']),
      fatG: serializer.fromJson<double>(json['fatG']),
      servings: serializer.fromJson<double>(json['servings']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'mealId': serializer.toJson<String>(mealId),
      'name': serializer.toJson<String>(name),
      'kcal': serializer.toJson<int>(kcal),
      'proteinG': serializer.toJson<double>(proteinG),
      'carbsG': serializer.toJson<double>(carbsG),
      'fatG': serializer.toJson<double>(fatG),
      'servings': serializer.toJson<double>(servings),
    };
  }

  MealItem copyWith({
    String? id,
    String? mealId,
    String? name,
    int? kcal,
    double? proteinG,
    double? carbsG,
    double? fatG,
    double? servings,
  }) => MealItem(
    id: id ?? this.id,
    mealId: mealId ?? this.mealId,
    name: name ?? this.name,
    kcal: kcal ?? this.kcal,
    proteinG: proteinG ?? this.proteinG,
    carbsG: carbsG ?? this.carbsG,
    fatG: fatG ?? this.fatG,
    servings: servings ?? this.servings,
  );
  MealItem copyWithCompanion(MealItemsCompanion data) {
    return MealItem(
      id: data.id.present ? data.id.value : this.id,
      mealId: data.mealId.present ? data.mealId.value : this.mealId,
      name: data.name.present ? data.name.value : this.name,
      kcal: data.kcal.present ? data.kcal.value : this.kcal,
      proteinG: data.proteinG.present ? data.proteinG.value : this.proteinG,
      carbsG: data.carbsG.present ? data.carbsG.value : this.carbsG,
      fatG: data.fatG.present ? data.fatG.value : this.fatG,
      servings: data.servings.present ? data.servings.value : this.servings,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MealItem(')
          ..write('id: $id, ')
          ..write('mealId: $mealId, ')
          ..write('name: $name, ')
          ..write('kcal: $kcal, ')
          ..write('proteinG: $proteinG, ')
          ..write('carbsG: $carbsG, ')
          ..write('fatG: $fatG, ')
          ..write('servings: $servings')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, mealId, name, kcal, proteinG, carbsG, fatG, servings);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MealItem &&
          other.id == this.id &&
          other.mealId == this.mealId &&
          other.name == this.name &&
          other.kcal == this.kcal &&
          other.proteinG == this.proteinG &&
          other.carbsG == this.carbsG &&
          other.fatG == this.fatG &&
          other.servings == this.servings);
}

class MealItemsCompanion extends UpdateCompanion<MealItem> {
  final Value<String> id;
  final Value<String> mealId;
  final Value<String> name;
  final Value<int> kcal;
  final Value<double> proteinG;
  final Value<double> carbsG;
  final Value<double> fatG;
  final Value<double> servings;
  final Value<int> rowid;
  const MealItemsCompanion({
    this.id = const Value.absent(),
    this.mealId = const Value.absent(),
    this.name = const Value.absent(),
    this.kcal = const Value.absent(),
    this.proteinG = const Value.absent(),
    this.carbsG = const Value.absent(),
    this.fatG = const Value.absent(),
    this.servings = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MealItemsCompanion.insert({
    required String id,
    required String mealId,
    required String name,
    this.kcal = const Value.absent(),
    this.proteinG = const Value.absent(),
    this.carbsG = const Value.absent(),
    this.fatG = const Value.absent(),
    this.servings = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       mealId = Value(mealId),
       name = Value(name);
  static Insertable<MealItem> custom({
    Expression<String>? id,
    Expression<String>? mealId,
    Expression<String>? name,
    Expression<int>? kcal,
    Expression<double>? proteinG,
    Expression<double>? carbsG,
    Expression<double>? fatG,
    Expression<double>? servings,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (mealId != null) 'meal_id': mealId,
      if (name != null) 'name': name,
      if (kcal != null) 'kcal': kcal,
      if (proteinG != null) 'protein_g': proteinG,
      if (carbsG != null) 'carbs_g': carbsG,
      if (fatG != null) 'fat_g': fatG,
      if (servings != null) 'servings': servings,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MealItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? mealId,
    Value<String>? name,
    Value<int>? kcal,
    Value<double>? proteinG,
    Value<double>? carbsG,
    Value<double>? fatG,
    Value<double>? servings,
    Value<int>? rowid,
  }) {
    return MealItemsCompanion(
      id: id ?? this.id,
      mealId: mealId ?? this.mealId,
      name: name ?? this.name,
      kcal: kcal ?? this.kcal,
      proteinG: proteinG ?? this.proteinG,
      carbsG: carbsG ?? this.carbsG,
      fatG: fatG ?? this.fatG,
      servings: servings ?? this.servings,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (mealId.present) {
      map['meal_id'] = Variable<String>(mealId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kcal.present) {
      map['kcal'] = Variable<int>(kcal.value);
    }
    if (proteinG.present) {
      map['protein_g'] = Variable<double>(proteinG.value);
    }
    if (carbsG.present) {
      map['carbs_g'] = Variable<double>(carbsG.value);
    }
    if (fatG.present) {
      map['fat_g'] = Variable<double>(fatG.value);
    }
    if (servings.present) {
      map['servings'] = Variable<double>(servings.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MealItemsCompanion(')
          ..write('id: $id, ')
          ..write('mealId: $mealId, ')
          ..write('name: $name, ')
          ..write('kcal: $kcal, ')
          ..write('proteinG: $proteinG, ')
          ..write('carbsG: $carbsG, ')
          ..write('fatG: $fatG, ')
          ..write('servings: $servings, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, Category> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthlyLimitMinorMeta = const VerificationMeta(
    'monthlyLimitMinor',
  );
  @override
  late final GeneratedColumn<int> monthlyLimitMinor = GeneratedColumn<int>(
    'monthly_limit_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _builtinMeta = const VerificationMeta(
    'builtin',
  );
  @override
  late final GeneratedColumn<bool> builtin = GeneratedColumn<bool>(
    'builtin',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("builtin" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    kind,
    monthlyLimitMinor,
    builtin,
    position,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<Category> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('monthly_limit_minor')) {
      context.handle(
        _monthlyLimitMinorMeta,
        monthlyLimitMinor.isAcceptableOrUnknown(
          data['monthly_limit_minor']!,
          _monthlyLimitMinorMeta,
        ),
      );
    }
    if (data.containsKey('builtin')) {
      context.handle(
        _builtinMeta,
        builtin.isAcceptableOrUnknown(data['builtin']!, _builtinMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Category map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Category(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      monthlyLimitMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}monthly_limit_minor'],
      ),
      builtin: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}builtin'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class Category extends DataClass implements Insertable<Category> {
  final String id;
  final String name;

  /// 'expense' or 'income'.
  final String kind;

  /// Optional monthly limit in minor units. Only expense categories use it.
  final int? monthlyLimitMinor;

  /// True for the seeded categories, false for ones the user made.
  final bool builtin;
  final int position;
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    this.monthlyLimitMinor,
    required this.builtin,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || monthlyLimitMinor != null) {
      map['monthly_limit_minor'] = Variable<int>(monthlyLimitMinor);
    }
    map['builtin'] = Variable<bool>(builtin);
    map['position'] = Variable<int>(position);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      id: Value(id),
      name: Value(name),
      kind: Value(kind),
      monthlyLimitMinor: monthlyLimitMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(monthlyLimitMinor),
      builtin: Value(builtin),
      position: Value(position),
    );
  }

  factory Category.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Category(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      monthlyLimitMinor: serializer.fromJson<int?>(json['monthlyLimitMinor']),
      builtin: serializer.fromJson<bool>(json['builtin']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'monthlyLimitMinor': serializer.toJson<int?>(monthlyLimitMinor),
      'builtin': serializer.toJson<bool>(builtin),
      'position': serializer.toJson<int>(position),
    };
  }

  Category copyWith({
    String? id,
    String? name,
    String? kind,
    Value<int?> monthlyLimitMinor = const Value.absent(),
    bool? builtin,
    int? position,
  }) => Category(
    id: id ?? this.id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    monthlyLimitMinor: monthlyLimitMinor.present
        ? monthlyLimitMinor.value
        : this.monthlyLimitMinor,
    builtin: builtin ?? this.builtin,
    position: position ?? this.position,
  );
  Category copyWithCompanion(CategoriesCompanion data) {
    return Category(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      monthlyLimitMinor: data.monthlyLimitMinor.present
          ? data.monthlyLimitMinor.value
          : this.monthlyLimitMinor,
      builtin: data.builtin.present ? data.builtin.value : this.builtin,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Category(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('monthlyLimitMinor: $monthlyLimitMinor, ')
          ..write('builtin: $builtin, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, kind, monthlyLimitMinor, builtin, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Category &&
          other.id == this.id &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.monthlyLimitMinor == this.monthlyLimitMinor &&
          other.builtin == this.builtin &&
          other.position == this.position);
}

class CategoriesCompanion extends UpdateCompanion<Category> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> kind;
  final Value<int?> monthlyLimitMinor;
  final Value<bool> builtin;
  final Value<int> position;
  final Value<int> rowid;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.monthlyLimitMinor = const Value.absent(),
    this.builtin = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoriesCompanion.insert({
    required String id,
    required String name,
    required String kind,
    this.monthlyLimitMinor = const Value.absent(),
    this.builtin = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       kind = Value(kind);
  static Insertable<Category> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<int>? monthlyLimitMinor,
    Expression<bool>? builtin,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (monthlyLimitMinor != null) 'monthly_limit_minor': monthlyLimitMinor,
      if (builtin != null) 'builtin': builtin,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? kind,
    Value<int?>? monthlyLimitMinor,
    Value<bool>? builtin,
    Value<int>? position,
    Value<int>? rowid,
  }) {
    return CategoriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      monthlyLimitMinor: monthlyLimitMinor ?? this.monthlyLimitMinor,
      builtin: builtin ?? this.builtin,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (monthlyLimitMinor.present) {
      map['monthly_limit_minor'] = Variable<int>(monthlyLimitMinor.value);
    }
    if (builtin.present) {
      map['builtin'] = Variable<bool>(builtin.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('monthlyLimitMinor: $monthlyLimitMinor, ')
          ..write('builtin: $builtin, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TransactionsTable extends Transactions
    with TableInfo<$TransactionsTable, MoneyTransaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES categories (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    day,
    kind,
    amountMinor,
    categoryId,
    note,
    source,
    createdAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<MoneyTransaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MoneyTransaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MoneyTransaction(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
    );
  }

  @override
  $TransactionsTable createAlias(String alias) {
    return $TransactionsTable(attachedDatabase, alias);
  }
}

class MoneyTransaction extends DataClass
    implements Insertable<MoneyTransaction> {
  final String id;
  final String day;

  /// 'income' or 'expense'.
  final String kind;

  /// Integer minor units, always positive; [kind] says the direction.
  final int amountMinor;
  final String? categoryId;
  final String note;

  /// 'user', 'aurora', 'bill'...
  final String source;
  final String createdAtUtc;
  const MoneyTransaction({
    required this.id,
    required this.day,
    required this.kind,
    required this.amountMinor,
    this.categoryId,
    required this.note,
    required this.source,
    required this.createdAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['day'] = Variable<String>(day);
    map['kind'] = Variable<String>(kind);
    map['amount_minor'] = Variable<int>(amountMinor);
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<String>(categoryId);
    }
    map['note'] = Variable<String>(note);
    map['source'] = Variable<String>(source);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    return map;
  }

  TransactionsCompanion toCompanion(bool nullToAbsent) {
    return TransactionsCompanion(
      id: Value(id),
      day: Value(day),
      kind: Value(kind),
      amountMinor: Value(amountMinor),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      note: Value(note),
      source: Value(source),
      createdAtUtc: Value(createdAtUtc),
    );
  }

  factory MoneyTransaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MoneyTransaction(
      id: serializer.fromJson<String>(json['id']),
      day: serializer.fromJson<String>(json['day']),
      kind: serializer.fromJson<String>(json['kind']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      categoryId: serializer.fromJson<String?>(json['categoryId']),
      note: serializer.fromJson<String>(json['note']),
      source: serializer.fromJson<String>(json['source']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'day': serializer.toJson<String>(day),
      'kind': serializer.toJson<String>(kind),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'categoryId': serializer.toJson<String?>(categoryId),
      'note': serializer.toJson<String>(note),
      'source': serializer.toJson<String>(source),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
    };
  }

  MoneyTransaction copyWith({
    String? id,
    String? day,
    String? kind,
    int? amountMinor,
    Value<String?> categoryId = const Value.absent(),
    String? note,
    String? source,
    String? createdAtUtc,
  }) => MoneyTransaction(
    id: id ?? this.id,
    day: day ?? this.day,
    kind: kind ?? this.kind,
    amountMinor: amountMinor ?? this.amountMinor,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    note: note ?? this.note,
    source: source ?? this.source,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
  );
  MoneyTransaction copyWithCompanion(TransactionsCompanion data) {
    return MoneyTransaction(
      id: data.id.present ? data.id.value : this.id,
      day: data.day.present ? data.day.value : this.day,
      kind: data.kind.present ? data.kind.value : this.kind,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      note: data.note.present ? data.note.value : this.note,
      source: data.source.present ? data.source.value : this.source,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MoneyTransaction(')
          ..write('id: $id, ')
          ..write('day: $day, ')
          ..write('kind: $kind, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    day,
    kind,
    amountMinor,
    categoryId,
    note,
    source,
    createdAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MoneyTransaction &&
          other.id == this.id &&
          other.day == this.day &&
          other.kind == this.kind &&
          other.amountMinor == this.amountMinor &&
          other.categoryId == this.categoryId &&
          other.note == this.note &&
          other.source == this.source &&
          other.createdAtUtc == this.createdAtUtc);
}

class TransactionsCompanion extends UpdateCompanion<MoneyTransaction> {
  final Value<String> id;
  final Value<String> day;
  final Value<String> kind;
  final Value<int> amountMinor;
  final Value<String?> categoryId;
  final Value<String> note;
  final Value<String> source;
  final Value<String> createdAtUtc;
  final Value<int> rowid;
  const TransactionsCompanion({
    this.id = const Value.absent(),
    this.day = const Value.absent(),
    this.kind = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionsCompanion.insert({
    required String id,
    required String day,
    required String kind,
    required int amountMinor,
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    required String createdAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       day = Value(day),
       kind = Value(kind),
       amountMinor = Value(amountMinor),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<MoneyTransaction> custom({
    Expression<String>? id,
    Expression<String>? day,
    Expression<String>? kind,
    Expression<int>? amountMinor,
    Expression<String>? categoryId,
    Expression<String>? note,
    Expression<String>? source,
    Expression<String>? createdAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (day != null) 'day': day,
      if (kind != null) 'kind': kind,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (categoryId != null) 'category_id': categoryId,
      if (note != null) 'note': note,
      if (source != null) 'source': source,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? day,
    Value<String>? kind,
    Value<int>? amountMinor,
    Value<String?>? categoryId,
    Value<String>? note,
    Value<String>? source,
    Value<String>? createdAtUtc,
    Value<int>? rowid,
  }) {
    return TransactionsCompanion(
      id: id ?? this.id,
      day: day ?? this.day,
      kind: kind ?? this.kind,
      amountMinor: amountMinor ?? this.amountMinor,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      source: source ?? this.source,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionsCompanion(')
          ..write('id: $id, ')
          ..write('day: $day, ')
          ..write('kind: $kind, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BillsTable extends Bills with TableInfo<$BillsTable, Bill> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BillsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dueDayMeta = const VerificationMeta('dueDay');
  @override
  late final GeneratedColumn<String> dueDay = GeneratedColumn<String>(
    'due_day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _settledMeta = const VerificationMeta(
    'settled',
  );
  @override
  late final GeneratedColumn<bool> settled = GeneratedColumn<bool>(
    'settled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("settled" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _settledAtUtcMeta = const VerificationMeta(
    'settledAtUtc',
  );
  @override
  late final GeneratedColumn<String> settledAtUtc = GeneratedColumn<String>(
    'settled_at_utc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    amountMinor,
    dueDay,
    taskId,
    settled,
    settledAtUtc,
    createdAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bills';
  @override
  VerificationContext validateIntegrity(
    Insertable<Bill> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('due_day')) {
      context.handle(
        _dueDayMeta,
        dueDay.isAcceptableOrUnknown(data['due_day']!, _dueDayMeta),
      );
    } else if (isInserting) {
      context.missing(_dueDayMeta);
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    }
    if (data.containsKey('settled')) {
      context.handle(
        _settledMeta,
        settled.isAcceptableOrUnknown(data['settled']!, _settledMeta),
      );
    }
    if (data.containsKey('settled_at_utc')) {
      context.handle(
        _settledAtUtcMeta,
        settledAtUtc.isAcceptableOrUnknown(
          data['settled_at_utc']!,
          _settledAtUtcMeta,
        ),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Bill map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Bill(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      dueDay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_day'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      ),
      settled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}settled'],
      )!,
      settledAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}settled_at_utc'],
      ),
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
    );
  }

  @override
  $BillsTable createAlias(String alias) {
    return $BillsTable(attachedDatabase, alias);
  }
}

class Bill extends DataClass implements Insertable<Bill> {
  final String id;
  final String title;
  final int amountMinor;
  final String dueDay;

  /// The task that pays this bill, if any.
  final String? taskId;
  final bool settled;
  final String? settledAtUtc;
  final String createdAtUtc;
  const Bill({
    required this.id,
    required this.title,
    required this.amountMinor,
    required this.dueDay,
    this.taskId,
    required this.settled,
    this.settledAtUtc,
    required this.createdAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['due_day'] = Variable<String>(dueDay);
    if (!nullToAbsent || taskId != null) {
      map['task_id'] = Variable<String>(taskId);
    }
    map['settled'] = Variable<bool>(settled);
    if (!nullToAbsent || settledAtUtc != null) {
      map['settled_at_utc'] = Variable<String>(settledAtUtc);
    }
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    return map;
  }

  BillsCompanion toCompanion(bool nullToAbsent) {
    return BillsCompanion(
      id: Value(id),
      title: Value(title),
      amountMinor: Value(amountMinor),
      dueDay: Value(dueDay),
      taskId: taskId == null && nullToAbsent
          ? const Value.absent()
          : Value(taskId),
      settled: Value(settled),
      settledAtUtc: settledAtUtc == null && nullToAbsent
          ? const Value.absent()
          : Value(settledAtUtc),
      createdAtUtc: Value(createdAtUtc),
    );
  }

  factory Bill.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Bill(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      dueDay: serializer.fromJson<String>(json['dueDay']),
      taskId: serializer.fromJson<String?>(json['taskId']),
      settled: serializer.fromJson<bool>(json['settled']),
      settledAtUtc: serializer.fromJson<String?>(json['settledAtUtc']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'dueDay': serializer.toJson<String>(dueDay),
      'taskId': serializer.toJson<String?>(taskId),
      'settled': serializer.toJson<bool>(settled),
      'settledAtUtc': serializer.toJson<String?>(settledAtUtc),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
    };
  }

  Bill copyWith({
    String? id,
    String? title,
    int? amountMinor,
    String? dueDay,
    Value<String?> taskId = const Value.absent(),
    bool? settled,
    Value<String?> settledAtUtc = const Value.absent(),
    String? createdAtUtc,
  }) => Bill(
    id: id ?? this.id,
    title: title ?? this.title,
    amountMinor: amountMinor ?? this.amountMinor,
    dueDay: dueDay ?? this.dueDay,
    taskId: taskId.present ? taskId.value : this.taskId,
    settled: settled ?? this.settled,
    settledAtUtc: settledAtUtc.present ? settledAtUtc.value : this.settledAtUtc,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
  );
  Bill copyWithCompanion(BillsCompanion data) {
    return Bill(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      dueDay: data.dueDay.present ? data.dueDay.value : this.dueDay,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      settled: data.settled.present ? data.settled.value : this.settled,
      settledAtUtc: data.settledAtUtc.present
          ? data.settledAtUtc.value
          : this.settledAtUtc,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Bill(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('dueDay: $dueDay, ')
          ..write('taskId: $taskId, ')
          ..write('settled: $settled, ')
          ..write('settledAtUtc: $settledAtUtc, ')
          ..write('createdAtUtc: $createdAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    amountMinor,
    dueDay,
    taskId,
    settled,
    settledAtUtc,
    createdAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bill &&
          other.id == this.id &&
          other.title == this.title &&
          other.amountMinor == this.amountMinor &&
          other.dueDay == this.dueDay &&
          other.taskId == this.taskId &&
          other.settled == this.settled &&
          other.settledAtUtc == this.settledAtUtc &&
          other.createdAtUtc == this.createdAtUtc);
}

class BillsCompanion extends UpdateCompanion<Bill> {
  final Value<String> id;
  final Value<String> title;
  final Value<int> amountMinor;
  final Value<String> dueDay;
  final Value<String?> taskId;
  final Value<bool> settled;
  final Value<String?> settledAtUtc;
  final Value<String> createdAtUtc;
  final Value<int> rowid;
  const BillsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.taskId = const Value.absent(),
    this.settled = const Value.absent(),
    this.settledAtUtc = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BillsCompanion.insert({
    required String id,
    required String title,
    required int amountMinor,
    required String dueDay,
    this.taskId = const Value.absent(),
    this.settled = const Value.absent(),
    this.settledAtUtc = const Value.absent(),
    required String createdAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       amountMinor = Value(amountMinor),
       dueDay = Value(dueDay),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<Bill> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<int>? amountMinor,
    Expression<String>? dueDay,
    Expression<String>? taskId,
    Expression<bool>? settled,
    Expression<String>? settledAtUtc,
    Expression<String>? createdAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (dueDay != null) 'due_day': dueDay,
      if (taskId != null) 'task_id': taskId,
      if (settled != null) 'settled': settled,
      if (settledAtUtc != null) 'settled_at_utc': settledAtUtc,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<int>? amountMinor,
    Value<String>? dueDay,
    Value<String?>? taskId,
    Value<bool>? settled,
    Value<String?>? settledAtUtc,
    Value<String>? createdAtUtc,
    Value<int>? rowid,
  }) {
    return BillsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      amountMinor: amountMinor ?? this.amountMinor,
      dueDay: dueDay ?? this.dueDay,
      taskId: taskId ?? this.taskId,
      settled: settled ?? this.settled,
      settledAtUtc: settledAtUtc ?? this.settledAtUtc,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (dueDay.present) {
      map['due_day'] = Variable<String>(dueDay.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (settled.present) {
      map['settled'] = Variable<bool>(settled.value);
    }
    if (settledAtUtc.present) {
      map['settled_at_utc'] = Variable<String>(settledAtUtc.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('dueDay: $dueDay, ')
          ..write('taskId: $taskId, ')
          ..write('settled: $settled, ')
          ..write('settledAtUtc: $settledAtUtc, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CalendarEventsTable extends CalendarEvents
    with TableInfo<$CalendarEventsTable, CalendarEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CalendarEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startMinutesMeta = const VerificationMeta(
    'startMinutes',
  );
  @override
  late final GeneratedColumn<int> startMinutes = GeneratedColumn<int>(
    'start_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _endMinutesMeta = const VerificationMeta(
    'endMinutes',
  );
  @override
  late final GeneratedColumn<int> endMinutes = GeneratedColumn<int>(
    'end_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _allDayMeta = const VerificationMeta('allDay');
  @override
  late final GeneratedColumn<bool> allDay = GeneratedColumn<bool>(
    'all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _timeZoneMeta = const VerificationMeta(
    'timeZone',
  );
  @override
  late final GeneratedColumn<String> timeZone = GeneratedColumn<String>(
    'time_zone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _externalIdMeta = const VerificationMeta(
    'externalId',
  );
  @override
  late final GeneratedColumn<String> externalId = GeneratedColumn<String>(
    'external_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reminderLeadMinutesMeta =
      const VerificationMeta('reminderLeadMinutes');
  @override
  late final GeneratedColumn<int> reminderLeadMinutes = GeneratedColumn<int>(
    'reminder_lead_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ownLocationMeta = const VerificationMeta(
    'ownLocation',
  );
  @override
  late final GeneratedColumn<String> ownLocation = GeneratedColumn<String>(
    'own_location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ownLocationAllMeta = const VerificationMeta(
    'ownLocationAll',
  );
  @override
  late final GeneratedColumn<bool> ownLocationAll = GeneratedColumn<bool>(
    'own_location_all',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("own_location_all" IN (0, 1))',
    ),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtUtcMeta = const VerificationMeta(
    'updatedAtUtc',
  );
  @override
  late final GeneratedColumn<String> updatedAtUtc = GeneratedColumn<String>(
    'updated_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    day,
    startMinutes,
    endMinutes,
    allDay,
    timeZone,
    source,
    externalId,
    reminderLeadMinutes,
    location,
    ownLocation,
    ownLocationAll,
    createdAtUtc,
    updatedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'calendar_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<CalendarEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('start_minutes')) {
      context.handle(
        _startMinutesMeta,
        startMinutes.isAcceptableOrUnknown(
          data['start_minutes']!,
          _startMinutesMeta,
        ),
      );
    }
    if (data.containsKey('end_minutes')) {
      context.handle(
        _endMinutesMeta,
        endMinutes.isAcceptableOrUnknown(data['end_minutes']!, _endMinutesMeta),
      );
    }
    if (data.containsKey('all_day')) {
      context.handle(
        _allDayMeta,
        allDay.isAcceptableOrUnknown(data['all_day']!, _allDayMeta),
      );
    }
    if (data.containsKey('time_zone')) {
      context.handle(
        _timeZoneMeta,
        timeZone.isAcceptableOrUnknown(data['time_zone']!, _timeZoneMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('external_id')) {
      context.handle(
        _externalIdMeta,
        externalId.isAcceptableOrUnknown(data['external_id']!, _externalIdMeta),
      );
    }
    if (data.containsKey('reminder_lead_minutes')) {
      context.handle(
        _reminderLeadMinutesMeta,
        reminderLeadMinutes.isAcceptableOrUnknown(
          data['reminder_lead_minutes']!,
          _reminderLeadMinutesMeta,
        ),
      );
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    }
    if (data.containsKey('own_location')) {
      context.handle(
        _ownLocationMeta,
        ownLocation.isAcceptableOrUnknown(
          data['own_location']!,
          _ownLocationMeta,
        ),
      );
    }
    if (data.containsKey('own_location_all')) {
      context.handle(
        _ownLocationAllMeta,
        ownLocationAll.isAcceptableOrUnknown(
          data['own_location_all']!,
          _ownLocationAllMeta,
        ),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('updated_at_utc')) {
      context.handle(
        _updatedAtUtcMeta,
        updatedAtUtc.isAcceptableOrUnknown(
          data['updated_at_utc']!,
          _updatedAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtUtcMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CalendarEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CalendarEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      startMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_minutes'],
      ),
      endMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_minutes'],
      ),
      allDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}all_day'],
      )!,
      timeZone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}time_zone'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      externalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}external_id'],
      ),
      reminderLeadMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reminder_lead_minutes'],
      )!,
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      ),
      ownLocation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}own_location'],
      ),
      ownLocationAll: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}own_location_all'],
      ),
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      updatedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at_utc'],
      )!,
    );
  }

  @override
  $CalendarEventsTable createAlias(String alias) {
    return $CalendarEventsTable(attachedDatabase, alias);
  }
}

class CalendarEvent extends DataClass implements Insertable<CalendarEvent> {
  final String id;
  final String title;
  final String day;

  /// Wall-clock minutes in [timeZone]; null for all-day events.
  final int? startMinutes;
  final int? endMinutes;
  final bool allDay;
  final String? timeZone;

  /// The calendar account this came from, e.g. 'google', 'phone'.
  final String source;

  /// The event's id in that account; null for Aurora's own entries.
  final String? externalId;

  /// Minutes before start to remind, 0 = none.
  final int reminderLeadMinutes;

  /// Where it is, as the calendar says. Follows every sync.
  final String? location;

  /// The place the user typed. Kept in Aurora, never written to a calendar,
  /// and shown instead of [location].
  final String? ownLocation;

  /// True when [ownLocation] is meant for every event with this title, so an
  /// event that syncs in later gets it too.
  final bool? ownLocationAll;
  final String createdAtUtc;
  final String updatedAtUtc;
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.day,
    this.startMinutes,
    this.endMinutes,
    required this.allDay,
    this.timeZone,
    required this.source,
    this.externalId,
    required this.reminderLeadMinutes,
    this.location,
    this.ownLocation,
    this.ownLocationAll,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['day'] = Variable<String>(day);
    if (!nullToAbsent || startMinutes != null) {
      map['start_minutes'] = Variable<int>(startMinutes);
    }
    if (!nullToAbsent || endMinutes != null) {
      map['end_minutes'] = Variable<int>(endMinutes);
    }
    map['all_day'] = Variable<bool>(allDay);
    if (!nullToAbsent || timeZone != null) {
      map['time_zone'] = Variable<String>(timeZone);
    }
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || externalId != null) {
      map['external_id'] = Variable<String>(externalId);
    }
    map['reminder_lead_minutes'] = Variable<int>(reminderLeadMinutes);
    if (!nullToAbsent || location != null) {
      map['location'] = Variable<String>(location);
    }
    if (!nullToAbsent || ownLocation != null) {
      map['own_location'] = Variable<String>(ownLocation);
    }
    if (!nullToAbsent || ownLocationAll != null) {
      map['own_location_all'] = Variable<bool>(ownLocationAll);
    }
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    map['updated_at_utc'] = Variable<String>(updatedAtUtc);
    return map;
  }

  CalendarEventsCompanion toCompanion(bool nullToAbsent) {
    return CalendarEventsCompanion(
      id: Value(id),
      title: Value(title),
      day: Value(day),
      startMinutes: startMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(startMinutes),
      endMinutes: endMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(endMinutes),
      allDay: Value(allDay),
      timeZone: timeZone == null && nullToAbsent
          ? const Value.absent()
          : Value(timeZone),
      source: Value(source),
      externalId: externalId == null && nullToAbsent
          ? const Value.absent()
          : Value(externalId),
      reminderLeadMinutes: Value(reminderLeadMinutes),
      location: location == null && nullToAbsent
          ? const Value.absent()
          : Value(location),
      ownLocation: ownLocation == null && nullToAbsent
          ? const Value.absent()
          : Value(ownLocation),
      ownLocationAll: ownLocationAll == null && nullToAbsent
          ? const Value.absent()
          : Value(ownLocationAll),
      createdAtUtc: Value(createdAtUtc),
      updatedAtUtc: Value(updatedAtUtc),
    );
  }

  factory CalendarEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CalendarEvent(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      day: serializer.fromJson<String>(json['day']),
      startMinutes: serializer.fromJson<int?>(json['startMinutes']),
      endMinutes: serializer.fromJson<int?>(json['endMinutes']),
      allDay: serializer.fromJson<bool>(json['allDay']),
      timeZone: serializer.fromJson<String?>(json['timeZone']),
      source: serializer.fromJson<String>(json['source']),
      externalId: serializer.fromJson<String?>(json['externalId']),
      reminderLeadMinutes: serializer.fromJson<int>(
        json['reminderLeadMinutes'],
      ),
      location: serializer.fromJson<String?>(json['location']),
      ownLocation: serializer.fromJson<String?>(json['ownLocation']),
      ownLocationAll: serializer.fromJson<bool?>(json['ownLocationAll']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      updatedAtUtc: serializer.fromJson<String>(json['updatedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'day': serializer.toJson<String>(day),
      'startMinutes': serializer.toJson<int?>(startMinutes),
      'endMinutes': serializer.toJson<int?>(endMinutes),
      'allDay': serializer.toJson<bool>(allDay),
      'timeZone': serializer.toJson<String?>(timeZone),
      'source': serializer.toJson<String>(source),
      'externalId': serializer.toJson<String?>(externalId),
      'reminderLeadMinutes': serializer.toJson<int>(reminderLeadMinutes),
      'location': serializer.toJson<String?>(location),
      'ownLocation': serializer.toJson<String?>(ownLocation),
      'ownLocationAll': serializer.toJson<bool?>(ownLocationAll),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'updatedAtUtc': serializer.toJson<String>(updatedAtUtc),
    };
  }

  CalendarEvent copyWith({
    String? id,
    String? title,
    String? day,
    Value<int?> startMinutes = const Value.absent(),
    Value<int?> endMinutes = const Value.absent(),
    bool? allDay,
    Value<String?> timeZone = const Value.absent(),
    String? source,
    Value<String?> externalId = const Value.absent(),
    int? reminderLeadMinutes,
    Value<String?> location = const Value.absent(),
    Value<String?> ownLocation = const Value.absent(),
    Value<bool?> ownLocationAll = const Value.absent(),
    String? createdAtUtc,
    String? updatedAtUtc,
  }) => CalendarEvent(
    id: id ?? this.id,
    title: title ?? this.title,
    day: day ?? this.day,
    startMinutes: startMinutes.present ? startMinutes.value : this.startMinutes,
    endMinutes: endMinutes.present ? endMinutes.value : this.endMinutes,
    allDay: allDay ?? this.allDay,
    timeZone: timeZone.present ? timeZone.value : this.timeZone,
    source: source ?? this.source,
    externalId: externalId.present ? externalId.value : this.externalId,
    reminderLeadMinutes: reminderLeadMinutes ?? this.reminderLeadMinutes,
    location: location.present ? location.value : this.location,
    ownLocation: ownLocation.present ? ownLocation.value : this.ownLocation,
    ownLocationAll: ownLocationAll.present
        ? ownLocationAll.value
        : this.ownLocationAll,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );
  CalendarEvent copyWithCompanion(CalendarEventsCompanion data) {
    return CalendarEvent(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      day: data.day.present ? data.day.value : this.day,
      startMinutes: data.startMinutes.present
          ? data.startMinutes.value
          : this.startMinutes,
      endMinutes: data.endMinutes.present
          ? data.endMinutes.value
          : this.endMinutes,
      allDay: data.allDay.present ? data.allDay.value : this.allDay,
      timeZone: data.timeZone.present ? data.timeZone.value : this.timeZone,
      source: data.source.present ? data.source.value : this.source,
      externalId: data.externalId.present
          ? data.externalId.value
          : this.externalId,
      reminderLeadMinutes: data.reminderLeadMinutes.present
          ? data.reminderLeadMinutes.value
          : this.reminderLeadMinutes,
      location: data.location.present ? data.location.value : this.location,
      ownLocation: data.ownLocation.present
          ? data.ownLocation.value
          : this.ownLocation,
      ownLocationAll: data.ownLocationAll.present
          ? data.ownLocationAll.value
          : this.ownLocationAll,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      updatedAtUtc: data.updatedAtUtc.present
          ? data.updatedAtUtc.value
          : this.updatedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CalendarEvent(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('startMinutes: $startMinutes, ')
          ..write('endMinutes: $endMinutes, ')
          ..write('allDay: $allDay, ')
          ..write('timeZone: $timeZone, ')
          ..write('source: $source, ')
          ..write('externalId: $externalId, ')
          ..write('reminderLeadMinutes: $reminderLeadMinutes, ')
          ..write('location: $location, ')
          ..write('ownLocation: $ownLocation, ')
          ..write('ownLocationAll: $ownLocationAll, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    day,
    startMinutes,
    endMinutes,
    allDay,
    timeZone,
    source,
    externalId,
    reminderLeadMinutes,
    location,
    ownLocation,
    ownLocationAll,
    createdAtUtc,
    updatedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CalendarEvent &&
          other.id == this.id &&
          other.title == this.title &&
          other.day == this.day &&
          other.startMinutes == this.startMinutes &&
          other.endMinutes == this.endMinutes &&
          other.allDay == this.allDay &&
          other.timeZone == this.timeZone &&
          other.source == this.source &&
          other.externalId == this.externalId &&
          other.reminderLeadMinutes == this.reminderLeadMinutes &&
          other.location == this.location &&
          other.ownLocation == this.ownLocation &&
          other.ownLocationAll == this.ownLocationAll &&
          other.createdAtUtc == this.createdAtUtc &&
          other.updatedAtUtc == this.updatedAtUtc);
}

class CalendarEventsCompanion extends UpdateCompanion<CalendarEvent> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> day;
  final Value<int?> startMinutes;
  final Value<int?> endMinutes;
  final Value<bool> allDay;
  final Value<String?> timeZone;
  final Value<String> source;
  final Value<String?> externalId;
  final Value<int> reminderLeadMinutes;
  final Value<String?> location;
  final Value<String?> ownLocation;
  final Value<bool?> ownLocationAll;
  final Value<String> createdAtUtc;
  final Value<String> updatedAtUtc;
  final Value<int> rowid;
  const CalendarEventsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.day = const Value.absent(),
    this.startMinutes = const Value.absent(),
    this.endMinutes = const Value.absent(),
    this.allDay = const Value.absent(),
    this.timeZone = const Value.absent(),
    this.source = const Value.absent(),
    this.externalId = const Value.absent(),
    this.reminderLeadMinutes = const Value.absent(),
    this.location = const Value.absent(),
    this.ownLocation = const Value.absent(),
    this.ownLocationAll = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.updatedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CalendarEventsCompanion.insert({
    required String id,
    required String title,
    required String day,
    this.startMinutes = const Value.absent(),
    this.endMinutes = const Value.absent(),
    this.allDay = const Value.absent(),
    this.timeZone = const Value.absent(),
    required String source,
    this.externalId = const Value.absent(),
    this.reminderLeadMinutes = const Value.absent(),
    this.location = const Value.absent(),
    this.ownLocation = const Value.absent(),
    this.ownLocationAll = const Value.absent(),
    required String createdAtUtc,
    required String updatedAtUtc,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       day = Value(day),
       source = Value(source),
       createdAtUtc = Value(createdAtUtc),
       updatedAtUtc = Value(updatedAtUtc);
  static Insertable<CalendarEvent> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? day,
    Expression<int>? startMinutes,
    Expression<int>? endMinutes,
    Expression<bool>? allDay,
    Expression<String>? timeZone,
    Expression<String>? source,
    Expression<String>? externalId,
    Expression<int>? reminderLeadMinutes,
    Expression<String>? location,
    Expression<String>? ownLocation,
    Expression<bool>? ownLocationAll,
    Expression<String>? createdAtUtc,
    Expression<String>? updatedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (day != null) 'day': day,
      if (startMinutes != null) 'start_minutes': startMinutes,
      if (endMinutes != null) 'end_minutes': endMinutes,
      if (allDay != null) 'all_day': allDay,
      if (timeZone != null) 'time_zone': timeZone,
      if (source != null) 'source': source,
      if (externalId != null) 'external_id': externalId,
      if (reminderLeadMinutes != null)
        'reminder_lead_minutes': reminderLeadMinutes,
      if (location != null) 'location': location,
      if (ownLocation != null) 'own_location': ownLocation,
      if (ownLocationAll != null) 'own_location_all': ownLocationAll,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (updatedAtUtc != null) 'updated_at_utc': updatedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CalendarEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? day,
    Value<int?>? startMinutes,
    Value<int?>? endMinutes,
    Value<bool>? allDay,
    Value<String?>? timeZone,
    Value<String>? source,
    Value<String?>? externalId,
    Value<int>? reminderLeadMinutes,
    Value<String?>? location,
    Value<String?>? ownLocation,
    Value<bool?>? ownLocationAll,
    Value<String>? createdAtUtc,
    Value<String>? updatedAtUtc,
    Value<int>? rowid,
  }) {
    return CalendarEventsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      day: day ?? this.day,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      allDay: allDay ?? this.allDay,
      timeZone: timeZone ?? this.timeZone,
      source: source ?? this.source,
      externalId: externalId ?? this.externalId,
      reminderLeadMinutes: reminderLeadMinutes ?? this.reminderLeadMinutes,
      location: location ?? this.location,
      ownLocation: ownLocation ?? this.ownLocation,
      ownLocationAll: ownLocationAll ?? this.ownLocationAll,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (startMinutes.present) {
      map['start_minutes'] = Variable<int>(startMinutes.value);
    }
    if (endMinutes.present) {
      map['end_minutes'] = Variable<int>(endMinutes.value);
    }
    if (allDay.present) {
      map['all_day'] = Variable<bool>(allDay.value);
    }
    if (timeZone.present) {
      map['time_zone'] = Variable<String>(timeZone.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (externalId.present) {
      map['external_id'] = Variable<String>(externalId.value);
    }
    if (reminderLeadMinutes.present) {
      map['reminder_lead_minutes'] = Variable<int>(reminderLeadMinutes.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (ownLocation.present) {
      map['own_location'] = Variable<String>(ownLocation.value);
    }
    if (ownLocationAll.present) {
      map['own_location_all'] = Variable<bool>(ownLocationAll.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (updatedAtUtc.present) {
      map['updated_at_utc'] = Variable<String>(updatedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CalendarEventsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('startMinutes: $startMinutes, ')
          ..write('endMinutes: $endMinutes, ')
          ..write('allDay: $allDay, ')
          ..write('timeZone: $timeZone, ')
          ..write('source: $source, ')
          ..write('externalId: $externalId, ')
          ..write('reminderLeadMinutes: $reminderLeadMinutes, ')
          ..write('location: $location, ')
          ..write('ownLocation: $ownLocation, ')
          ..write('ownLocationAll: $ownLocationAll, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChatMessagesTable extends ChatMessages
    with TableInfo<$ChatMessagesTable, ChatMessage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChatMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atUtcMeta = const VerificationMeta('atUtc');
  @override
  late final GeneratedColumn<String> atUtc = GeneratedColumn<String>(
    'at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whoMeta = const VerificationMeta('who');
  @override
  late final GeneratedColumn<String> who = GeneratedColumn<String>(
    'who',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    seq,
    atUtc,
    who,
    body,
    kind,
    payload,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chat_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChatMessage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    } else if (isInserting) {
      context.missing(_seqMeta);
    }
    if (data.containsKey('at_utc')) {
      context.handle(
        _atUtcMeta,
        atUtc.isAcceptableOrUnknown(data['at_utc']!, _atUtcMeta),
      );
    } else if (isInserting) {
      context.missing(_atUtcMeta);
    }
    if (data.containsKey('who')) {
      context.handle(
        _whoMeta,
        who.isAcceptableOrUnknown(data['who']!, _whoMeta),
      );
    } else if (isInserting) {
      context.missing(_whoMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ChatMessage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChatMessage(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      atUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}at_utc'],
      )!,
      who: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      ),
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      ),
    );
  }

  @override
  $ChatMessagesTable createAlias(String alias) {
    return $ChatMessagesTable(attachedDatabase, alias);
  }
}

class ChatMessage extends DataClass implements Insertable<ChatMessage> {
  final String id;

  /// Increasing insertion order; ids are random so [atUtc] alone cannot
  /// order messages that share a timestamp.
  final int seq;
  final String atUtc;

  /// 'me', 'aurora', 'text' or 'card'.
  final String who;
  final String? body;

  /// For cards: 'item', 'habit', 'meal', 'spend'...
  final String? kind;
  final String? payload;
  const ChatMessage({
    required this.id,
    required this.seq,
    required this.atUtc,
    required this.who,
    this.body,
    this.kind,
    this.payload,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['seq'] = Variable<int>(seq);
    map['at_utc'] = Variable<String>(atUtc);
    map['who'] = Variable<String>(who);
    if (!nullToAbsent || body != null) {
      map['body'] = Variable<String>(body);
    }
    if (!nullToAbsent || kind != null) {
      map['kind'] = Variable<String>(kind);
    }
    if (!nullToAbsent || payload != null) {
      map['payload'] = Variable<String>(payload);
    }
    return map;
  }

  ChatMessagesCompanion toCompanion(bool nullToAbsent) {
    return ChatMessagesCompanion(
      id: Value(id),
      seq: Value(seq),
      atUtc: Value(atUtc),
      who: Value(who),
      body: body == null && nullToAbsent ? const Value.absent() : Value(body),
      kind: kind == null && nullToAbsent ? const Value.absent() : Value(kind),
      payload: payload == null && nullToAbsent
          ? const Value.absent()
          : Value(payload),
    );
  }

  factory ChatMessage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChatMessage(
      id: serializer.fromJson<String>(json['id']),
      seq: serializer.fromJson<int>(json['seq']),
      atUtc: serializer.fromJson<String>(json['atUtc']),
      who: serializer.fromJson<String>(json['who']),
      body: serializer.fromJson<String?>(json['body']),
      kind: serializer.fromJson<String?>(json['kind']),
      payload: serializer.fromJson<String?>(json['payload']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'seq': serializer.toJson<int>(seq),
      'atUtc': serializer.toJson<String>(atUtc),
      'who': serializer.toJson<String>(who),
      'body': serializer.toJson<String?>(body),
      'kind': serializer.toJson<String?>(kind),
      'payload': serializer.toJson<String?>(payload),
    };
  }

  ChatMessage copyWith({
    String? id,
    int? seq,
    String? atUtc,
    String? who,
    Value<String?> body = const Value.absent(),
    Value<String?> kind = const Value.absent(),
    Value<String?> payload = const Value.absent(),
  }) => ChatMessage(
    id: id ?? this.id,
    seq: seq ?? this.seq,
    atUtc: atUtc ?? this.atUtc,
    who: who ?? this.who,
    body: body.present ? body.value : this.body,
    kind: kind.present ? kind.value : this.kind,
    payload: payload.present ? payload.value : this.payload,
  );
  ChatMessage copyWithCompanion(ChatMessagesCompanion data) {
    return ChatMessage(
      id: data.id.present ? data.id.value : this.id,
      seq: data.seq.present ? data.seq.value : this.seq,
      atUtc: data.atUtc.present ? data.atUtc.value : this.atUtc,
      who: data.who.present ? data.who.value : this.who,
      body: data.body.present ? data.body.value : this.body,
      kind: data.kind.present ? data.kind.value : this.kind,
      payload: data.payload.present ? data.payload.value : this.payload,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChatMessage(')
          ..write('id: $id, ')
          ..write('seq: $seq, ')
          ..write('atUtc: $atUtc, ')
          ..write('who: $who, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, seq, atUtc, who, body, kind, payload);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatMessage &&
          other.id == this.id &&
          other.seq == this.seq &&
          other.atUtc == this.atUtc &&
          other.who == this.who &&
          other.body == this.body &&
          other.kind == this.kind &&
          other.payload == this.payload);
}

class ChatMessagesCompanion extends UpdateCompanion<ChatMessage> {
  final Value<String> id;
  final Value<int> seq;
  final Value<String> atUtc;
  final Value<String> who;
  final Value<String?> body;
  final Value<String?> kind;
  final Value<String?> payload;
  final Value<int> rowid;
  const ChatMessagesCompanion({
    this.id = const Value.absent(),
    this.seq = const Value.absent(),
    this.atUtc = const Value.absent(),
    this.who = const Value.absent(),
    this.body = const Value.absent(),
    this.kind = const Value.absent(),
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChatMessagesCompanion.insert({
    required String id,
    required int seq,
    required String atUtc,
    required String who,
    this.body = const Value.absent(),
    this.kind = const Value.absent(),
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       seq = Value(seq),
       atUtc = Value(atUtc),
       who = Value(who);
  static Insertable<ChatMessage> custom({
    Expression<String>? id,
    Expression<int>? seq,
    Expression<String>? atUtc,
    Expression<String>? who,
    Expression<String>? body,
    Expression<String>? kind,
    Expression<String>? payload,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (seq != null) 'seq': seq,
      if (atUtc != null) 'at_utc': atUtc,
      if (who != null) 'who': who,
      if (body != null) 'body': body,
      if (kind != null) 'kind': kind,
      if (payload != null) 'payload': payload,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChatMessagesCompanion copyWith({
    Value<String>? id,
    Value<int>? seq,
    Value<String>? atUtc,
    Value<String>? who,
    Value<String?>? body,
    Value<String?>? kind,
    Value<String?>? payload,
    Value<int>? rowid,
  }) {
    return ChatMessagesCompanion(
      id: id ?? this.id,
      seq: seq ?? this.seq,
      atUtc: atUtc ?? this.atUtc,
      who: who ?? this.who,
      body: body ?? this.body,
      kind: kind ?? this.kind,
      payload: payload ?? this.payload,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (atUtc.present) {
      map['at_utc'] = Variable<String>(atUtc.value);
    }
    if (who.present) {
      map['who'] = Variable<String>(who.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChatMessagesCompanion(')
          ..write('id: $id, ')
          ..write('seq: $seq, ')
          ..write('atUtc: $atUtc, ')
          ..write('who: $who, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SuggestionsTable extends Suggestions
    with TableInfo<$SuggestionsTable, Suggestion> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SuggestionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('open'),
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decidedAtUtcMeta = const VerificationMeta(
    'decidedAtUtc',
  );
  @override
  late final GeneratedColumn<String> decidedAtUtc = GeneratedColumn<String>(
    'decided_at_utc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    title,
    body,
    state,
    day,
    payload,
    createdAtUtc,
    decidedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'suggestions';
  @override
  VerificationContext validateIntegrity(
    Insertable<Suggestion> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('decided_at_utc')) {
      context.handle(
        _decidedAtUtcMeta,
        decidedAtUtc.isAcceptableOrUnknown(
          data['decided_at_utc']!,
          _decidedAtUtcMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Suggestion map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Suggestion(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      ),
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      decidedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decided_at_utc'],
      ),
    );
  }

  @override
  $SuggestionsTable createAlias(String alias) {
    return $SuggestionsTable(attachedDatabase, alias);
  }
}

class Suggestion extends DataClass implements Insertable<Suggestion> {
  final String id;

  /// 'task', 'habit', 'food', 'money', 'calendar' or 'settings'.
  final String kind;
  final String title;
  final String body;

  /// 'open', 'accepted' or 'dismissed'.
  final String state;

  /// Local day the suggestion is about, `yyyy-MM-dd`.
  final String? day;

  /// Structured details for applying the suggestion, as JSON.
  final String? payload;
  final String createdAtUtc;
  final String? decidedAtUtc;
  const Suggestion({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.state,
    this.day,
    this.payload,
    required this.createdAtUtc,
    this.decidedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['state'] = Variable<String>(state);
    if (!nullToAbsent || day != null) {
      map['day'] = Variable<String>(day);
    }
    if (!nullToAbsent || payload != null) {
      map['payload'] = Variable<String>(payload);
    }
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    if (!nullToAbsent || decidedAtUtc != null) {
      map['decided_at_utc'] = Variable<String>(decidedAtUtc);
    }
    return map;
  }

  SuggestionsCompanion toCompanion(bool nullToAbsent) {
    return SuggestionsCompanion(
      id: Value(id),
      kind: Value(kind),
      title: Value(title),
      body: Value(body),
      state: Value(state),
      day: day == null && nullToAbsent ? const Value.absent() : Value(day),
      payload: payload == null && nullToAbsent
          ? const Value.absent()
          : Value(payload),
      createdAtUtc: Value(createdAtUtc),
      decidedAtUtc: decidedAtUtc == null && nullToAbsent
          ? const Value.absent()
          : Value(decidedAtUtc),
    );
  }

  factory Suggestion.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Suggestion(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      state: serializer.fromJson<String>(json['state']),
      day: serializer.fromJson<String?>(json['day']),
      payload: serializer.fromJson<String?>(json['payload']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      decidedAtUtc: serializer.fromJson<String?>(json['decidedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'state': serializer.toJson<String>(state),
      'day': serializer.toJson<String?>(day),
      'payload': serializer.toJson<String?>(payload),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'decidedAtUtc': serializer.toJson<String?>(decidedAtUtc),
    };
  }

  Suggestion copyWith({
    String? id,
    String? kind,
    String? title,
    String? body,
    String? state,
    Value<String?> day = const Value.absent(),
    Value<String?> payload = const Value.absent(),
    String? createdAtUtc,
    Value<String?> decidedAtUtc = const Value.absent(),
  }) => Suggestion(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    body: body ?? this.body,
    state: state ?? this.state,
    day: day.present ? day.value : this.day,
    payload: payload.present ? payload.value : this.payload,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    decidedAtUtc: decidedAtUtc.present ? decidedAtUtc.value : this.decidedAtUtc,
  );
  Suggestion copyWithCompanion(SuggestionsCompanion data) {
    return Suggestion(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      state: data.state.present ? data.state.value : this.state,
      day: data.day.present ? data.day.value : this.day,
      payload: data.payload.present ? data.payload.value : this.payload,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      decidedAtUtc: data.decidedAtUtc.present
          ? data.decidedAtUtc.value
          : this.decidedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Suggestion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('state: $state, ')
          ..write('day: $day, ')
          ..write('payload: $payload, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('decidedAtUtc: $decidedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    body,
    state,
    day,
    payload,
    createdAtUtc,
    decidedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Suggestion &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.title == this.title &&
          other.body == this.body &&
          other.state == this.state &&
          other.day == this.day &&
          other.payload == this.payload &&
          other.createdAtUtc == this.createdAtUtc &&
          other.decidedAtUtc == this.decidedAtUtc);
}

class SuggestionsCompanion extends UpdateCompanion<Suggestion> {
  final Value<String> id;
  final Value<String> kind;
  final Value<String> title;
  final Value<String> body;
  final Value<String> state;
  final Value<String?> day;
  final Value<String?> payload;
  final Value<String> createdAtUtc;
  final Value<String?> decidedAtUtc;
  final Value<int> rowid;
  const SuggestionsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.state = const Value.absent(),
    this.day = const Value.absent(),
    this.payload = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.decidedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SuggestionsCompanion.insert({
    required String id,
    required String kind,
    required String title,
    this.body = const Value.absent(),
    this.state = const Value.absent(),
    this.day = const Value.absent(),
    this.payload = const Value.absent(),
    required String createdAtUtc,
    this.decidedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       title = Value(title),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<Suggestion> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? state,
    Expression<String>? day,
    Expression<String>? payload,
    Expression<String>? createdAtUtc,
    Expression<String>? decidedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (state != null) 'state': state,
      if (day != null) 'day': day,
      if (payload != null) 'payload': payload,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (decidedAtUtc != null) 'decided_at_utc': decidedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SuggestionsCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<String>? title,
    Value<String>? body,
    Value<String>? state,
    Value<String?>? day,
    Value<String?>? payload,
    Value<String>? createdAtUtc,
    Value<String?>? decidedAtUtc,
    Value<int>? rowid,
  }) {
    return SuggestionsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      body: body ?? this.body,
      state: state ?? this.state,
      day: day ?? this.day,
      payload: payload ?? this.payload,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      decidedAtUtc: decidedAtUtc ?? this.decidedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (decidedAtUtc.present) {
      map['decided_at_utc'] = Variable<String>(decidedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SuggestionsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('state: $state, ')
          ..write('day: $day, ')
          ..write('payload: $payload, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('decidedAtUtc: $decidedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MemoryFactsTable extends MemoryFacts
    with TableInfo<$MemoryFactsTable, MemoryFact> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MemoryFactsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _topicMeta = const VerificationMeta('topic');
  @override
  late final GeneratedColumn<String> topic = GeneratedColumn<String>(
    'topic',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceDetailMeta = const VerificationMeta(
    'sourceDetail',
  );
  @override
  late final GeneratedColumn<String> sourceDetail = GeneratedColumn<String>(
    'source_detail',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _chatMessageIdMeta = const VerificationMeta(
    'chatMessageId',
  );
  @override
  late final GeneratedColumn<String> chatMessageId = GeneratedColumn<String>(
    'chat_message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtUtcMeta = const VerificationMeta(
    'updatedAtUtc',
  );
  @override
  late final GeneratedColumn<String> updatedAtUtc = GeneratedColumn<String>(
    'updated_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastUsedAtUtcMeta = const VerificationMeta(
    'lastUsedAtUtc',
  );
  @override
  late final GeneratedColumn<String> lastUsedAtUtc = GeneratedColumn<String>(
    'last_used_at_utc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    content,
    topic,
    source,
    sourceDetail,
    chatMessageId,
    createdAtUtc,
    updatedAtUtc,
    lastUsedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'memory_facts';
  @override
  VerificationContext validateIntegrity(
    Insertable<MemoryFact> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('text')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['text']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('topic')) {
      context.handle(
        _topicMeta,
        topic.isAcceptableOrUnknown(data['topic']!, _topicMeta),
      );
    } else if (isInserting) {
      context.missing(_topicMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('source_detail')) {
      context.handle(
        _sourceDetailMeta,
        sourceDetail.isAcceptableOrUnknown(
          data['source_detail']!,
          _sourceDetailMeta,
        ),
      );
    }
    if (data.containsKey('chat_message_id')) {
      context.handle(
        _chatMessageIdMeta,
        chatMessageId.isAcceptableOrUnknown(
          data['chat_message_id']!,
          _chatMessageIdMeta,
        ),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('updated_at_utc')) {
      context.handle(
        _updatedAtUtcMeta,
        updatedAtUtc.isAcceptableOrUnknown(
          data['updated_at_utc']!,
          _updatedAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtUtcMeta);
    }
    if (data.containsKey('last_used_at_utc')) {
      context.handle(
        _lastUsedAtUtcMeta,
        lastUsedAtUtc.isAcceptableOrUnknown(
          data['last_used_at_utc']!,
          _lastUsedAtUtcMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MemoryFact map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MemoryFact(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      topic: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}topic'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      sourceDetail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_detail'],
      )!,
      chatMessageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_message_id'],
      ),
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      updatedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at_utc'],
      )!,
      lastUsedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_used_at_utc'],
      ),
    );
  }

  @override
  $MemoryFactsTable createAlias(String alias) {
    return $MemoryFactsTable(attachedDatabase, alias);
  }
}

class MemoryFact extends DataClass implements Insertable<MemoryFact> {
  /// UUID-like id.
  final String id;

  /// The fact itself, at most 140 characters (enforced by MemoryRepository).
  /// Named `content` in Dart because a `text` getter would shadow drift's
  /// text() column builder; the SQL column stays `text`.
  final String content;

  /// 'routine', 'food', 'money' or 'talk' (how the user likes to be talked to).
  final String topic;

  /// 'user' (they said it) or 'noticed' (a pattern they agreed to).
  final String source;

  /// Short readable provenance, e.g. 'You told me today'.
  final String sourceDetail;

  /// The Talk message this came from, when there is one. Plain text, not a
  /// foreign key: the message may be gone while the fact stays.
  final String? chatMessageId;
  final String createdAtUtc;
  final String updatedAtUtc;

  /// When the fact was last picked for a request. Null = never used.
  final String? lastUsedAtUtc;
  const MemoryFact({
    required this.id,
    required this.content,
    required this.topic,
    required this.source,
    required this.sourceDetail,
    this.chatMessageId,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.lastUsedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['text'] = Variable<String>(content);
    map['topic'] = Variable<String>(topic);
    map['source'] = Variable<String>(source);
    map['source_detail'] = Variable<String>(sourceDetail);
    if (!nullToAbsent || chatMessageId != null) {
      map['chat_message_id'] = Variable<String>(chatMessageId);
    }
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    map['updated_at_utc'] = Variable<String>(updatedAtUtc);
    if (!nullToAbsent || lastUsedAtUtc != null) {
      map['last_used_at_utc'] = Variable<String>(lastUsedAtUtc);
    }
    return map;
  }

  MemoryFactsCompanion toCompanion(bool nullToAbsent) {
    return MemoryFactsCompanion(
      id: Value(id),
      content: Value(content),
      topic: Value(topic),
      source: Value(source),
      sourceDetail: Value(sourceDetail),
      chatMessageId: chatMessageId == null && nullToAbsent
          ? const Value.absent()
          : Value(chatMessageId),
      createdAtUtc: Value(createdAtUtc),
      updatedAtUtc: Value(updatedAtUtc),
      lastUsedAtUtc: lastUsedAtUtc == null && nullToAbsent
          ? const Value.absent()
          : Value(lastUsedAtUtc),
    );
  }

  factory MemoryFact.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MemoryFact(
      id: serializer.fromJson<String>(json['id']),
      content: serializer.fromJson<String>(json['content']),
      topic: serializer.fromJson<String>(json['topic']),
      source: serializer.fromJson<String>(json['source']),
      sourceDetail: serializer.fromJson<String>(json['sourceDetail']),
      chatMessageId: serializer.fromJson<String?>(json['chatMessageId']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      updatedAtUtc: serializer.fromJson<String>(json['updatedAtUtc']),
      lastUsedAtUtc: serializer.fromJson<String?>(json['lastUsedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'content': serializer.toJson<String>(content),
      'topic': serializer.toJson<String>(topic),
      'source': serializer.toJson<String>(source),
      'sourceDetail': serializer.toJson<String>(sourceDetail),
      'chatMessageId': serializer.toJson<String?>(chatMessageId),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'updatedAtUtc': serializer.toJson<String>(updatedAtUtc),
      'lastUsedAtUtc': serializer.toJson<String?>(lastUsedAtUtc),
    };
  }

  MemoryFact copyWith({
    String? id,
    String? content,
    String? topic,
    String? source,
    String? sourceDetail,
    Value<String?> chatMessageId = const Value.absent(),
    String? createdAtUtc,
    String? updatedAtUtc,
    Value<String?> lastUsedAtUtc = const Value.absent(),
  }) => MemoryFact(
    id: id ?? this.id,
    content: content ?? this.content,
    topic: topic ?? this.topic,
    source: source ?? this.source,
    sourceDetail: sourceDetail ?? this.sourceDetail,
    chatMessageId: chatMessageId.present
        ? chatMessageId.value
        : this.chatMessageId,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    lastUsedAtUtc: lastUsedAtUtc.present
        ? lastUsedAtUtc.value
        : this.lastUsedAtUtc,
  );
  MemoryFact copyWithCompanion(MemoryFactsCompanion data) {
    return MemoryFact(
      id: data.id.present ? data.id.value : this.id,
      content: data.content.present ? data.content.value : this.content,
      topic: data.topic.present ? data.topic.value : this.topic,
      source: data.source.present ? data.source.value : this.source,
      sourceDetail: data.sourceDetail.present
          ? data.sourceDetail.value
          : this.sourceDetail,
      chatMessageId: data.chatMessageId.present
          ? data.chatMessageId.value
          : this.chatMessageId,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      updatedAtUtc: data.updatedAtUtc.present
          ? data.updatedAtUtc.value
          : this.updatedAtUtc,
      lastUsedAtUtc: data.lastUsedAtUtc.present
          ? data.lastUsedAtUtc.value
          : this.lastUsedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MemoryFact(')
          ..write('id: $id, ')
          ..write('content: $content, ')
          ..write('topic: $topic, ')
          ..write('source: $source, ')
          ..write('sourceDetail: $sourceDetail, ')
          ..write('chatMessageId: $chatMessageId, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('lastUsedAtUtc: $lastUsedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    content,
    topic,
    source,
    sourceDetail,
    chatMessageId,
    createdAtUtc,
    updatedAtUtc,
    lastUsedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MemoryFact &&
          other.id == this.id &&
          other.content == this.content &&
          other.topic == this.topic &&
          other.source == this.source &&
          other.sourceDetail == this.sourceDetail &&
          other.chatMessageId == this.chatMessageId &&
          other.createdAtUtc == this.createdAtUtc &&
          other.updatedAtUtc == this.updatedAtUtc &&
          other.lastUsedAtUtc == this.lastUsedAtUtc);
}

class MemoryFactsCompanion extends UpdateCompanion<MemoryFact> {
  final Value<String> id;
  final Value<String> content;
  final Value<String> topic;
  final Value<String> source;
  final Value<String> sourceDetail;
  final Value<String?> chatMessageId;
  final Value<String> createdAtUtc;
  final Value<String> updatedAtUtc;
  final Value<String?> lastUsedAtUtc;
  final Value<int> rowid;
  const MemoryFactsCompanion({
    this.id = const Value.absent(),
    this.content = const Value.absent(),
    this.topic = const Value.absent(),
    this.source = const Value.absent(),
    this.sourceDetail = const Value.absent(),
    this.chatMessageId = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.updatedAtUtc = const Value.absent(),
    this.lastUsedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MemoryFactsCompanion.insert({
    required String id,
    required String content,
    required String topic,
    required String source,
    this.sourceDetail = const Value.absent(),
    this.chatMessageId = const Value.absent(),
    required String createdAtUtc,
    required String updatedAtUtc,
    this.lastUsedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       content = Value(content),
       topic = Value(topic),
       source = Value(source),
       createdAtUtc = Value(createdAtUtc),
       updatedAtUtc = Value(updatedAtUtc);
  static Insertable<MemoryFact> custom({
    Expression<String>? id,
    Expression<String>? content,
    Expression<String>? topic,
    Expression<String>? source,
    Expression<String>? sourceDetail,
    Expression<String>? chatMessageId,
    Expression<String>? createdAtUtc,
    Expression<String>? updatedAtUtc,
    Expression<String>? lastUsedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (content != null) 'text': content,
      if (topic != null) 'topic': topic,
      if (source != null) 'source': source,
      if (sourceDetail != null) 'source_detail': sourceDetail,
      if (chatMessageId != null) 'chat_message_id': chatMessageId,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (updatedAtUtc != null) 'updated_at_utc': updatedAtUtc,
      if (lastUsedAtUtc != null) 'last_used_at_utc': lastUsedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MemoryFactsCompanion copyWith({
    Value<String>? id,
    Value<String>? content,
    Value<String>? topic,
    Value<String>? source,
    Value<String>? sourceDetail,
    Value<String?>? chatMessageId,
    Value<String>? createdAtUtc,
    Value<String>? updatedAtUtc,
    Value<String?>? lastUsedAtUtc,
    Value<int>? rowid,
  }) {
    return MemoryFactsCompanion(
      id: id ?? this.id,
      content: content ?? this.content,
      topic: topic ?? this.topic,
      source: source ?? this.source,
      sourceDetail: sourceDetail ?? this.sourceDetail,
      chatMessageId: chatMessageId ?? this.chatMessageId,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
      lastUsedAtUtc: lastUsedAtUtc ?? this.lastUsedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (content.present) {
      map['text'] = Variable<String>(content.value);
    }
    if (topic.present) {
      map['topic'] = Variable<String>(topic.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (sourceDetail.present) {
      map['source_detail'] = Variable<String>(sourceDetail.value);
    }
    if (chatMessageId.present) {
      map['chat_message_id'] = Variable<String>(chatMessageId.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (updatedAtUtc.present) {
      map['updated_at_utc'] = Variable<String>(updatedAtUtc.value);
    }
    if (lastUsedAtUtc.present) {
      map['last_used_at_utc'] = Variable<String>(lastUsedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MemoryFactsCompanion(')
          ..write('id: $id, ')
          ..write('content: $content, ')
          ..write('topic: $topic, ')
          ..write('source: $source, ')
          ..write('sourceDetail: $sourceDetail, ')
          ..write('chatMessageId: $chatMessageId, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('updatedAtUtc: $updatedAtUtc, ')
          ..write('lastUsedAtUtc: $lastUsedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MemoryProposalsTable extends MemoryProposals
    with TableInfo<$MemoryProposalsTable, MemoryProposal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MemoryProposalsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _topicMeta = const VerificationMeta('topic');
  @override
  late final GeneratedColumn<String> topic = GeneratedColumn<String>(
    'topic',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _sourceDetailMeta = const VerificationMeta(
    'sourceDetail',
  );
  @override
  late final GeneratedColumn<String> sourceDetail = GeneratedColumn<String>(
    'source_detail',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _chatMessageIdMeta = const VerificationMeta(
    'chatMessageId',
  );
  @override
  late final GeneratedColumn<String> chatMessageId = GeneratedColumn<String>(
    'chat_message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decidedAtUtcMeta = const VerificationMeta(
    'decidedAtUtc',
  );
  @override
  late final GeneratedColumn<String> decidedAtUtc = GeneratedColumn<String>(
    'decided_at_utc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    content,
    topic,
    key,
    state,
    sourceDetail,
    chatMessageId,
    createdAtUtc,
    decidedAtUtc,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'memory_proposals';
  @override
  VerificationContext validateIntegrity(
    Insertable<MemoryProposal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('text')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['text']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('topic')) {
      context.handle(
        _topicMeta,
        topic.isAcceptableOrUnknown(data['topic']!, _topicMeta),
      );
    } else if (isInserting) {
      context.missing(_topicMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('source_detail')) {
      context.handle(
        _sourceDetailMeta,
        sourceDetail.isAcceptableOrUnknown(
          data['source_detail']!,
          _sourceDetailMeta,
        ),
      );
    }
    if (data.containsKey('chat_message_id')) {
      context.handle(
        _chatMessageIdMeta,
        chatMessageId.isAcceptableOrUnknown(
          data['chat_message_id']!,
          _chatMessageIdMeta,
        ),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('decided_at_utc')) {
      context.handle(
        _decidedAtUtcMeta,
        decidedAtUtc.isAcceptableOrUnknown(
          data['decided_at_utc']!,
          _decidedAtUtcMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MemoryProposal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MemoryProposal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      topic: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}topic'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      sourceDetail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_detail'],
      )!,
      chatMessageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_message_id'],
      ),
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      decidedAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decided_at_utc'],
      ),
    );
  }

  @override
  $MemoryProposalsTable createAlias(String alias) {
    return $MemoryProposalsTable(attachedDatabase, alias);
  }
}

class MemoryProposal extends DataClass implements Insertable<MemoryProposal> {
  /// UUID-like id.
  final String id;

  /// The proposed fact; SQL column `text` (see MemoryFacts.content).
  final String content;
  final String topic;

  /// Normalized fact text (see normalizeMemoryText).
  final String key;

  /// 'pending', 'accepted', 'declined' or 'reverted' (an undone accept that
  /// could not go back to pending because another proposal was waiting).
  final String state;
  final String sourceDetail;
  final String? chatMessageId;
  final String createdAtUtc;
  final String? decidedAtUtc;
  const MemoryProposal({
    required this.id,
    required this.content,
    required this.topic,
    required this.key,
    required this.state,
    required this.sourceDetail,
    this.chatMessageId,
    required this.createdAtUtc,
    this.decidedAtUtc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['text'] = Variable<String>(content);
    map['topic'] = Variable<String>(topic);
    map['key'] = Variable<String>(key);
    map['state'] = Variable<String>(state);
    map['source_detail'] = Variable<String>(sourceDetail);
    if (!nullToAbsent || chatMessageId != null) {
      map['chat_message_id'] = Variable<String>(chatMessageId);
    }
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    if (!nullToAbsent || decidedAtUtc != null) {
      map['decided_at_utc'] = Variable<String>(decidedAtUtc);
    }
    return map;
  }

  MemoryProposalsCompanion toCompanion(bool nullToAbsent) {
    return MemoryProposalsCompanion(
      id: Value(id),
      content: Value(content),
      topic: Value(topic),
      key: Value(key),
      state: Value(state),
      sourceDetail: Value(sourceDetail),
      chatMessageId: chatMessageId == null && nullToAbsent
          ? const Value.absent()
          : Value(chatMessageId),
      createdAtUtc: Value(createdAtUtc),
      decidedAtUtc: decidedAtUtc == null && nullToAbsent
          ? const Value.absent()
          : Value(decidedAtUtc),
    );
  }

  factory MemoryProposal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MemoryProposal(
      id: serializer.fromJson<String>(json['id']),
      content: serializer.fromJson<String>(json['content']),
      topic: serializer.fromJson<String>(json['topic']),
      key: serializer.fromJson<String>(json['key']),
      state: serializer.fromJson<String>(json['state']),
      sourceDetail: serializer.fromJson<String>(json['sourceDetail']),
      chatMessageId: serializer.fromJson<String?>(json['chatMessageId']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      decidedAtUtc: serializer.fromJson<String?>(json['decidedAtUtc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'content': serializer.toJson<String>(content),
      'topic': serializer.toJson<String>(topic),
      'key': serializer.toJson<String>(key),
      'state': serializer.toJson<String>(state),
      'sourceDetail': serializer.toJson<String>(sourceDetail),
      'chatMessageId': serializer.toJson<String?>(chatMessageId),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'decidedAtUtc': serializer.toJson<String?>(decidedAtUtc),
    };
  }

  MemoryProposal copyWith({
    String? id,
    String? content,
    String? topic,
    String? key,
    String? state,
    String? sourceDetail,
    Value<String?> chatMessageId = const Value.absent(),
    String? createdAtUtc,
    Value<String?> decidedAtUtc = const Value.absent(),
  }) => MemoryProposal(
    id: id ?? this.id,
    content: content ?? this.content,
    topic: topic ?? this.topic,
    key: key ?? this.key,
    state: state ?? this.state,
    sourceDetail: sourceDetail ?? this.sourceDetail,
    chatMessageId: chatMessageId.present
        ? chatMessageId.value
        : this.chatMessageId,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    decidedAtUtc: decidedAtUtc.present ? decidedAtUtc.value : this.decidedAtUtc,
  );
  MemoryProposal copyWithCompanion(MemoryProposalsCompanion data) {
    return MemoryProposal(
      id: data.id.present ? data.id.value : this.id,
      content: data.content.present ? data.content.value : this.content,
      topic: data.topic.present ? data.topic.value : this.topic,
      key: data.key.present ? data.key.value : this.key,
      state: data.state.present ? data.state.value : this.state,
      sourceDetail: data.sourceDetail.present
          ? data.sourceDetail.value
          : this.sourceDetail,
      chatMessageId: data.chatMessageId.present
          ? data.chatMessageId.value
          : this.chatMessageId,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      decidedAtUtc: data.decidedAtUtc.present
          ? data.decidedAtUtc.value
          : this.decidedAtUtc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MemoryProposal(')
          ..write('id: $id, ')
          ..write('content: $content, ')
          ..write('topic: $topic, ')
          ..write('key: $key, ')
          ..write('state: $state, ')
          ..write('sourceDetail: $sourceDetail, ')
          ..write('chatMessageId: $chatMessageId, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('decidedAtUtc: $decidedAtUtc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    content,
    topic,
    key,
    state,
    sourceDetail,
    chatMessageId,
    createdAtUtc,
    decidedAtUtc,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MemoryProposal &&
          other.id == this.id &&
          other.content == this.content &&
          other.topic == this.topic &&
          other.key == this.key &&
          other.state == this.state &&
          other.sourceDetail == this.sourceDetail &&
          other.chatMessageId == this.chatMessageId &&
          other.createdAtUtc == this.createdAtUtc &&
          other.decidedAtUtc == this.decidedAtUtc);
}

class MemoryProposalsCompanion extends UpdateCompanion<MemoryProposal> {
  final Value<String> id;
  final Value<String> content;
  final Value<String> topic;
  final Value<String> key;
  final Value<String> state;
  final Value<String> sourceDetail;
  final Value<String?> chatMessageId;
  final Value<String> createdAtUtc;
  final Value<String?> decidedAtUtc;
  final Value<int> rowid;
  const MemoryProposalsCompanion({
    this.id = const Value.absent(),
    this.content = const Value.absent(),
    this.topic = const Value.absent(),
    this.key = const Value.absent(),
    this.state = const Value.absent(),
    this.sourceDetail = const Value.absent(),
    this.chatMessageId = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.decidedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MemoryProposalsCompanion.insert({
    required String id,
    required String content,
    required String topic,
    required String key,
    this.state = const Value.absent(),
    this.sourceDetail = const Value.absent(),
    this.chatMessageId = const Value.absent(),
    required String createdAtUtc,
    this.decidedAtUtc = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       content = Value(content),
       topic = Value(topic),
       key = Value(key),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<MemoryProposal> custom({
    Expression<String>? id,
    Expression<String>? content,
    Expression<String>? topic,
    Expression<String>? key,
    Expression<String>? state,
    Expression<String>? sourceDetail,
    Expression<String>? chatMessageId,
    Expression<String>? createdAtUtc,
    Expression<String>? decidedAtUtc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (content != null) 'text': content,
      if (topic != null) 'topic': topic,
      if (key != null) 'key': key,
      if (state != null) 'state': state,
      if (sourceDetail != null) 'source_detail': sourceDetail,
      if (chatMessageId != null) 'chat_message_id': chatMessageId,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (decidedAtUtc != null) 'decided_at_utc': decidedAtUtc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MemoryProposalsCompanion copyWith({
    Value<String>? id,
    Value<String>? content,
    Value<String>? topic,
    Value<String>? key,
    Value<String>? state,
    Value<String>? sourceDetail,
    Value<String?>? chatMessageId,
    Value<String>? createdAtUtc,
    Value<String?>? decidedAtUtc,
    Value<int>? rowid,
  }) {
    return MemoryProposalsCompanion(
      id: id ?? this.id,
      content: content ?? this.content,
      topic: topic ?? this.topic,
      key: key ?? this.key,
      state: state ?? this.state,
      sourceDetail: sourceDetail ?? this.sourceDetail,
      chatMessageId: chatMessageId ?? this.chatMessageId,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      decidedAtUtc: decidedAtUtc ?? this.decidedAtUtc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (content.present) {
      map['text'] = Variable<String>(content.value);
    }
    if (topic.present) {
      map['topic'] = Variable<String>(topic.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (sourceDetail.present) {
      map['source_detail'] = Variable<String>(sourceDetail.value);
    }
    if (chatMessageId.present) {
      map['chat_message_id'] = Variable<String>(chatMessageId.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (decidedAtUtc.present) {
      map['decided_at_utc'] = Variable<String>(decidedAtUtc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MemoryProposalsCompanion(')
          ..write('id: $id, ')
          ..write('content: $content, ')
          ..write('topic: $topic, ')
          ..write('key: $key, ')
          ..write('state: $state, ')
          ..write('sourceDetail: $sourceDetail, ')
          ..write('chatMessageId: $chatMessageId, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('decidedAtUtc: $decidedAtUtc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WishesTable extends Wishes with TableInfo<$WishesTable, Wish> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WishesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _priceMinorMeta = const VerificationMeta(
    'priceMinor',
  );
  @override
  late final GeneratedColumn<int> priceMinor = GeneratedColumn<int>(
    'price_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _planMeta = const VerificationMeta('plan');
  @override
  late final GeneratedColumn<String> plan = GeneratedColumn<String>(
    'plan',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetMonthMeta = const VerificationMeta(
    'targetMonth',
  );
  @override
  late final GeneratedColumn<String> targetMonth = GeneratedColumn<String>(
    'target_month',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _monthlyMinorMeta = const VerificationMeta(
    'monthlyMinor',
  );
  @override
  late final GeneratedColumn<int> monthlyMinor = GeneratedColumn<int>(
    'monthly_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtUtcMeta = const VerificationMeta(
    'createdAtUtc',
  );
  @override
  late final GeneratedColumn<String> createdAtUtc = GeneratedColumn<String>(
    'created_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _doneDayMeta = const VerificationMeta(
    'doneDay',
  );
  @override
  late final GeneratedColumn<String> doneDay = GeneratedColumn<String>(
    'done_day',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paidMinorMeta = const VerificationMeta(
    'paidMinor',
  );
  @override
  late final GeneratedColumn<int> paidMinor = GeneratedColumn<int>(
    'paid_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _expenseTransactionIdMeta =
      const VerificationMeta('expenseTransactionId');
  @override
  late final GeneratedColumn<String> expenseTransactionId =
      GeneratedColumn<String>(
        'expense_transaction_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    priceMinor,
    plan,
    targetMonth,
    monthlyMinor,
    note,
    createdAtUtc,
    doneDay,
    paidMinor,
    expenseTransactionId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'wishes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Wish> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('price_minor')) {
      context.handle(
        _priceMinorMeta,
        priceMinor.isAcceptableOrUnknown(data['price_minor']!, _priceMinorMeta),
      );
    } else if (isInserting) {
      context.missing(_priceMinorMeta);
    }
    if (data.containsKey('plan')) {
      context.handle(
        _planMeta,
        plan.isAcceptableOrUnknown(data['plan']!, _planMeta),
      );
    } else if (isInserting) {
      context.missing(_planMeta);
    }
    if (data.containsKey('target_month')) {
      context.handle(
        _targetMonthMeta,
        targetMonth.isAcceptableOrUnknown(
          data['target_month']!,
          _targetMonthMeta,
        ),
      );
    }
    if (data.containsKey('monthly_minor')) {
      context.handle(
        _monthlyMinorMeta,
        monthlyMinor.isAcceptableOrUnknown(
          data['monthly_minor']!,
          _monthlyMinorMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('created_at_utc')) {
      context.handle(
        _createdAtUtcMeta,
        createdAtUtc.isAcceptableOrUnknown(
          data['created_at_utc']!,
          _createdAtUtcMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtUtcMeta);
    }
    if (data.containsKey('done_day')) {
      context.handle(
        _doneDayMeta,
        doneDay.isAcceptableOrUnknown(data['done_day']!, _doneDayMeta),
      );
    }
    if (data.containsKey('paid_minor')) {
      context.handle(
        _paidMinorMeta,
        paidMinor.isAcceptableOrUnknown(data['paid_minor']!, _paidMinorMeta),
      );
    }
    if (data.containsKey('expense_transaction_id')) {
      context.handle(
        _expenseTransactionIdMeta,
        expenseTransactionId.isAcceptableOrUnknown(
          data['expense_transaction_id']!,
          _expenseTransactionIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Wish map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Wish(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      priceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}price_minor'],
      )!,
      plan: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}plan'],
      )!,
      targetMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_month'],
      ),
      monthlyMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}monthly_minor'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      createdAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at_utc'],
      )!,
      doneDay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}done_day'],
      ),
      paidMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paid_minor'],
      ),
      expenseTransactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}expense_transaction_id'],
      ),
    );
  }

  @override
  $WishesTable createAlias(String alias) {
    return $WishesTable(attachedDatabase, alias);
  }
}

class Wish extends DataClass implements Insertable<Wish> {
  final String id;
  final String name;
  final int priceMinor;

  /// 'time' (uses [targetMonth]) or 'amount' (uses [monthlyMinor]).
  final String plan;
  final String? targetMonth;
  final int? monthlyMinor;
  final String note;
  final String createdAtUtc;

  /// Day it was bought, `yyyy-MM-dd`; null while still saving.
  final String? doneDay;
  final int? paidMinor;

  /// The expense written when it cost more than was saved. Not a foreign
  /// key: the expense can be deleted while the bought wish stays.
  final String? expenseTransactionId;
  const Wish({
    required this.id,
    required this.name,
    required this.priceMinor,
    required this.plan,
    this.targetMonth,
    this.monthlyMinor,
    required this.note,
    required this.createdAtUtc,
    this.doneDay,
    this.paidMinor,
    this.expenseTransactionId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['price_minor'] = Variable<int>(priceMinor);
    map['plan'] = Variable<String>(plan);
    if (!nullToAbsent || targetMonth != null) {
      map['target_month'] = Variable<String>(targetMonth);
    }
    if (!nullToAbsent || monthlyMinor != null) {
      map['monthly_minor'] = Variable<int>(monthlyMinor);
    }
    map['note'] = Variable<String>(note);
    map['created_at_utc'] = Variable<String>(createdAtUtc);
    if (!nullToAbsent || doneDay != null) {
      map['done_day'] = Variable<String>(doneDay);
    }
    if (!nullToAbsent || paidMinor != null) {
      map['paid_minor'] = Variable<int>(paidMinor);
    }
    if (!nullToAbsent || expenseTransactionId != null) {
      map['expense_transaction_id'] = Variable<String>(expenseTransactionId);
    }
    return map;
  }

  WishesCompanion toCompanion(bool nullToAbsent) {
    return WishesCompanion(
      id: Value(id),
      name: Value(name),
      priceMinor: Value(priceMinor),
      plan: Value(plan),
      targetMonth: targetMonth == null && nullToAbsent
          ? const Value.absent()
          : Value(targetMonth),
      monthlyMinor: monthlyMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(monthlyMinor),
      note: Value(note),
      createdAtUtc: Value(createdAtUtc),
      doneDay: doneDay == null && nullToAbsent
          ? const Value.absent()
          : Value(doneDay),
      paidMinor: paidMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(paidMinor),
      expenseTransactionId: expenseTransactionId == null && nullToAbsent
          ? const Value.absent()
          : Value(expenseTransactionId),
    );
  }

  factory Wish.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Wish(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      priceMinor: serializer.fromJson<int>(json['priceMinor']),
      plan: serializer.fromJson<String>(json['plan']),
      targetMonth: serializer.fromJson<String?>(json['targetMonth']),
      monthlyMinor: serializer.fromJson<int?>(json['monthlyMinor']),
      note: serializer.fromJson<String>(json['note']),
      createdAtUtc: serializer.fromJson<String>(json['createdAtUtc']),
      doneDay: serializer.fromJson<String?>(json['doneDay']),
      paidMinor: serializer.fromJson<int?>(json['paidMinor']),
      expenseTransactionId: serializer.fromJson<String?>(
        json['expenseTransactionId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'priceMinor': serializer.toJson<int>(priceMinor),
      'plan': serializer.toJson<String>(plan),
      'targetMonth': serializer.toJson<String?>(targetMonth),
      'monthlyMinor': serializer.toJson<int?>(monthlyMinor),
      'note': serializer.toJson<String>(note),
      'createdAtUtc': serializer.toJson<String>(createdAtUtc),
      'doneDay': serializer.toJson<String?>(doneDay),
      'paidMinor': serializer.toJson<int?>(paidMinor),
      'expenseTransactionId': serializer.toJson<String?>(expenseTransactionId),
    };
  }

  Wish copyWith({
    String? id,
    String? name,
    int? priceMinor,
    String? plan,
    Value<String?> targetMonth = const Value.absent(),
    Value<int?> monthlyMinor = const Value.absent(),
    String? note,
    String? createdAtUtc,
    Value<String?> doneDay = const Value.absent(),
    Value<int?> paidMinor = const Value.absent(),
    Value<String?> expenseTransactionId = const Value.absent(),
  }) => Wish(
    id: id ?? this.id,
    name: name ?? this.name,
    priceMinor: priceMinor ?? this.priceMinor,
    plan: plan ?? this.plan,
    targetMonth: targetMonth.present ? targetMonth.value : this.targetMonth,
    monthlyMinor: monthlyMinor.present ? monthlyMinor.value : this.monthlyMinor,
    note: note ?? this.note,
    createdAtUtc: createdAtUtc ?? this.createdAtUtc,
    doneDay: doneDay.present ? doneDay.value : this.doneDay,
    paidMinor: paidMinor.present ? paidMinor.value : this.paidMinor,
    expenseTransactionId: expenseTransactionId.present
        ? expenseTransactionId.value
        : this.expenseTransactionId,
  );
  Wish copyWithCompanion(WishesCompanion data) {
    return Wish(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      priceMinor: data.priceMinor.present
          ? data.priceMinor.value
          : this.priceMinor,
      plan: data.plan.present ? data.plan.value : this.plan,
      targetMonth: data.targetMonth.present
          ? data.targetMonth.value
          : this.targetMonth,
      monthlyMinor: data.monthlyMinor.present
          ? data.monthlyMinor.value
          : this.monthlyMinor,
      note: data.note.present ? data.note.value : this.note,
      createdAtUtc: data.createdAtUtc.present
          ? data.createdAtUtc.value
          : this.createdAtUtc,
      doneDay: data.doneDay.present ? data.doneDay.value : this.doneDay,
      paidMinor: data.paidMinor.present ? data.paidMinor.value : this.paidMinor,
      expenseTransactionId: data.expenseTransactionId.present
          ? data.expenseTransactionId.value
          : this.expenseTransactionId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Wish(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('priceMinor: $priceMinor, ')
          ..write('plan: $plan, ')
          ..write('targetMonth: $targetMonth, ')
          ..write('monthlyMinor: $monthlyMinor, ')
          ..write('note: $note, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('doneDay: $doneDay, ')
          ..write('paidMinor: $paidMinor, ')
          ..write('expenseTransactionId: $expenseTransactionId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    priceMinor,
    plan,
    targetMonth,
    monthlyMinor,
    note,
    createdAtUtc,
    doneDay,
    paidMinor,
    expenseTransactionId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Wish &&
          other.id == this.id &&
          other.name == this.name &&
          other.priceMinor == this.priceMinor &&
          other.plan == this.plan &&
          other.targetMonth == this.targetMonth &&
          other.monthlyMinor == this.monthlyMinor &&
          other.note == this.note &&
          other.createdAtUtc == this.createdAtUtc &&
          other.doneDay == this.doneDay &&
          other.paidMinor == this.paidMinor &&
          other.expenseTransactionId == this.expenseTransactionId);
}

class WishesCompanion extends UpdateCompanion<Wish> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> priceMinor;
  final Value<String> plan;
  final Value<String?> targetMonth;
  final Value<int?> monthlyMinor;
  final Value<String> note;
  final Value<String> createdAtUtc;
  final Value<String?> doneDay;
  final Value<int?> paidMinor;
  final Value<String?> expenseTransactionId;
  final Value<int> rowid;
  const WishesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.priceMinor = const Value.absent(),
    this.plan = const Value.absent(),
    this.targetMonth = const Value.absent(),
    this.monthlyMinor = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAtUtc = const Value.absent(),
    this.doneDay = const Value.absent(),
    this.paidMinor = const Value.absent(),
    this.expenseTransactionId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WishesCompanion.insert({
    required String id,
    required String name,
    required int priceMinor,
    required String plan,
    this.targetMonth = const Value.absent(),
    this.monthlyMinor = const Value.absent(),
    this.note = const Value.absent(),
    required String createdAtUtc,
    this.doneDay = const Value.absent(),
    this.paidMinor = const Value.absent(),
    this.expenseTransactionId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       priceMinor = Value(priceMinor),
       plan = Value(plan),
       createdAtUtc = Value(createdAtUtc);
  static Insertable<Wish> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? priceMinor,
    Expression<String>? plan,
    Expression<String>? targetMonth,
    Expression<int>? monthlyMinor,
    Expression<String>? note,
    Expression<String>? createdAtUtc,
    Expression<String>? doneDay,
    Expression<int>? paidMinor,
    Expression<String>? expenseTransactionId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (priceMinor != null) 'price_minor': priceMinor,
      if (plan != null) 'plan': plan,
      if (targetMonth != null) 'target_month': targetMonth,
      if (monthlyMinor != null) 'monthly_minor': monthlyMinor,
      if (note != null) 'note': note,
      if (createdAtUtc != null) 'created_at_utc': createdAtUtc,
      if (doneDay != null) 'done_day': doneDay,
      if (paidMinor != null) 'paid_minor': paidMinor,
      if (expenseTransactionId != null)
        'expense_transaction_id': expenseTransactionId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WishesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? priceMinor,
    Value<String>? plan,
    Value<String?>? targetMonth,
    Value<int?>? monthlyMinor,
    Value<String>? note,
    Value<String>? createdAtUtc,
    Value<String?>? doneDay,
    Value<int?>? paidMinor,
    Value<String?>? expenseTransactionId,
    Value<int>? rowid,
  }) {
    return WishesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      priceMinor: priceMinor ?? this.priceMinor,
      plan: plan ?? this.plan,
      targetMonth: targetMonth ?? this.targetMonth,
      monthlyMinor: monthlyMinor ?? this.monthlyMinor,
      note: note ?? this.note,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      doneDay: doneDay ?? this.doneDay,
      paidMinor: paidMinor ?? this.paidMinor,
      expenseTransactionId: expenseTransactionId ?? this.expenseTransactionId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (priceMinor.present) {
      map['price_minor'] = Variable<int>(priceMinor.value);
    }
    if (plan.present) {
      map['plan'] = Variable<String>(plan.value);
    }
    if (targetMonth.present) {
      map['target_month'] = Variable<String>(targetMonth.value);
    }
    if (monthlyMinor.present) {
      map['monthly_minor'] = Variable<int>(monthlyMinor.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAtUtc.present) {
      map['created_at_utc'] = Variable<String>(createdAtUtc.value);
    }
    if (doneDay.present) {
      map['done_day'] = Variable<String>(doneDay.value);
    }
    if (paidMinor.present) {
      map['paid_minor'] = Variable<int>(paidMinor.value);
    }
    if (expenseTransactionId.present) {
      map['expense_transaction_id'] = Variable<String>(
        expenseTransactionId.value,
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WishesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('priceMinor: $priceMinor, ')
          ..write('plan: $plan, ')
          ..write('targetMonth: $targetMonth, ')
          ..write('monthlyMinor: $monthlyMinor, ')
          ..write('note: $note, ')
          ..write('createdAtUtc: $createdAtUtc, ')
          ..write('doneDay: $doneDay, ')
          ..write('paidMinor: $paidMinor, ')
          ..write('expenseTransactionId: $expenseTransactionId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WishEntriesTable extends WishEntries
    with TableInfo<$WishEntriesTable, WishEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WishEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wishIdMeta = const VerificationMeta('wishId');
  @override
  late final GeneratedColumn<String> wishId = GeneratedColumn<String>(
    'wish_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES wishes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<String> month = GeneratedColumn<String>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _madeAtUtcMeta = const VerificationMeta(
    'madeAtUtc',
  );
  @override
  late final GeneratedColumn<String> madeAtUtc = GeneratedColumn<String>(
    'made_at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startMeta = const VerificationMeta('start');
  @override
  late final GeneratedColumn<bool> start = GeneratedColumn<bool>(
    'start',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("start" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    wishId,
    amountMinor,
    month,
    day,
    madeAtUtc,
    start,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'wish_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<WishEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('wish_id')) {
      context.handle(
        _wishIdMeta,
        wishId.isAcceptableOrUnknown(data['wish_id']!, _wishIdMeta),
      );
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('made_at_utc')) {
      context.handle(
        _madeAtUtcMeta,
        madeAtUtc.isAcceptableOrUnknown(data['made_at_utc']!, _madeAtUtcMeta),
      );
    } else if (isInserting) {
      context.missing(_madeAtUtcMeta);
    }
    if (data.containsKey('start')) {
      context.handle(
        _startMeta,
        start.isAcceptableOrUnknown(data['start']!, _startMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WishEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WishEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      wishId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wish_id'],
      ),
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      madeAtUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}made_at_utc'],
      )!,
      start: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}start'],
      )!,
    );
  }

  @override
  $WishEntriesTable createAlias(String alias) {
    return $WishEntriesTable(attachedDatabase, alias);
  }
}

class WishEntry extends DataClass implements Insertable<WishEntry> {
  final String id;

  /// Null for a correction that only adjusts one month ("kept").
  final String? wishId;

  /// Negative when taken back or returned to the budget.
  final int amountMinor;

  /// The budget month this entry counts against, `yyyy-MM`.
  final String month;
  final String day;
  final String madeAtUtc;

  /// True for "Saved already": its money never touches the monthly budget.
  final bool start;
  const WishEntry({
    required this.id,
    this.wishId,
    required this.amountMinor,
    required this.month,
    required this.day,
    required this.madeAtUtc,
    required this.start,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || wishId != null) {
      map['wish_id'] = Variable<String>(wishId);
    }
    map['amount_minor'] = Variable<int>(amountMinor);
    map['month'] = Variable<String>(month);
    map['day'] = Variable<String>(day);
    map['made_at_utc'] = Variable<String>(madeAtUtc);
    map['start'] = Variable<bool>(start);
    return map;
  }

  WishEntriesCompanion toCompanion(bool nullToAbsent) {
    return WishEntriesCompanion(
      id: Value(id),
      wishId: wishId == null && nullToAbsent
          ? const Value.absent()
          : Value(wishId),
      amountMinor: Value(amountMinor),
      month: Value(month),
      day: Value(day),
      madeAtUtc: Value(madeAtUtc),
      start: Value(start),
    );
  }

  factory WishEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WishEntry(
      id: serializer.fromJson<String>(json['id']),
      wishId: serializer.fromJson<String?>(json['wishId']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      month: serializer.fromJson<String>(json['month']),
      day: serializer.fromJson<String>(json['day']),
      madeAtUtc: serializer.fromJson<String>(json['madeAtUtc']),
      start: serializer.fromJson<bool>(json['start']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'wishId': serializer.toJson<String?>(wishId),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'month': serializer.toJson<String>(month),
      'day': serializer.toJson<String>(day),
      'madeAtUtc': serializer.toJson<String>(madeAtUtc),
      'start': serializer.toJson<bool>(start),
    };
  }

  WishEntry copyWith({
    String? id,
    Value<String?> wishId = const Value.absent(),
    int? amountMinor,
    String? month,
    String? day,
    String? madeAtUtc,
    bool? start,
  }) => WishEntry(
    id: id ?? this.id,
    wishId: wishId.present ? wishId.value : this.wishId,
    amountMinor: amountMinor ?? this.amountMinor,
    month: month ?? this.month,
    day: day ?? this.day,
    madeAtUtc: madeAtUtc ?? this.madeAtUtc,
    start: start ?? this.start,
  );
  WishEntry copyWithCompanion(WishEntriesCompanion data) {
    return WishEntry(
      id: data.id.present ? data.id.value : this.id,
      wishId: data.wishId.present ? data.wishId.value : this.wishId,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      month: data.month.present ? data.month.value : this.month,
      day: data.day.present ? data.day.value : this.day,
      madeAtUtc: data.madeAtUtc.present ? data.madeAtUtc.value : this.madeAtUtc,
      start: data.start.present ? data.start.value : this.start,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WishEntry(')
          ..write('id: $id, ')
          ..write('wishId: $wishId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('month: $month, ')
          ..write('day: $day, ')
          ..write('madeAtUtc: $madeAtUtc, ')
          ..write('start: $start')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, wishId, amountMinor, month, day, madeAtUtc, start);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WishEntry &&
          other.id == this.id &&
          other.wishId == this.wishId &&
          other.amountMinor == this.amountMinor &&
          other.month == this.month &&
          other.day == this.day &&
          other.madeAtUtc == this.madeAtUtc &&
          other.start == this.start);
}

class WishEntriesCompanion extends UpdateCompanion<WishEntry> {
  final Value<String> id;
  final Value<String?> wishId;
  final Value<int> amountMinor;
  final Value<String> month;
  final Value<String> day;
  final Value<String> madeAtUtc;
  final Value<bool> start;
  final Value<int> rowid;
  const WishEntriesCompanion({
    this.id = const Value.absent(),
    this.wishId = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.month = const Value.absent(),
    this.day = const Value.absent(),
    this.madeAtUtc = const Value.absent(),
    this.start = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WishEntriesCompanion.insert({
    required String id,
    this.wishId = const Value.absent(),
    required int amountMinor,
    required String month,
    required String day,
    required String madeAtUtc,
    this.start = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       amountMinor = Value(amountMinor),
       month = Value(month),
       day = Value(day),
       madeAtUtc = Value(madeAtUtc);
  static Insertable<WishEntry> custom({
    Expression<String>? id,
    Expression<String>? wishId,
    Expression<int>? amountMinor,
    Expression<String>? month,
    Expression<String>? day,
    Expression<String>? madeAtUtc,
    Expression<bool>? start,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (wishId != null) 'wish_id': wishId,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (month != null) 'month': month,
      if (day != null) 'day': day,
      if (madeAtUtc != null) 'made_at_utc': madeAtUtc,
      if (start != null) 'start': start,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WishEntriesCompanion copyWith({
    Value<String>? id,
    Value<String?>? wishId,
    Value<int>? amountMinor,
    Value<String>? month,
    Value<String>? day,
    Value<String>? madeAtUtc,
    Value<bool>? start,
    Value<int>? rowid,
  }) {
    return WishEntriesCompanion(
      id: id ?? this.id,
      wishId: wishId ?? this.wishId,
      amountMinor: amountMinor ?? this.amountMinor,
      month: month ?? this.month,
      day: day ?? this.day,
      madeAtUtc: madeAtUtc ?? this.madeAtUtc,
      start: start ?? this.start,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (wishId.present) {
      map['wish_id'] = Variable<String>(wishId.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (month.present) {
      map['month'] = Variable<String>(month.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (madeAtUtc.present) {
      map['made_at_utc'] = Variable<String>(madeAtUtc.value);
    }
    if (start.present) {
      map['start'] = Variable<bool>(start.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WishEntriesCompanion(')
          ..write('id: $id, ')
          ..write('wishId: $wishId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('month: $month, ')
          ..write('day: $day, ')
          ..write('madeAtUtc: $madeAtUtc, ')
          ..write('start: $start, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings with TableInfo<$SettingsTable, Setting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  List<GeneratedColumn> get $columns => [key, type, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<Setting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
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
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Setting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Setting(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class Setting extends DataClass implements Insertable<Setting> {
  final String key;
  final String type;
  final String value;
  const Setting({required this.key, required this.type, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['type'] = Variable<String>(type);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(
      key: Value(key),
      type: Value(type),
      value: Value(value),
    );
  }

  factory Setting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Setting(
      key: serializer.fromJson<String>(json['key']),
      type: serializer.fromJson<String>(json['type']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'type': serializer.toJson<String>(type),
      'value': serializer.toJson<String>(value),
    };
  }

  Setting copyWith({String? key, String? type, String? value}) => Setting(
    key: key ?? this.key,
    type: type ?? this.type,
    value: value ?? this.value,
  );
  Setting copyWithCompanion(SettingsCompanion data) {
    return Setting(
      key: data.key.present ? data.key.value : this.key,
      type: data.type.present ? data.type.value : this.type,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Setting(')
          ..write('key: $key, ')
          ..write('type: $type, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, type, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Setting &&
          other.key == this.key &&
          other.type == this.type &&
          other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<Setting> {
  final Value<String> key;
  final Value<String> type;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.type = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String type,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       type = Value(type),
       value = Value(value);
  static Insertable<Setting> custom({
    Expression<String>? key,
    Expression<String>? type,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (type != null) 'type': type,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? type,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      type: type ?? this.type,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('type: $type, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChangeLogsTable extends ChangeLogs
    with TableInfo<$ChangeLogsTable, ChangeLog> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChangeLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atUtcMeta = const VerificationMeta('atUtc');
  @override
  late final GeneratedColumn<String> atUtc = GeneratedColumn<String>(
    'at_utc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _zoneMeta = const VerificationMeta('zone');
  @override
  late final GeneratedColumn<String> zone = GeneratedColumn<String>(
    'zone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whoMeta = const VerificationMeta('who');
  @override
  late final GeneratedColumn<String> who = GeneratedColumn<String>(
    'who',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _beforeStateMeta = const VerificationMeta(
    'beforeState',
  );
  @override
  late final GeneratedColumn<String> beforeState = GeneratedColumn<String>(
    'before_state',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _afterStateMeta = const VerificationMeta(
    'afterState',
  );
  @override
  late final GeneratedColumn<String> afterState = GeneratedColumn<String>(
    'after_state',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _visibleMeta = const VerificationMeta(
    'visible',
  );
  @override
  late final GeneratedColumn<bool> visible = GeneratedColumn<bool>(
    'visible',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("visible" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _undoneMeta = const VerificationMeta('undone');
  @override
  late final GeneratedColumn<bool> undone = GeneratedColumn<bool>(
    'undone',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("undone" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _undoOfMeta = const VerificationMeta('undoOf');
  @override
  late final GeneratedColumn<String> undoOf = GeneratedColumn<String>(
    'undo_of',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    seq,
    atUtc,
    day,
    zone,
    who,
    kind,
    summary,
    beforeState,
    afterState,
    visible,
    undone,
    undoOf,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'change_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChangeLog> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    } else if (isInserting) {
      context.missing(_seqMeta);
    }
    if (data.containsKey('at_utc')) {
      context.handle(
        _atUtcMeta,
        atUtc.isAcceptableOrUnknown(data['at_utc']!, _atUtcMeta),
      );
    } else if (isInserting) {
      context.missing(_atUtcMeta);
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('zone')) {
      context.handle(
        _zoneMeta,
        zone.isAcceptableOrUnknown(data['zone']!, _zoneMeta),
      );
    } else if (isInserting) {
      context.missing(_zoneMeta);
    }
    if (data.containsKey('who')) {
      context.handle(
        _whoMeta,
        who.isAcceptableOrUnknown(data['who']!, _whoMeta),
      );
    } else if (isInserting) {
      context.missing(_whoMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    } else if (isInserting) {
      context.missing(_summaryMeta);
    }
    if (data.containsKey('before_state')) {
      context.handle(
        _beforeStateMeta,
        beforeState.isAcceptableOrUnknown(
          data['before_state']!,
          _beforeStateMeta,
        ),
      );
    }
    if (data.containsKey('after_state')) {
      context.handle(
        _afterStateMeta,
        afterState.isAcceptableOrUnknown(data['after_state']!, _afterStateMeta),
      );
    }
    if (data.containsKey('visible')) {
      context.handle(
        _visibleMeta,
        visible.isAcceptableOrUnknown(data['visible']!, _visibleMeta),
      );
    }
    if (data.containsKey('undone')) {
      context.handle(
        _undoneMeta,
        undone.isAcceptableOrUnknown(data['undone']!, _undoneMeta),
      );
    }
    if (data.containsKey('undo_of')) {
      context.handle(
        _undoOfMeta,
        undoOf.isAcceptableOrUnknown(data['undo_of']!, _undoOfMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ChangeLog map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChangeLog(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      atUtc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}at_utc'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
      zone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}zone'],
      )!,
      who: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      )!,
      beforeState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}before_state'],
      ),
      afterState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}after_state'],
      ),
      visible: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}visible'],
      )!,
      undone: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}undone'],
      )!,
      undoOf: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}undo_of'],
      ),
    );
  }

  @override
  $ChangeLogsTable createAlias(String alias) {
    return $ChangeLogsTable(attachedDatabase, alias);
  }
}

class ChangeLog extends DataClass implements Insertable<ChangeLog> {
  final String id;

  /// Monotonic ordering, assigned inside the writing transaction.
  final int seq;

  /// When the change happened: UTC instant plus the local day it belongs to.
  final String atUtc;
  final String day;
  final String zone;

  /// 'user' or 'aurora'.
  final String who;

  /// 'task', 'habit', 'food', 'money', 'calendar', 'settings' or 'memory'.
  final String kind;

  /// The readable sentence shown in Analytics, e.g. "Finished Gym".
  final String summary;

  /// JSON map of target -> before snapshot (null = did not exist).
  final String? beforeState;

  /// JSON map of target -> after snapshot (null = was deleted).
  final String? afterState;

  /// False while change tracking is off: kept for Undo, hidden from history.
  final bool visible;
  final bool undone;

  /// The change this row undid, if it is an undo row.
  final String? undoOf;
  const ChangeLog({
    required this.id,
    required this.seq,
    required this.atUtc,
    required this.day,
    required this.zone,
    required this.who,
    required this.kind,
    required this.summary,
    this.beforeState,
    this.afterState,
    required this.visible,
    required this.undone,
    this.undoOf,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['seq'] = Variable<int>(seq);
    map['at_utc'] = Variable<String>(atUtc);
    map['day'] = Variable<String>(day);
    map['zone'] = Variable<String>(zone);
    map['who'] = Variable<String>(who);
    map['kind'] = Variable<String>(kind);
    map['summary'] = Variable<String>(summary);
    if (!nullToAbsent || beforeState != null) {
      map['before_state'] = Variable<String>(beforeState);
    }
    if (!nullToAbsent || afterState != null) {
      map['after_state'] = Variable<String>(afterState);
    }
    map['visible'] = Variable<bool>(visible);
    map['undone'] = Variable<bool>(undone);
    if (!nullToAbsent || undoOf != null) {
      map['undo_of'] = Variable<String>(undoOf);
    }
    return map;
  }

  ChangeLogsCompanion toCompanion(bool nullToAbsent) {
    return ChangeLogsCompanion(
      id: Value(id),
      seq: Value(seq),
      atUtc: Value(atUtc),
      day: Value(day),
      zone: Value(zone),
      who: Value(who),
      kind: Value(kind),
      summary: Value(summary),
      beforeState: beforeState == null && nullToAbsent
          ? const Value.absent()
          : Value(beforeState),
      afterState: afterState == null && nullToAbsent
          ? const Value.absent()
          : Value(afterState),
      visible: Value(visible),
      undone: Value(undone),
      undoOf: undoOf == null && nullToAbsent
          ? const Value.absent()
          : Value(undoOf),
    );
  }

  factory ChangeLog.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChangeLog(
      id: serializer.fromJson<String>(json['id']),
      seq: serializer.fromJson<int>(json['seq']),
      atUtc: serializer.fromJson<String>(json['atUtc']),
      day: serializer.fromJson<String>(json['day']),
      zone: serializer.fromJson<String>(json['zone']),
      who: serializer.fromJson<String>(json['who']),
      kind: serializer.fromJson<String>(json['kind']),
      summary: serializer.fromJson<String>(json['summary']),
      beforeState: serializer.fromJson<String?>(json['beforeState']),
      afterState: serializer.fromJson<String?>(json['afterState']),
      visible: serializer.fromJson<bool>(json['visible']),
      undone: serializer.fromJson<bool>(json['undone']),
      undoOf: serializer.fromJson<String?>(json['undoOf']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'seq': serializer.toJson<int>(seq),
      'atUtc': serializer.toJson<String>(atUtc),
      'day': serializer.toJson<String>(day),
      'zone': serializer.toJson<String>(zone),
      'who': serializer.toJson<String>(who),
      'kind': serializer.toJson<String>(kind),
      'summary': serializer.toJson<String>(summary),
      'beforeState': serializer.toJson<String?>(beforeState),
      'afterState': serializer.toJson<String?>(afterState),
      'visible': serializer.toJson<bool>(visible),
      'undone': serializer.toJson<bool>(undone),
      'undoOf': serializer.toJson<String?>(undoOf),
    };
  }

  ChangeLog copyWith({
    String? id,
    int? seq,
    String? atUtc,
    String? day,
    String? zone,
    String? who,
    String? kind,
    String? summary,
    Value<String?> beforeState = const Value.absent(),
    Value<String?> afterState = const Value.absent(),
    bool? visible,
    bool? undone,
    Value<String?> undoOf = const Value.absent(),
  }) => ChangeLog(
    id: id ?? this.id,
    seq: seq ?? this.seq,
    atUtc: atUtc ?? this.atUtc,
    day: day ?? this.day,
    zone: zone ?? this.zone,
    who: who ?? this.who,
    kind: kind ?? this.kind,
    summary: summary ?? this.summary,
    beforeState: beforeState.present ? beforeState.value : this.beforeState,
    afterState: afterState.present ? afterState.value : this.afterState,
    visible: visible ?? this.visible,
    undone: undone ?? this.undone,
    undoOf: undoOf.present ? undoOf.value : this.undoOf,
  );
  ChangeLog copyWithCompanion(ChangeLogsCompanion data) {
    return ChangeLog(
      id: data.id.present ? data.id.value : this.id,
      seq: data.seq.present ? data.seq.value : this.seq,
      atUtc: data.atUtc.present ? data.atUtc.value : this.atUtc,
      day: data.day.present ? data.day.value : this.day,
      zone: data.zone.present ? data.zone.value : this.zone,
      who: data.who.present ? data.who.value : this.who,
      kind: data.kind.present ? data.kind.value : this.kind,
      summary: data.summary.present ? data.summary.value : this.summary,
      beforeState: data.beforeState.present
          ? data.beforeState.value
          : this.beforeState,
      afterState: data.afterState.present
          ? data.afterState.value
          : this.afterState,
      visible: data.visible.present ? data.visible.value : this.visible,
      undone: data.undone.present ? data.undone.value : this.undone,
      undoOf: data.undoOf.present ? data.undoOf.value : this.undoOf,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChangeLog(')
          ..write('id: $id, ')
          ..write('seq: $seq, ')
          ..write('atUtc: $atUtc, ')
          ..write('day: $day, ')
          ..write('zone: $zone, ')
          ..write('who: $who, ')
          ..write('kind: $kind, ')
          ..write('summary: $summary, ')
          ..write('beforeState: $beforeState, ')
          ..write('afterState: $afterState, ')
          ..write('visible: $visible, ')
          ..write('undone: $undone, ')
          ..write('undoOf: $undoOf')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    seq,
    atUtc,
    day,
    zone,
    who,
    kind,
    summary,
    beforeState,
    afterState,
    visible,
    undone,
    undoOf,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChangeLog &&
          other.id == this.id &&
          other.seq == this.seq &&
          other.atUtc == this.atUtc &&
          other.day == this.day &&
          other.zone == this.zone &&
          other.who == this.who &&
          other.kind == this.kind &&
          other.summary == this.summary &&
          other.beforeState == this.beforeState &&
          other.afterState == this.afterState &&
          other.visible == this.visible &&
          other.undone == this.undone &&
          other.undoOf == this.undoOf);
}

class ChangeLogsCompanion extends UpdateCompanion<ChangeLog> {
  final Value<String> id;
  final Value<int> seq;
  final Value<String> atUtc;
  final Value<String> day;
  final Value<String> zone;
  final Value<String> who;
  final Value<String> kind;
  final Value<String> summary;
  final Value<String?> beforeState;
  final Value<String?> afterState;
  final Value<bool> visible;
  final Value<bool> undone;
  final Value<String?> undoOf;
  final Value<int> rowid;
  const ChangeLogsCompanion({
    this.id = const Value.absent(),
    this.seq = const Value.absent(),
    this.atUtc = const Value.absent(),
    this.day = const Value.absent(),
    this.zone = const Value.absent(),
    this.who = const Value.absent(),
    this.kind = const Value.absent(),
    this.summary = const Value.absent(),
    this.beforeState = const Value.absent(),
    this.afterState = const Value.absent(),
    this.visible = const Value.absent(),
    this.undone = const Value.absent(),
    this.undoOf = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChangeLogsCompanion.insert({
    required String id,
    required int seq,
    required String atUtc,
    required String day,
    required String zone,
    required String who,
    required String kind,
    required String summary,
    this.beforeState = const Value.absent(),
    this.afterState = const Value.absent(),
    this.visible = const Value.absent(),
    this.undone = const Value.absent(),
    this.undoOf = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       seq = Value(seq),
       atUtc = Value(atUtc),
       day = Value(day),
       zone = Value(zone),
       who = Value(who),
       kind = Value(kind),
       summary = Value(summary);
  static Insertable<ChangeLog> custom({
    Expression<String>? id,
    Expression<int>? seq,
    Expression<String>? atUtc,
    Expression<String>? day,
    Expression<String>? zone,
    Expression<String>? who,
    Expression<String>? kind,
    Expression<String>? summary,
    Expression<String>? beforeState,
    Expression<String>? afterState,
    Expression<bool>? visible,
    Expression<bool>? undone,
    Expression<String>? undoOf,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (seq != null) 'seq': seq,
      if (atUtc != null) 'at_utc': atUtc,
      if (day != null) 'day': day,
      if (zone != null) 'zone': zone,
      if (who != null) 'who': who,
      if (kind != null) 'kind': kind,
      if (summary != null) 'summary': summary,
      if (beforeState != null) 'before_state': beforeState,
      if (afterState != null) 'after_state': afterState,
      if (visible != null) 'visible': visible,
      if (undone != null) 'undone': undone,
      if (undoOf != null) 'undo_of': undoOf,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChangeLogsCompanion copyWith({
    Value<String>? id,
    Value<int>? seq,
    Value<String>? atUtc,
    Value<String>? day,
    Value<String>? zone,
    Value<String>? who,
    Value<String>? kind,
    Value<String>? summary,
    Value<String?>? beforeState,
    Value<String?>? afterState,
    Value<bool>? visible,
    Value<bool>? undone,
    Value<String?>? undoOf,
    Value<int>? rowid,
  }) {
    return ChangeLogsCompanion(
      id: id ?? this.id,
      seq: seq ?? this.seq,
      atUtc: atUtc ?? this.atUtc,
      day: day ?? this.day,
      zone: zone ?? this.zone,
      who: who ?? this.who,
      kind: kind ?? this.kind,
      summary: summary ?? this.summary,
      beforeState: beforeState ?? this.beforeState,
      afterState: afterState ?? this.afterState,
      visible: visible ?? this.visible,
      undone: undone ?? this.undone,
      undoOf: undoOf ?? this.undoOf,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (atUtc.present) {
      map['at_utc'] = Variable<String>(atUtc.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (zone.present) {
      map['zone'] = Variable<String>(zone.value);
    }
    if (who.present) {
      map['who'] = Variable<String>(who.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (beforeState.present) {
      map['before_state'] = Variable<String>(beforeState.value);
    }
    if (afterState.present) {
      map['after_state'] = Variable<String>(afterState.value);
    }
    if (visible.present) {
      map['visible'] = Variable<bool>(visible.value);
    }
    if (undone.present) {
      map['undone'] = Variable<bool>(undone.value);
    }
    if (undoOf.present) {
      map['undo_of'] = Variable<String>(undoOf.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChangeLogsCompanion(')
          ..write('id: $id, ')
          ..write('seq: $seq, ')
          ..write('atUtc: $atUtc, ')
          ..write('day: $day, ')
          ..write('zone: $zone, ')
          ..write('who: $who, ')
          ..write('kind: $kind, ')
          ..write('summary: $summary, ')
          ..write('beforeState: $beforeState, ')
          ..write('afterState: $afterState, ')
          ..write('visible: $visible, ')
          ..write('undone: $undone, ')
          ..write('undoOf: $undoOf, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChangeTargetsTable extends ChangeTargets
    with TableInfo<$ChangeTargetsTable, ChangeTarget> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChangeTargetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _changeIdMeta = const VerificationMeta(
    'changeId',
  );
  @override
  late final GeneratedColumn<String> changeId = GeneratedColumn<String>(
    'change_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES change_logs (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [changeId, target];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'change_targets';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChangeTarget> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('change_id')) {
      context.handle(
        _changeIdMeta,
        changeId.isAcceptableOrUnknown(data['change_id']!, _changeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_changeIdMeta);
    }
    if (data.containsKey('target')) {
      context.handle(
        _targetMeta,
        target.isAcceptableOrUnknown(data['target']!, _targetMeta),
      );
    } else if (isInserting) {
      context.missing(_targetMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {changeId, target};
  @override
  ChangeTarget map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChangeTarget(
      changeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}change_id'],
      )!,
      target: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target'],
      )!,
    );
  }

  @override
  $ChangeTargetsTable createAlias(String alias) {
    return $ChangeTargetsTable(attachedDatabase, alias);
  }
}

class ChangeTarget extends DataClass implements Insertable<ChangeTarget> {
  final String changeId;
  final String target;
  const ChangeTarget({required this.changeId, required this.target});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['change_id'] = Variable<String>(changeId);
    map['target'] = Variable<String>(target);
    return map;
  }

  ChangeTargetsCompanion toCompanion(bool nullToAbsent) {
    return ChangeTargetsCompanion(
      changeId: Value(changeId),
      target: Value(target),
    );
  }

  factory ChangeTarget.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChangeTarget(
      changeId: serializer.fromJson<String>(json['changeId']),
      target: serializer.fromJson<String>(json['target']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'changeId': serializer.toJson<String>(changeId),
      'target': serializer.toJson<String>(target),
    };
  }

  ChangeTarget copyWith({String? changeId, String? target}) => ChangeTarget(
    changeId: changeId ?? this.changeId,
    target: target ?? this.target,
  );
  ChangeTarget copyWithCompanion(ChangeTargetsCompanion data) {
    return ChangeTarget(
      changeId: data.changeId.present ? data.changeId.value : this.changeId,
      target: data.target.present ? data.target.value : this.target,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChangeTarget(')
          ..write('changeId: $changeId, ')
          ..write('target: $target')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(changeId, target);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChangeTarget &&
          other.changeId == this.changeId &&
          other.target == this.target);
}

class ChangeTargetsCompanion extends UpdateCompanion<ChangeTarget> {
  final Value<String> changeId;
  final Value<String> target;
  final Value<int> rowid;
  const ChangeTargetsCompanion({
    this.changeId = const Value.absent(),
    this.target = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChangeTargetsCompanion.insert({
    required String changeId,
    required String target,
    this.rowid = const Value.absent(),
  }) : changeId = Value(changeId),
       target = Value(target);
  static Insertable<ChangeTarget> custom({
    Expression<String>? changeId,
    Expression<String>? target,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (changeId != null) 'change_id': changeId,
      if (target != null) 'target': target,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChangeTargetsCompanion copyWith({
    Value<String>? changeId,
    Value<String>? target,
    Value<int>? rowid,
  }) {
    return ChangeTargetsCompanion(
      changeId: changeId ?? this.changeId,
      target: target ?? this.target,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (changeId.present) {
      map['change_id'] = Variable<String>(changeId.value);
    }
    if (target.present) {
      map['target'] = Variable<String>(target.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChangeTargetsCompanion(')
          ..write('changeId: $changeId, ')
          ..write('target: $target, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncMarksTable extends SyncMarks
    with TableInfo<$SyncMarksTable, SyncMark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncMarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _tblMeta = const VerificationMeta('tbl');
  @override
  late final GeneratedColumn<String> tbl = GeneratedColumn<String>(
    'tbl',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pkMeta = const VerificationMeta('pk');
  @override
  late final GeneratedColumn<String> pk = GeneratedColumn<String>(
    'pk',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stampMeta = const VerificationMeta('stamp');
  @override
  late final GeneratedColumn<int> stamp = GeneratedColumn<int>(
    'stamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dirtyMeta = const VerificationMeta('dirty');
  @override
  late final GeneratedColumn<bool> dirty = GeneratedColumn<bool>(
    'dirty',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("dirty" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sentMeta = const VerificationMeta('sent');
  @override
  late final GeneratedColumn<String> sent = GeneratedColumn<String>(
    'sent',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _seenMeta = const VerificationMeta('seen');
  @override
  late final GeneratedColumn<int> seen = GeneratedColumn<int>(
    'seen',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [tbl, pk, stamp, dirty, sent, seen];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_marks';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncMark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('tbl')) {
      context.handle(
        _tblMeta,
        tbl.isAcceptableOrUnknown(data['tbl']!, _tblMeta),
      );
    } else if (isInserting) {
      context.missing(_tblMeta);
    }
    if (data.containsKey('pk')) {
      context.handle(_pkMeta, pk.isAcceptableOrUnknown(data['pk']!, _pkMeta));
    } else if (isInserting) {
      context.missing(_pkMeta);
    }
    if (data.containsKey('stamp')) {
      context.handle(
        _stampMeta,
        stamp.isAcceptableOrUnknown(data['stamp']!, _stampMeta),
      );
    } else if (isInserting) {
      context.missing(_stampMeta);
    }
    if (data.containsKey('dirty')) {
      context.handle(
        _dirtyMeta,
        dirty.isAcceptableOrUnknown(data['dirty']!, _dirtyMeta),
      );
    }
    if (data.containsKey('sent')) {
      context.handle(
        _sentMeta,
        sent.isAcceptableOrUnknown(data['sent']!, _sentMeta),
      );
    }
    if (data.containsKey('seen')) {
      context.handle(
        _seenMeta,
        seen.isAcceptableOrUnknown(data['seen']!, _seenMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {tbl, pk};
  @override
  SyncMark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncMark(
      tbl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tbl'],
      )!,
      pk: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pk'],
      )!,
      stamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stamp'],
      )!,
      dirty: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}dirty'],
      )!,
      sent: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sent'],
      ),
      seen: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seen'],
      )!,
    );
  }

  @override
  $SyncMarksTable createAlias(String alias) {
    return $SyncMarksTable(attachedDatabase, alias);
  }
}

class SyncMark extends DataClass implements Insertable<SyncMark> {
  final String tbl;
  final String pk;
  final int stamp;
  final bool dirty;
  final String? sent;

  /// The highest stamp of this row known to be online. An older version is
  /// never taken from there again. Added in schema version 7.
  final int seen;
  const SyncMark({
    required this.tbl,
    required this.pk,
    required this.stamp,
    required this.dirty,
    this.sent,
    required this.seen,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['tbl'] = Variable<String>(tbl);
    map['pk'] = Variable<String>(pk);
    map['stamp'] = Variable<int>(stamp);
    map['dirty'] = Variable<bool>(dirty);
    if (!nullToAbsent || sent != null) {
      map['sent'] = Variable<String>(sent);
    }
    map['seen'] = Variable<int>(seen);
    return map;
  }

  SyncMarksCompanion toCompanion(bool nullToAbsent) {
    return SyncMarksCompanion(
      tbl: Value(tbl),
      pk: Value(pk),
      stamp: Value(stamp),
      dirty: Value(dirty),
      sent: sent == null && nullToAbsent ? const Value.absent() : Value(sent),
      seen: Value(seen),
    );
  }

  factory SyncMark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncMark(
      tbl: serializer.fromJson<String>(json['tbl']),
      pk: serializer.fromJson<String>(json['pk']),
      stamp: serializer.fromJson<int>(json['stamp']),
      dirty: serializer.fromJson<bool>(json['dirty']),
      sent: serializer.fromJson<String?>(json['sent']),
      seen: serializer.fromJson<int>(json['seen']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'tbl': serializer.toJson<String>(tbl),
      'pk': serializer.toJson<String>(pk),
      'stamp': serializer.toJson<int>(stamp),
      'dirty': serializer.toJson<bool>(dirty),
      'sent': serializer.toJson<String?>(sent),
      'seen': serializer.toJson<int>(seen),
    };
  }

  SyncMark copyWith({
    String? tbl,
    String? pk,
    int? stamp,
    bool? dirty,
    Value<String?> sent = const Value.absent(),
    int? seen,
  }) => SyncMark(
    tbl: tbl ?? this.tbl,
    pk: pk ?? this.pk,
    stamp: stamp ?? this.stamp,
    dirty: dirty ?? this.dirty,
    sent: sent.present ? sent.value : this.sent,
    seen: seen ?? this.seen,
  );
  SyncMark copyWithCompanion(SyncMarksCompanion data) {
    return SyncMark(
      tbl: data.tbl.present ? data.tbl.value : this.tbl,
      pk: data.pk.present ? data.pk.value : this.pk,
      stamp: data.stamp.present ? data.stamp.value : this.stamp,
      dirty: data.dirty.present ? data.dirty.value : this.dirty,
      sent: data.sent.present ? data.sent.value : this.sent,
      seen: data.seen.present ? data.seen.value : this.seen,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncMark(')
          ..write('tbl: $tbl, ')
          ..write('pk: $pk, ')
          ..write('stamp: $stamp, ')
          ..write('dirty: $dirty, ')
          ..write('sent: $sent, ')
          ..write('seen: $seen')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(tbl, pk, stamp, dirty, sent, seen);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncMark &&
          other.tbl == this.tbl &&
          other.pk == this.pk &&
          other.stamp == this.stamp &&
          other.dirty == this.dirty &&
          other.sent == this.sent &&
          other.seen == this.seen);
}

class SyncMarksCompanion extends UpdateCompanion<SyncMark> {
  final Value<String> tbl;
  final Value<String> pk;
  final Value<int> stamp;
  final Value<bool> dirty;
  final Value<String?> sent;
  final Value<int> seen;
  final Value<int> rowid;
  const SyncMarksCompanion({
    this.tbl = const Value.absent(),
    this.pk = const Value.absent(),
    this.stamp = const Value.absent(),
    this.dirty = const Value.absent(),
    this.sent = const Value.absent(),
    this.seen = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncMarksCompanion.insert({
    required String tbl,
    required String pk,
    required int stamp,
    this.dirty = const Value.absent(),
    this.sent = const Value.absent(),
    this.seen = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : tbl = Value(tbl),
       pk = Value(pk),
       stamp = Value(stamp);
  static Insertable<SyncMark> custom({
    Expression<String>? tbl,
    Expression<String>? pk,
    Expression<int>? stamp,
    Expression<bool>? dirty,
    Expression<String>? sent,
    Expression<int>? seen,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (tbl != null) 'tbl': tbl,
      if (pk != null) 'pk': pk,
      if (stamp != null) 'stamp': stamp,
      if (dirty != null) 'dirty': dirty,
      if (sent != null) 'sent': sent,
      if (seen != null) 'seen': seen,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncMarksCompanion copyWith({
    Value<String>? tbl,
    Value<String>? pk,
    Value<int>? stamp,
    Value<bool>? dirty,
    Value<String?>? sent,
    Value<int>? seen,
    Value<int>? rowid,
  }) {
    return SyncMarksCompanion(
      tbl: tbl ?? this.tbl,
      pk: pk ?? this.pk,
      stamp: stamp ?? this.stamp,
      dirty: dirty ?? this.dirty,
      sent: sent ?? this.sent,
      seen: seen ?? this.seen,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (tbl.present) {
      map['tbl'] = Variable<String>(tbl.value);
    }
    if (pk.present) {
      map['pk'] = Variable<String>(pk.value);
    }
    if (stamp.present) {
      map['stamp'] = Variable<int>(stamp.value);
    }
    if (dirty.present) {
      map['dirty'] = Variable<bool>(dirty.value);
    }
    if (sent.present) {
      map['sent'] = Variable<String>(sent.value);
    }
    if (seen.present) {
      map['seen'] = Variable<int>(seen.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncMarksCompanion(')
          ..write('tbl: $tbl, ')
          ..write('pk: $pk, ')
          ..write('stamp: $stamp, ')
          ..write('dirty: $dirty, ')
          ..write('sent: $sent, ')
          ..write('seen: $seen, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncStateTable extends SyncState
    with TableInfo<$SyncStateTable, SyncStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _followingMeta = const VerificationMeta(
    'following',
  );
  @override
  late final GeneratedColumn<bool> following = GeneratedColumn<bool>(
    'following',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("following" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _applyingMeta = const VerificationMeta(
    'applying',
  );
  @override
  late final GeneratedColumn<bool> applying = GeneratedColumn<bool>(
    'applying',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("applying" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastStampMeta = const VerificationMeta(
    'lastStamp',
  );
  @override
  late final GeneratedColumn<int> lastStamp = GeneratedColumn<int>(
    'last_stamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, following, applying, lastStamp];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncStateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('following')) {
      context.handle(
        _followingMeta,
        following.isAcceptableOrUnknown(data['following']!, _followingMeta),
      );
    }
    if (data.containsKey('applying')) {
      context.handle(
        _applyingMeta,
        applying.isAcceptableOrUnknown(data['applying']!, _applyingMeta),
      );
    }
    if (data.containsKey('last_stamp')) {
      context.handle(
        _lastStampMeta,
        lastStamp.isAcceptableOrUnknown(data['last_stamp']!, _lastStampMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncStateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      following: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}following'],
      )!,
      applying: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}applying'],
      )!,
      lastStamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_stamp'],
      )!,
    );
  }

  @override
  $SyncStateTable createAlias(String alias) {
    return $SyncStateTable(attachedDatabase, alias);
  }
}

class SyncStateRow extends DataClass implements Insertable<SyncStateRow> {
  final int id;
  final bool following;
  final bool applying;
  final int lastStamp;
  const SyncStateRow({
    required this.id,
    required this.following,
    required this.applying,
    required this.lastStamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['following'] = Variable<bool>(following);
    map['applying'] = Variable<bool>(applying);
    map['last_stamp'] = Variable<int>(lastStamp);
    return map;
  }

  SyncStateCompanion toCompanion(bool nullToAbsent) {
    return SyncStateCompanion(
      id: Value(id),
      following: Value(following),
      applying: Value(applying),
      lastStamp: Value(lastStamp),
    );
  }

  factory SyncStateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncStateRow(
      id: serializer.fromJson<int>(json['id']),
      following: serializer.fromJson<bool>(json['following']),
      applying: serializer.fromJson<bool>(json['applying']),
      lastStamp: serializer.fromJson<int>(json['lastStamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'following': serializer.toJson<bool>(following),
      'applying': serializer.toJson<bool>(applying),
      'lastStamp': serializer.toJson<int>(lastStamp),
    };
  }

  SyncStateRow copyWith({
    int? id,
    bool? following,
    bool? applying,
    int? lastStamp,
  }) => SyncStateRow(
    id: id ?? this.id,
    following: following ?? this.following,
    applying: applying ?? this.applying,
    lastStamp: lastStamp ?? this.lastStamp,
  );
  SyncStateRow copyWithCompanion(SyncStateCompanion data) {
    return SyncStateRow(
      id: data.id.present ? data.id.value : this.id,
      following: data.following.present ? data.following.value : this.following,
      applying: data.applying.present ? data.applying.value : this.applying,
      lastStamp: data.lastStamp.present ? data.lastStamp.value : this.lastStamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncStateRow(')
          ..write('id: $id, ')
          ..write('following: $following, ')
          ..write('applying: $applying, ')
          ..write('lastStamp: $lastStamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, following, applying, lastStamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStateRow &&
          other.id == this.id &&
          other.following == this.following &&
          other.applying == this.applying &&
          other.lastStamp == this.lastStamp);
}

class SyncStateCompanion extends UpdateCompanion<SyncStateRow> {
  final Value<int> id;
  final Value<bool> following;
  final Value<bool> applying;
  final Value<int> lastStamp;
  const SyncStateCompanion({
    this.id = const Value.absent(),
    this.following = const Value.absent(),
    this.applying = const Value.absent(),
    this.lastStamp = const Value.absent(),
  });
  SyncStateCompanion.insert({
    this.id = const Value.absent(),
    this.following = const Value.absent(),
    this.applying = const Value.absent(),
    this.lastStamp = const Value.absent(),
  });
  static Insertable<SyncStateRow> custom({
    Expression<int>? id,
    Expression<bool>? following,
    Expression<bool>? applying,
    Expression<int>? lastStamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (following != null) 'following': following,
      if (applying != null) 'applying': applying,
      if (lastStamp != null) 'last_stamp': lastStamp,
    });
  }

  SyncStateCompanion copyWith({
    Value<int>? id,
    Value<bool>? following,
    Value<bool>? applying,
    Value<int>? lastStamp,
  }) {
    return SyncStateCompanion(
      id: id ?? this.id,
      following: following ?? this.following,
      applying: applying ?? this.applying,
      lastStamp: lastStamp ?? this.lastStamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (following.present) {
      map['following'] = Variable<bool>(following.value);
    }
    if (applying.present) {
      map['applying'] = Variable<bool>(applying.value);
    }
    if (lastStamp.present) {
      map['last_stamp'] = Variable<int>(lastStamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncStateCompanion(')
          ..write('id: $id, ')
          ..write('following: $following, ')
          ..write('applying: $applying, ')
          ..write('lastStamp: $lastStamp')
          ..write(')'))
        .toString();
  }
}

abstract class _$AuroraDatabase extends GeneratedDatabase {
  _$AuroraDatabase(QueryExecutor e) : super(e);
  $AuroraDatabaseManager get managers => $AuroraDatabaseManager(this);
  late final $TaskGroupsTable taskGroups = $TaskGroupsTable(this);
  late final $TasksTable tasks = $TasksTable(this);
  late final $TaskCompletionsTable taskCompletions = $TaskCompletionsTable(
    this,
  );
  late final $HabitsTable habits = $HabitsTable(this);
  late final $HabitStepsTable habitSteps = $HabitStepsTable(this);
  late final $HabitEntriesTable habitEntries = $HabitEntriesTable(this);
  late final $MealsTable meals = $MealsTable(this);
  late final $MealItemsTable mealItems = $MealItemsTable(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $TransactionsTable transactions = $TransactionsTable(this);
  late final $BillsTable bills = $BillsTable(this);
  late final $CalendarEventsTable calendarEvents = $CalendarEventsTable(this);
  late final $ChatMessagesTable chatMessages = $ChatMessagesTable(this);
  late final $SuggestionsTable suggestions = $SuggestionsTable(this);
  late final $MemoryFactsTable memoryFacts = $MemoryFactsTable(this);
  late final $MemoryProposalsTable memoryProposals = $MemoryProposalsTable(
    this,
  );
  late final $WishesTable wishes = $WishesTable(this);
  late final $WishEntriesTable wishEntries = $WishEntriesTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final $ChangeLogsTable changeLogs = $ChangeLogsTable(this);
  late final $ChangeTargetsTable changeTargets = $ChangeTargetsTable(this);
  late final $SyncMarksTable syncMarks = $SyncMarksTable(this);
  late final $SyncStateTable syncState = $SyncStateTable(this);
  late final Index tasksDayIdx = Index(
    'tasks_day_idx',
    'CREATE INDEX tasks_day_idx ON tasks (day)',
  );
  late final Index tasksDoneIdx = Index(
    'tasks_done_idx',
    'CREATE INDEX tasks_done_idx ON tasks (done)',
  );
  late final Index habitEntriesDayIdx = Index(
    'habit_entries_day_idx',
    'CREATE INDEX habit_entries_day_idx ON habit_entries (day)',
  );
  late final Index mealsDayIdx = Index(
    'meals_day_idx',
    'CREATE INDEX meals_day_idx ON meals (day)',
  );
  late final Index mealItemsMealIdx = Index(
    'meal_items_meal_idx',
    'CREATE INDEX meal_items_meal_idx ON meal_items (meal_id)',
  );
  late final Index categoriesKindIdx = Index(
    'categories_kind_idx',
    'CREATE INDEX categories_kind_idx ON categories (kind)',
  );
  late final Index transactionsDayIdx = Index(
    'transactions_day_idx',
    'CREATE INDEX transactions_day_idx ON transactions (day)',
  );
  late final Index transactionsMonthIdx = Index(
    'transactions_month_idx',
    'CREATE INDEX transactions_month_idx ON transactions (day, kind)',
  );
  late final Index transactionsCategoryIdx = Index(
    'transactions_category_idx',
    'CREATE INDEX transactions_category_idx ON transactions (category_id)',
  );
  late final Index billsDueIdx = Index(
    'bills_due_idx',
    'CREATE INDEX bills_due_idx ON bills (due_day)',
  );
  late final Index eventsDayIdx = Index(
    'events_day_idx',
    'CREATE INDEX events_day_idx ON calendar_events (day)',
  );
  late final Index eventsSourceIdx = Index(
    'events_source_idx',
    'CREATE INDEX events_source_idx ON calendar_events (source, external_id)',
  );
  late final Index suggestionsStateIdx = Index(
    'suggestions_state_idx',
    'CREATE INDEX suggestions_state_idx ON suggestions (state)',
  );
  late final Index memoryFactsTopicIdx = Index(
    'memory_facts_topic_idx',
    'CREATE INDEX memory_facts_topic_idx ON memory_facts (topic)',
  );
  late final Index memoryProposalsStateIdx = Index(
    'memory_proposals_state_idx',
    'CREATE INDEX memory_proposals_state_idx ON memory_proposals (state)',
  );
  late final Index memoryProposalsKeyIdx = Index(
    'memory_proposals_key_idx',
    'CREATE INDEX memory_proposals_key_idx ON memory_proposals ("key")',
  );
  late final Index wishEntriesWishIdx = Index(
    'wish_entries_wish_idx',
    'CREATE INDEX wish_entries_wish_idx ON wish_entries (wish_id)',
  );
  late final Index wishEntriesMonthIdx = Index(
    'wish_entries_month_idx',
    'CREATE INDEX wish_entries_month_idx ON wish_entries (month)',
  );
  late final Index changeLogDayIdx = Index(
    'change_log_day_idx',
    'CREATE INDEX change_log_day_idx ON change_logs (day)',
  );
  late final Index changeLogSeqIdx = Index(
    'change_log_seq_idx',
    'CREATE INDEX change_log_seq_idx ON change_logs (seq)',
  );
  late final Index changeTargetsTargetIdx = Index(
    'change_targets_target_idx',
    'CREATE INDEX change_targets_target_idx ON change_targets (target)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    taskGroups,
    tasks,
    taskCompletions,
    habits,
    habitSteps,
    habitEntries,
    meals,
    mealItems,
    categories,
    transactions,
    bills,
    calendarEvents,
    chatMessages,
    suggestions,
    memoryFacts,
    memoryProposals,
    wishes,
    wishEntries,
    settings,
    changeLogs,
    changeTargets,
    syncMarks,
    syncState,
    tasksDayIdx,
    tasksDoneIdx,
    habitEntriesDayIdx,
    mealsDayIdx,
    mealItemsMealIdx,
    categoriesKindIdx,
    transactionsDayIdx,
    transactionsMonthIdx,
    transactionsCategoryIdx,
    billsDueIdx,
    eventsDayIdx,
    eventsSourceIdx,
    suggestionsStateIdx,
    memoryFactsTopicIdx,
    memoryProposalsStateIdx,
    memoryProposalsKeyIdx,
    wishEntriesWishIdx,
    wishEntriesMonthIdx,
    changeLogDayIdx,
    changeLogSeqIdx,
    changeTargetsTargetIdx,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'tasks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('task_completions', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habits',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_steps', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habits',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_entries', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'meals',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('meal_items', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'tasks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('bills', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'wishes',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('wish_entries', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'change_logs',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('change_targets', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$TaskGroupsTableCreateCompanionBuilder = TaskGroupsCompanion Function({
  required String id,
  required String name,
  required int color,
  Value<int> position,
  required String createdAtUtc,
  Value<int> rowid,
});
typedef $$TaskGroupsTableUpdateCompanionBuilder = TaskGroupsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> color,
  Value<int> position,
  Value<String> createdAtUtc,
  Value<int> rowid,
});

class $$TaskGroupsTableFilterComposer
    extends Composer<_$AuroraDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskGroupsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskGroupsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );
}

class $$TaskGroupsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $TaskGroupsTable,
          TaskGroup,
          $$TaskGroupsTableFilterComposer,
          $$TaskGroupsTableOrderingComposer,
          $$TaskGroupsTableAnnotationComposer,
          $$TaskGroupsTableCreateCompanionBuilder,
          $$TaskGroupsTableUpdateCompanionBuilder,
          (
            TaskGroup,
            BaseReferences<_$AuroraDatabase, $TaskGroupsTable, TaskGroup>,
          ),
          TaskGroup,
          PrefetchHooks Function()
        > {
  $$TaskGroupsTableTableManager(_$AuroraDatabase db, $TaskGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> color = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskGroupsCompanion(
                id: id,
                name: name,
                color: color,
                position: position,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required int color,
                Value<int> position = const Value.absent(),
                required String createdAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => TaskGroupsCompanion.insert(
                id: id,
                name: name,
                color: color,
                position: position,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskGroupsTable, TaskGroup>(table),
                  BaseReferences<_$AuroraDatabase, $TaskGroupsTable, TaskGroup>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $TaskGroupsTable,
      TaskGroup,
      $$TaskGroupsTableFilterComposer,
      $$TaskGroupsTableOrderingComposer,
      $$TaskGroupsTableAnnotationComposer,
      $$TaskGroupsTableCreateCompanionBuilder,
      $$TaskGroupsTableUpdateCompanionBuilder,
      (
        TaskGroup,
        BaseReferences<_$AuroraDatabase, $TaskGroupsTable, TaskGroup>,
      ),
      TaskGroup,
      PrefetchHooks Function()
    >;
typedef $$TasksTableCreateCompanionBuilder = TasksCompanion Function({
  required String id,
  required String title,
  required String day,
  Value<int?> timeMinutes,
  Value<String?> timeZone,
  Value<int> reminderLeadMinutes,
  Value<String> repeat,
  Value<String?> groupId,
  Value<bool> done,
  Value<String> source,
  required String createdAtUtc,
  required String updatedAtUtc,
  Value<int> rowid,
});
typedef $$TasksTableUpdateCompanionBuilder = TasksCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String> day,
  Value<int?> timeMinutes,
  Value<String?> timeZone,
  Value<int> reminderLeadMinutes,
  Value<String> repeat,
  Value<String?> groupId,
  Value<bool> done,
  Value<String> source,
  Value<String> createdAtUtc,
  Value<String> updatedAtUtc,
  Value<int> rowid,
});

final class $$TasksTableReferences
    extends BaseReferences<_$AuroraDatabase, $TasksTable, Task> {
  $$TasksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TaskCompletionsTable, List<TaskCompletion>>
  _taskCompletionsRefsTable(_$AuroraDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.taskCompletions,
        aliasName: 'tasks__id__task_completions__task_id',
      );

  $$TaskCompletionsTableProcessedTableManager get taskCompletionsRefs {
    final manager = $$TaskCompletionsTableTableManager(
      $_db,
      $_db.taskCompletions,
    ).filter((f) => f.taskId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _taskCompletionsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BillsTable, List<Bill>> _billsRefsTable(
    _$AuroraDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.bills,
    aliasName: 'tasks__id__bills__task_id',
  );

  $$BillsTableProcessedTableManager get billsRefs {
    final manager = $$BillsTableTableManager(
      $_db,
      $_db.bills,
    ).filter((f) => f.taskId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_billsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TasksTableFilterComposer
    extends Composer<_$AuroraDatabase, $TasksTable> {
  $$TasksTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get timeMinutes => $composableBuilder(
    column: $table.timeMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get repeat => $composableBuilder(
    column: $table.repeat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> taskCompletionsRefs(
    Expression<bool> Function($$TaskCompletionsTableFilterComposer f) f,
  ) {
    final $$TaskCompletionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.taskCompletions,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TaskCompletionsTableFilterComposer(
            $db: $db,
            $table: $db.taskCompletions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> billsRefs(
    Expression<bool> Function($$BillsTableFilterComposer f) f,
  ) {
    final $$BillsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableFilterComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableOrderingComposer
    extends Composer<_$AuroraDatabase, $TasksTable> {
  $$TasksTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timeMinutes => $composableBuilder(
    column: $table.timeMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeat => $composableBuilder(
    column: $table.repeat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TasksTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $TasksTable> {
  $$TasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get timeMinutes => $composableBuilder(
    column: $table.timeMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get timeZone =>
      $composableBuilder(column: $table.timeZone, builder: (column) => column);

  GeneratedColumn<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get repeat =>
      $composableBuilder(column: $table.repeat, builder: (column) => column);

  GeneratedColumn<String> get groupId =>
      $composableBuilder(column: $table.groupId, builder: (column) => column);

  GeneratedColumn<bool> get done =>
      $composableBuilder(column: $table.done, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => column,
  );

  Expression<T> taskCompletionsRefs<T extends Object>(
    Expression<T> Function($$TaskCompletionsTableAnnotationComposer a) f,
  ) {
    final $$TaskCompletionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.taskCompletions,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TaskCompletionsTableAnnotationComposer(
            $db: $db,
            $table: $db.taskCompletions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> billsRefs<T extends Object>(
    Expression<T> Function($$BillsTableAnnotationComposer a) f,
  ) {
    final $$BillsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableAnnotationComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $TasksTable,
          Task,
          $$TasksTableFilterComposer,
          $$TasksTableOrderingComposer,
          $$TasksTableAnnotationComposer,
          $$TasksTableCreateCompanionBuilder,
          $$TasksTableUpdateCompanionBuilder,
          (Task, $$TasksTableReferences),
          Task,
          PrefetchHooks Function({bool taskCompletionsRefs, bool billsRefs})
        > {
  $$TasksTableTableManager(_$AuroraDatabase db, $TasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<int?> timeMinutes = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                Value<int> reminderLeadMinutes = const Value.absent(),
                Value<String> repeat = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<bool> done = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String> updatedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion(
                id: id,
                title: title,
                day: day,
                timeMinutes: timeMinutes,
                timeZone: timeZone,
                reminderLeadMinutes: reminderLeadMinutes,
                repeat: repeat,
                groupId: groupId,
                done: done,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String day,
                Value<int?> timeMinutes = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                Value<int> reminderLeadMinutes = const Value.absent(),
                Value<String> repeat = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<bool> done = const Value.absent(),
                Value<String> source = const Value.absent(),
                required String createdAtUtc,
                required String updatedAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion.insert(
                id: id,
                title: title,
                day: day,
                timeMinutes: timeMinutes,
                timeZone: timeZone,
                reminderLeadMinutes: reminderLeadMinutes,
                repeat: repeat,
                groupId: groupId,
                done: done,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TasksTable, Task>(table),
                  $$TasksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({taskCompletionsRefs = false, billsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (taskCompletionsRefs) db.taskCompletions,
                    if (billsRefs) db.bills,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (taskCompletionsRefs)
                        await $_getPrefetchedDataByColumns<
                          Task,
                          $TasksTable,
                          TaskCompletion,
                          $TaskCompletionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TasksTableReferences
                              ._taskCompletionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TasksTableReferences(
                                db,
                                table,
                                p0,
                              ).taskCompletionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'task_id',
                          typedResults: items,
                        ),
                      if (billsRefs)
                        await $_getPrefetchedDataByColumns<
                          Task,
                          $TasksTable,
                          Bill,
                          $BillsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TasksTableReferences
                              ._billsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TasksTableReferences(db, table, p0).billsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'task_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$TasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $TasksTable,
      Task,
      $$TasksTableFilterComposer,
      $$TasksTableOrderingComposer,
      $$TasksTableAnnotationComposer,
      $$TasksTableCreateCompanionBuilder,
      $$TasksTableUpdateCompanionBuilder,
      (Task, $$TasksTableReferences),
      Task,
      PrefetchHooks Function({bool taskCompletionsRefs, bool billsRefs})
    >;
typedef $$TaskCompletionsTableCreateCompanionBuilder =
    TaskCompletionsCompanion Function({
      required String taskId,
      required String day,
      Value<bool> done,
      Value<String?> atUtc,
      Value<int> rowid,
    });
typedef $$TaskCompletionsTableUpdateCompanionBuilder =
    TaskCompletionsCompanion Function({
      Value<String> taskId,
      Value<String> day,
      Value<bool> done,
      Value<String?> atUtc,
      Value<int> rowid,
    });

final class $$TaskCompletionsTableReferences
    extends
        BaseReferences<
          _$AuroraDatabase,
          $TaskCompletionsTable,
          TaskCompletion
        > {
  $$TaskCompletionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TasksTable _taskIdTable(_$AuroraDatabase db) =>
      db.tasks.createAlias('task_completions__task_id__tasks__id');

  $$TasksTableProcessedTableManager get taskId {
    final $_column = $_itemColumn<String>('task_id')!;

    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_taskIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TaskCompletionsTableFilterComposer
    extends Composer<_$AuroraDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get taskId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskCompletionsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get done => $composableBuilder(
    column: $table.done,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get taskId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskCompletionsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<bool> get done =>
      $composableBuilder(column: $table.done, builder: (column) => column);

  GeneratedColumn<String> get atUtc =>
      $composableBuilder(column: $table.atUtc, builder: (column) => column);

  $$TasksTableAnnotationComposer get taskId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskCompletionsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $TaskCompletionsTable,
          TaskCompletion,
          $$TaskCompletionsTableFilterComposer,
          $$TaskCompletionsTableOrderingComposer,
          $$TaskCompletionsTableAnnotationComposer,
          $$TaskCompletionsTableCreateCompanionBuilder,
          $$TaskCompletionsTableUpdateCompanionBuilder,
          (TaskCompletion, $$TaskCompletionsTableReferences),
          TaskCompletion,
          PrefetchHooks Function({bool taskId})
        > {
  $$TaskCompletionsTableTableManager(
    _$AuroraDatabase db,
    $TaskCompletionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskCompletionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskCompletionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskCompletionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> taskId = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<bool> done = const Value.absent(),
                Value<String?> atUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskCompletionsCompanion(
                taskId: taskId,
                day: day,
                done: done,
                atUtc: atUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String taskId,
                required String day,
                Value<bool> done = const Value.absent(),
                Value<String?> atUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskCompletionsCompanion.insert(
                taskId: taskId,
                day: day,
                done: done,
                atUtc: atUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskCompletionsTable, TaskCompletion>(table),
                  $$TaskCompletionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({taskId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (taskId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.taskId,
                        referencedTable: $$TaskCompletionsTableReferences
                            ._taskIdTable(db),
                        referencedColumn: $$TaskCompletionsTableReferences
                            ._taskIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TaskCompletionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $TaskCompletionsTable,
      TaskCompletion,
      $$TaskCompletionsTableFilterComposer,
      $$TaskCompletionsTableOrderingComposer,
      $$TaskCompletionsTableAnnotationComposer,
      $$TaskCompletionsTableCreateCompanionBuilder,
      $$TaskCompletionsTableUpdateCompanionBuilder,
      (TaskCompletion, $$TaskCompletionsTableReferences),
      TaskCompletion,
      PrefetchHooks Function({bool taskId})
    >;
typedef $$HabitsTableCreateCompanionBuilder = HabitsCompanion Function({
  required String id,
  required String name,
  required String kind,
  Value<int?> goal,
  Value<String?> unit,
  Value<String> weekdays,
  Value<int?> reminderMinutes,
  Value<String?> timeZone,
  Value<int?> reminderEveryMinutes,
  Value<int?> reminderUntilMinutes,
  Value<bool> auto,
  Value<String> note,
  Value<bool> atMost,
  Value<bool> gapNudge,
  Value<String> source,
  required String createdAtUtc,
  required String updatedAtUtc,
  Value<int> rowid,
});
typedef $$HabitsTableUpdateCompanionBuilder = HabitsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> kind,
  Value<int?> goal,
  Value<String?> unit,
  Value<String> weekdays,
  Value<int?> reminderMinutes,
  Value<String?> timeZone,
  Value<int?> reminderEveryMinutes,
  Value<int?> reminderUntilMinutes,
  Value<bool> auto,
  Value<String> note,
  Value<bool> atMost,
  Value<bool> gapNudge,
  Value<String> source,
  Value<String> createdAtUtc,
  Value<String> updatedAtUtc,
  Value<int> rowid,
});

final class $$HabitsTableReferences
    extends BaseReferences<_$AuroraDatabase, $HabitsTable, Habit> {
  $$HabitsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$HabitStepsTable, List<HabitStep>>
  _habitStepsRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.habitSteps,
    aliasName: 'habits__id__habit_steps__habit_id',
  );

  $$HabitStepsTableProcessedTableManager get habitStepsRefs {
    final manager = $$HabitStepsTableTableManager(
      $_db,
      $_db.habitSteps,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_habitStepsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$HabitEntriesTable, List<HabitEntry>>
  _habitEntriesRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.habitEntries,
    aliasName: 'habits__id__habit_entries__habit_id',
  );

  $$HabitEntriesTableProcessedTableManager get habitEntriesRefs {
    final manager = $$HabitEntriesTableTableManager(
      $_db,
      $_db.habitEntries,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_habitEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$HabitsTableFilterComposer
    extends Composer<_$AuroraDatabase, $HabitsTable> {
  $$HabitsTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get goal => $composableBuilder(
    column: $table.goal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unit => $composableBuilder(
    column: $table.unit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get weekdays => $composableBuilder(
    column: $table.weekdays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderMinutes => $composableBuilder(
    column: $table.reminderMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderEveryMinutes => $composableBuilder(
    column: $table.reminderEveryMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderUntilMinutes => $composableBuilder(
    column: $table.reminderUntilMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get auto => $composableBuilder(
    column: $table.auto,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get atMost => $composableBuilder(
    column: $table.atMost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get gapNudge => $composableBuilder(
    column: $table.gapNudge,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> habitStepsRefs(
    Expression<bool> Function($$HabitStepsTableFilterComposer f) f,
  ) {
    final $$HabitStepsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitSteps,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitStepsTableFilterComposer(
            $db: $db,
            $table: $db.habitSteps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> habitEntriesRefs(
    Expression<bool> Function($$HabitEntriesTableFilterComposer f) f,
  ) {
    final $$HabitEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitEntries,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitEntriesTableFilterComposer(
            $db: $db,
            $table: $db.habitEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HabitsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $HabitsTable> {
  $$HabitsTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get goal => $composableBuilder(
    column: $table.goal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unit => $composableBuilder(
    column: $table.unit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get weekdays => $composableBuilder(
    column: $table.weekdays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderMinutes => $composableBuilder(
    column: $table.reminderMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderEveryMinutes => $composableBuilder(
    column: $table.reminderEveryMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderUntilMinutes => $composableBuilder(
    column: $table.reminderUntilMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get auto => $composableBuilder(
    column: $table.auto,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get atMost => $composableBuilder(
    column: $table.atMost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get gapNudge => $composableBuilder(
    column: $table.gapNudge,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HabitsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $HabitsTable> {
  $$HabitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get goal =>
      $composableBuilder(column: $table.goal, builder: (column) => column);

  GeneratedColumn<String> get unit =>
      $composableBuilder(column: $table.unit, builder: (column) => column);

  GeneratedColumn<String> get weekdays =>
      $composableBuilder(column: $table.weekdays, builder: (column) => column);

  GeneratedColumn<int> get reminderMinutes => $composableBuilder(
    column: $table.reminderMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get timeZone =>
      $composableBuilder(column: $table.timeZone, builder: (column) => column);

  GeneratedColumn<int> get reminderEveryMinutes => $composableBuilder(
    column: $table.reminderEveryMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reminderUntilMinutes => $composableBuilder(
    column: $table.reminderUntilMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get auto =>
      $composableBuilder(column: $table.auto, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get atMost =>
      $composableBuilder(column: $table.atMost, builder: (column) => column);

  GeneratedColumn<bool> get gapNudge =>
      $composableBuilder(column: $table.gapNudge, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => column,
  );

  Expression<T> habitStepsRefs<T extends Object>(
    Expression<T> Function($$HabitStepsTableAnnotationComposer a) f,
  ) {
    final $$HabitStepsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitSteps,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitStepsTableAnnotationComposer(
            $db: $db,
            $table: $db.habitSteps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> habitEntriesRefs<T extends Object>(
    Expression<T> Function($$HabitEntriesTableAnnotationComposer a) f,
  ) {
    final $$HabitEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitEntries,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.habitEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HabitsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $HabitsTable,
          Habit,
          $$HabitsTableFilterComposer,
          $$HabitsTableOrderingComposer,
          $$HabitsTableAnnotationComposer,
          $$HabitsTableCreateCompanionBuilder,
          $$HabitsTableUpdateCompanionBuilder,
          (Habit, $$HabitsTableReferences),
          Habit,
          PrefetchHooks Function({bool habitStepsRefs, bool habitEntriesRefs})
        > {
  $$HabitsTableTableManager(_$AuroraDatabase db, $HabitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int?> goal = const Value.absent(),
                Value<String?> unit = const Value.absent(),
                Value<String> weekdays = const Value.absent(),
                Value<int?> reminderMinutes = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                Value<int?> reminderEveryMinutes = const Value.absent(),
                Value<int?> reminderUntilMinutes = const Value.absent(),
                Value<bool> auto = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> atMost = const Value.absent(),
                Value<bool> gapNudge = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String> updatedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitsCompanion(
                id: id,
                name: name,
                kind: kind,
                goal: goal,
                unit: unit,
                weekdays: weekdays,
                reminderMinutes: reminderMinutes,
                timeZone: timeZone,
                reminderEveryMinutes: reminderEveryMinutes,
                reminderUntilMinutes: reminderUntilMinutes,
                auto: auto,
                note: note,
                atMost: atMost,
                gapNudge: gapNudge,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String kind,
                Value<int?> goal = const Value.absent(),
                Value<String?> unit = const Value.absent(),
                Value<String> weekdays = const Value.absent(),
                Value<int?> reminderMinutes = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                Value<int?> reminderEveryMinutes = const Value.absent(),
                Value<int?> reminderUntilMinutes = const Value.absent(),
                Value<bool> auto = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> atMost = const Value.absent(),
                Value<bool> gapNudge = const Value.absent(),
                Value<String> source = const Value.absent(),
                required String createdAtUtc,
                required String updatedAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => HabitsCompanion.insert(
                id: id,
                name: name,
                kind: kind,
                goal: goal,
                unit: unit,
                weekdays: weekdays,
                reminderMinutes: reminderMinutes,
                timeZone: timeZone,
                reminderEveryMinutes: reminderEveryMinutes,
                reminderUntilMinutes: reminderUntilMinutes,
                auto: auto,
                note: note,
                atMost: atMost,
                gapNudge: gapNudge,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitsTable, Habit>(table),
                  $$HabitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({habitStepsRefs = false, habitEntriesRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (habitStepsRefs) db.habitSteps,
                    if (habitEntriesRefs) db.habitEntries,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (habitStepsRefs)
                        await $_getPrefetchedDataByColumns<
                          Habit,
                          $HabitsTable,
                          HabitStep,
                          $HabitStepsTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._habitStepsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitStepsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                      if (habitEntriesRefs)
                        await $_getPrefetchedDataByColumns<
                          Habit,
                          $HabitsTable,
                          HabitEntry,
                          $HabitEntriesTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._habitEntriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitEntriesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$HabitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $HabitsTable,
      Habit,
      $$HabitsTableFilterComposer,
      $$HabitsTableOrderingComposer,
      $$HabitsTableAnnotationComposer,
      $$HabitsTableCreateCompanionBuilder,
      $$HabitsTableUpdateCompanionBuilder,
      (Habit, $$HabitsTableReferences),
      Habit,
      PrefetchHooks Function({bool habitStepsRefs, bool habitEntriesRefs})
    >;
typedef $$HabitStepsTableCreateCompanionBuilder = HabitStepsCompanion Function({
  required String habitId,
  required int position,
  required String body,
  Value<int> rowid,
});
typedef $$HabitStepsTableUpdateCompanionBuilder = HabitStepsCompanion Function({
  Value<String> habitId,
  Value<int> position,
  Value<String> body,
  Value<int> rowid,
});

final class $$HabitStepsTableReferences
    extends BaseReferences<_$AuroraDatabase, $HabitStepsTable, HabitStep> {
  $$HabitStepsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $HabitsTable _habitIdTable(_$AuroraDatabase db) =>
      db.habits.createAlias('habit_steps__habit_id__habits__id');

  $$HabitsTableProcessedTableManager get habitId {
    final $_column = $_itemColumn<String>('habit_id')!;

    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitStepsTableFilterComposer
    extends Composer<_$AuroraDatabase, $HabitStepsTable> {
  $$HabitStepsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitStepsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $HabitStepsTable> {
  $$HabitStepsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitStepsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $HabitStepsTable> {
  $$HabitStepsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitStepsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $HabitStepsTable,
          HabitStep,
          $$HabitStepsTableFilterComposer,
          $$HabitStepsTableOrderingComposer,
          $$HabitStepsTableAnnotationComposer,
          $$HabitStepsTableCreateCompanionBuilder,
          $$HabitStepsTableUpdateCompanionBuilder,
          (HabitStep, $$HabitStepsTableReferences),
          HabitStep,
          PrefetchHooks Function({bool habitId})
        > {
  $$HabitStepsTableTableManager(_$AuroraDatabase db, $HabitStepsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitStepsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitStepsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitStepsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> habitId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitStepsCompanion(
                habitId: habitId,
                position: position,
                body: body,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String habitId,
                required int position,
                required String body,
                Value<int> rowid = const Value.absent(),
              }) => HabitStepsCompanion.insert(
                habitId: habitId,
                position: position,
                body: body,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitStepsTable, HabitStep>(table),
                  $$HabitStepsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$HabitStepsTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$HabitStepsTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$HabitStepsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $HabitStepsTable,
      HabitStep,
      $$HabitStepsTableFilterComposer,
      $$HabitStepsTableOrderingComposer,
      $$HabitStepsTableAnnotationComposer,
      $$HabitStepsTableCreateCompanionBuilder,
      $$HabitStepsTableUpdateCompanionBuilder,
      (HabitStep, $$HabitStepsTableReferences),
      HabitStep,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$HabitEntriesTableCreateCompanionBuilder =
    HabitEntriesCompanion Function({
      required String habitId,
      required String day,
      Value<int> value,
      Value<String?> doneSteps,
      required String atUtc,
      Value<int> rowid,
    });
typedef $$HabitEntriesTableUpdateCompanionBuilder =
    HabitEntriesCompanion Function({
      Value<String> habitId,
      Value<String> day,
      Value<int> value,
      Value<String?> doneSteps,
      Value<String> atUtc,
      Value<int> rowid,
    });

final class $$HabitEntriesTableReferences
    extends BaseReferences<_$AuroraDatabase, $HabitEntriesTable, HabitEntry> {
  $$HabitEntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $HabitsTable _habitIdTable(_$AuroraDatabase db) =>
      db.habits.createAlias('habit_entries__habit_id__habits__id');

  $$HabitsTableProcessedTableManager get habitId {
    final $_column = $_itemColumn<String>('habit_id')!;

    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitEntriesTableFilterComposer
    extends Composer<_$AuroraDatabase, $HabitEntriesTable> {
  $$HabitEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get doneSteps => $composableBuilder(
    column: $table.doneSteps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitEntriesTableOrderingComposer
    extends Composer<_$AuroraDatabase, $HabitEntriesTable> {
  $$HabitEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get doneSteps => $composableBuilder(
    column: $table.doneSteps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitEntriesTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $HabitEntriesTable> {
  $$HabitEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<String> get doneSteps =>
      $composableBuilder(column: $table.doneSteps, builder: (column) => column);

  GeneratedColumn<String> get atUtc =>
      $composableBuilder(column: $table.atUtc, builder: (column) => column);

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitEntriesTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $HabitEntriesTable,
          HabitEntry,
          $$HabitEntriesTableFilterComposer,
          $$HabitEntriesTableOrderingComposer,
          $$HabitEntriesTableAnnotationComposer,
          $$HabitEntriesTableCreateCompanionBuilder,
          $$HabitEntriesTableUpdateCompanionBuilder,
          (HabitEntry, $$HabitEntriesTableReferences),
          HabitEntry,
          PrefetchHooks Function({bool habitId})
        > {
  $$HabitEntriesTableTableManager(_$AuroraDatabase db, $HabitEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> habitId = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<int> value = const Value.absent(),
                Value<String?> doneSteps = const Value.absent(),
                Value<String> atUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitEntriesCompanion(
                habitId: habitId,
                day: day,
                value: value,
                doneSteps: doneSteps,
                atUtc: atUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String habitId,
                required String day,
                Value<int> value = const Value.absent(),
                Value<String?> doneSteps = const Value.absent(),
                required String atUtc,
                Value<int> rowid = const Value.absent(),
              }) => HabitEntriesCompanion.insert(
                habitId: habitId,
                day: day,
                value: value,
                doneSteps: doneSteps,
                atUtc: atUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitEntriesTable, HabitEntry>(table),
                  $$HabitEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$HabitEntriesTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$HabitEntriesTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$HabitEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $HabitEntriesTable,
      HabitEntry,
      $$HabitEntriesTableFilterComposer,
      $$HabitEntriesTableOrderingComposer,
      $$HabitEntriesTableAnnotationComposer,
      $$HabitEntriesTableCreateCompanionBuilder,
      $$HabitEntriesTableUpdateCompanionBuilder,
      (HabitEntry, $$HabitEntriesTableReferences),
      HabitEntry,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$MealsTableCreateCompanionBuilder = MealsCompanion Function({
  required String id,
  required String day,
  Value<String> mealType,
  Value<String> note,
  Value<String> source,
  required String createdAtUtc,
  required String updatedAtUtc,
  Value<int> rowid,
});
typedef $$MealsTableUpdateCompanionBuilder = MealsCompanion Function({
  Value<String> id,
  Value<String> day,
  Value<String> mealType,
  Value<String> note,
  Value<String> source,
  Value<String> createdAtUtc,
  Value<String> updatedAtUtc,
  Value<int> rowid,
});

final class $$MealsTableReferences
    extends BaseReferences<_$AuroraDatabase, $MealsTable, Meal> {
  $$MealsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MealItemsTable, List<MealItem>>
  _mealItemsRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.mealItems,
    aliasName: 'meals__id__meal_items__meal_id',
  );

  $$MealItemsTableProcessedTableManager get mealItemsRefs {
    final manager = $$MealItemsTableTableManager(
      $_db,
      $_db.mealItems,
    ).filter((f) => f.mealId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_mealItemsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MealsTableFilterComposer
    extends Composer<_$AuroraDatabase, $MealsTable> {
  $$MealsTableFilterComposer({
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

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mealType => $composableBuilder(
    column: $table.mealType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> mealItemsRefs(
    Expression<bool> Function($$MealItemsTableFilterComposer f) f,
  ) {
    final $$MealItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.mealItems,
      getReferencedColumn: (t) => t.mealId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MealItemsTableFilterComposer(
            $db: $db,
            $table: $db.mealItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MealsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $MealsTable> {
  $$MealsTableOrderingComposer({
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

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mealType => $composableBuilder(
    column: $table.mealType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MealsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $MealsTable> {
  $$MealsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get mealType =>
      $composableBuilder(column: $table.mealType, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => column,
  );

  Expression<T> mealItemsRefs<T extends Object>(
    Expression<T> Function($$MealItemsTableAnnotationComposer a) f,
  ) {
    final $$MealItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.mealItems,
      getReferencedColumn: (t) => t.mealId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MealItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.mealItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MealsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $MealsTable,
          Meal,
          $$MealsTableFilterComposer,
          $$MealsTableOrderingComposer,
          $$MealsTableAnnotationComposer,
          $$MealsTableCreateCompanionBuilder,
          $$MealsTableUpdateCompanionBuilder,
          (Meal, $$MealsTableReferences),
          Meal,
          PrefetchHooks Function({bool mealItemsRefs})
        > {
  $$MealsTableTableManager(_$AuroraDatabase db, $MealsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MealsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MealsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MealsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> mealType = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String> updatedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MealsCompanion(
                id: id,
                day: day,
                mealType: mealType,
                note: note,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String day,
                Value<String> mealType = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                required String createdAtUtc,
                required String updatedAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => MealsCompanion.insert(
                id: id,
                day: day,
                mealType: mealType,
                note: note,
                source: source,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MealsTable, Meal>(table),
                  $$MealsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mealItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (mealItemsRefs) db.mealItems],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (mealItemsRefs)
                    await $_getPrefetchedDataByColumns<
                      Meal,
                      $MealsTable,
                      MealItem,
                      $MealItemsTable
                    >(
                      currentTable: table,
                      referencedTable: $$MealsTableReferences
                          ._mealItemsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$MealsTableReferences(db, table, p0).mealItemsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'meal_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$MealsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $MealsTable,
      Meal,
      $$MealsTableFilterComposer,
      $$MealsTableOrderingComposer,
      $$MealsTableAnnotationComposer,
      $$MealsTableCreateCompanionBuilder,
      $$MealsTableUpdateCompanionBuilder,
      (Meal, $$MealsTableReferences),
      Meal,
      PrefetchHooks Function({bool mealItemsRefs})
    >;
typedef $$MealItemsTableCreateCompanionBuilder = MealItemsCompanion Function({
  required String id,
  required String mealId,
  required String name,
  Value<int> kcal,
  Value<double> proteinG,
  Value<double> carbsG,
  Value<double> fatG,
  Value<double> servings,
  Value<int> rowid,
});
typedef $$MealItemsTableUpdateCompanionBuilder = MealItemsCompanion Function({
  Value<String> id,
  Value<String> mealId,
  Value<String> name,
  Value<int> kcal,
  Value<double> proteinG,
  Value<double> carbsG,
  Value<double> fatG,
  Value<double> servings,
  Value<int> rowid,
});

final class $$MealItemsTableReferences
    extends BaseReferences<_$AuroraDatabase, $MealItemsTable, MealItem> {
  $$MealItemsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MealsTable _mealIdTable(_$AuroraDatabase db) =>
      db.meals.createAlias('meal_items__meal_id__meals__id');

  $$MealsTableProcessedTableManager get mealId {
    final $_column = $_itemColumn<String>('meal_id')!;

    final manager = $$MealsTableTableManager(
      $_db,
      $_db.meals,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mealIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MealItemsTableFilterComposer
    extends Composer<_$AuroraDatabase, $MealItemsTable> {
  $$MealItemsTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get kcal => $composableBuilder(
    column: $table.kcal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get proteinG => $composableBuilder(
    column: $table.proteinG,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get carbsG => $composableBuilder(
    column: $table.carbsG,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get fatG => $composableBuilder(
    column: $table.fatG,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get servings => $composableBuilder(
    column: $table.servings,
    builder: (column) => ColumnFilters(column),
  );

  $$MealsTableFilterComposer get mealId {
    final $$MealsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mealId,
      referencedTable: $db.meals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MealsTableFilterComposer(
            $db: $db,
            $table: $db.meals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MealItemsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $MealItemsTable> {
  $$MealItemsTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get kcal => $composableBuilder(
    column: $table.kcal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get proteinG => $composableBuilder(
    column: $table.proteinG,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get carbsG => $composableBuilder(
    column: $table.carbsG,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get fatG => $composableBuilder(
    column: $table.fatG,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get servings => $composableBuilder(
    column: $table.servings,
    builder: (column) => ColumnOrderings(column),
  );

  $$MealsTableOrderingComposer get mealId {
    final $$MealsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mealId,
      referencedTable: $db.meals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MealsTableOrderingComposer(
            $db: $db,
            $table: $db.meals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MealItemsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $MealItemsTable> {
  $$MealItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get kcal =>
      $composableBuilder(column: $table.kcal, builder: (column) => column);

  GeneratedColumn<double> get proteinG =>
      $composableBuilder(column: $table.proteinG, builder: (column) => column);

  GeneratedColumn<double> get carbsG =>
      $composableBuilder(column: $table.carbsG, builder: (column) => column);

  GeneratedColumn<double> get fatG =>
      $composableBuilder(column: $table.fatG, builder: (column) => column);

  GeneratedColumn<double> get servings =>
      $composableBuilder(column: $table.servings, builder: (column) => column);

  $$MealsTableAnnotationComposer get mealId {
    final $$MealsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mealId,
      referencedTable: $db.meals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MealsTableAnnotationComposer(
            $db: $db,
            $table: $db.meals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MealItemsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $MealItemsTable,
          MealItem,
          $$MealItemsTableFilterComposer,
          $$MealItemsTableOrderingComposer,
          $$MealItemsTableAnnotationComposer,
          $$MealItemsTableCreateCompanionBuilder,
          $$MealItemsTableUpdateCompanionBuilder,
          (MealItem, $$MealItemsTableReferences),
          MealItem,
          PrefetchHooks Function({bool mealId})
        > {
  $$MealItemsTableTableManager(_$AuroraDatabase db, $MealItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MealItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MealItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MealItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> mealId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> kcal = const Value.absent(),
                Value<double> proteinG = const Value.absent(),
                Value<double> carbsG = const Value.absent(),
                Value<double> fatG = const Value.absent(),
                Value<double> servings = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MealItemsCompanion(
                id: id,
                mealId: mealId,
                name: name,
                kcal: kcal,
                proteinG: proteinG,
                carbsG: carbsG,
                fatG: fatG,
                servings: servings,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String mealId,
                required String name,
                Value<int> kcal = const Value.absent(),
                Value<double> proteinG = const Value.absent(),
                Value<double> carbsG = const Value.absent(),
                Value<double> fatG = const Value.absent(),
                Value<double> servings = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MealItemsCompanion.insert(
                id: id,
                mealId: mealId,
                name: name,
                kcal: kcal,
                proteinG: proteinG,
                carbsG: carbsG,
                fatG: fatG,
                servings: servings,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MealItemsTable, MealItem>(table),
                  $$MealItemsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mealId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mealId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mealId,
                        referencedTable: $$MealItemsTableReferences
                            ._mealIdTable(db),
                        referencedColumn: $$MealItemsTableReferences
                            ._mealIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MealItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $MealItemsTable,
      MealItem,
      $$MealItemsTableFilterComposer,
      $$MealItemsTableOrderingComposer,
      $$MealItemsTableAnnotationComposer,
      $$MealItemsTableCreateCompanionBuilder,
      $$MealItemsTableUpdateCompanionBuilder,
      (MealItem, $$MealItemsTableReferences),
      MealItem,
      PrefetchHooks Function({bool mealId})
    >;
typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  required String id,
  required String name,
  required String kind,
  Value<int?> monthlyLimitMinor,
  Value<bool> builtin,
  Value<int> position,
  Value<int> rowid,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> kind,
  Value<int?> monthlyLimitMinor,
  Value<bool> builtin,
  Value<int> position,
  Value<int> rowid,
});

final class $$CategoriesTableReferences
    extends BaseReferences<_$AuroraDatabase, $CategoriesTable, Category> {
  $$CategoriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TransactionsTable, List<MoneyTransaction>>
  _transactionsRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName: 'categories__id__transactions__category_id',
  );

  $$TransactionsTableProcessedTableManager get transactionsRefs {
    final manager = $$TransactionsTableTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_transactionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CategoriesTableFilterComposer
    extends Composer<_$AuroraDatabase, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get monthlyLimitMinor => $composableBuilder(
    column: $table.monthlyLimitMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get builtin => $composableBuilder(
    column: $table.builtin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> transactionsRefs(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CategoriesTableOrderingComposer
    extends Composer<_$AuroraDatabase, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get monthlyLimitMinor => $composableBuilder(
    column: $table.monthlyLimitMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get builtin => $composableBuilder(
    column: $table.builtin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get monthlyLimitMinor => $composableBuilder(
    column: $table.monthlyLimitMinor,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get builtin =>
      $composableBuilder(column: $table.builtin, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  Expression<T> transactionsRefs<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CategoriesTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $CategoriesTable,
          Category,
          $$CategoriesTableFilterComposer,
          $$CategoriesTableOrderingComposer,
          $$CategoriesTableAnnotationComposer,
          $$CategoriesTableCreateCompanionBuilder,
          $$CategoriesTableUpdateCompanionBuilder,
          (Category, $$CategoriesTableReferences),
          Category,
          PrefetchHooks Function({bool transactionsRefs})
        > {
  $$CategoriesTableTableManager(_$AuroraDatabase db, $CategoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int?> monthlyLimitMinor = const Value.absent(),
                Value<bool> builtin = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion(
                id: id,
                name: name,
                kind: kind,
                monthlyLimitMinor: monthlyLimitMinor,
                builtin: builtin,
                position: position,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String kind,
                Value<int?> monthlyLimitMinor = const Value.absent(),
                Value<bool> builtin = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion.insert(
                id: id,
                name: name,
                kind: kind,
                monthlyLimitMinor: monthlyLimitMinor,
                builtin: builtin,
                position: position,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoriesTable, Category>(table),
                  $$CategoriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({transactionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (transactionsRefs) db.transactions],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (transactionsRefs)
                    await $_getPrefetchedDataByColumns<
                      Category,
                      $CategoriesTable,
                      MoneyTransaction,
                      $TransactionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$CategoriesTableReferences
                          ._transactionsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CategoriesTableReferences(
                            db,
                            table,
                            p0,
                          ).transactionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'category_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $CategoriesTable,
      Category,
      $$CategoriesTableFilterComposer,
      $$CategoriesTableOrderingComposer,
      $$CategoriesTableAnnotationComposer,
      $$CategoriesTableCreateCompanionBuilder,
      $$CategoriesTableUpdateCompanionBuilder,
      (Category, $$CategoriesTableReferences),
      Category,
      PrefetchHooks Function({bool transactionsRefs})
    >;
typedef $$TransactionsTableCreateCompanionBuilder =
    TransactionsCompanion Function({
      required String id,
      required String day,
      required String kind,
      required int amountMinor,
      Value<String?> categoryId,
      Value<String> note,
      Value<String> source,
      required String createdAtUtc,
      Value<int> rowid,
    });
typedef $$TransactionsTableUpdateCompanionBuilder =
    TransactionsCompanion Function({
      Value<String> id,
      Value<String> day,
      Value<String> kind,
      Value<int> amountMinor,
      Value<String?> categoryId,
      Value<String> note,
      Value<String> source,
      Value<String> createdAtUtc,
      Value<int> rowid,
    });

final class $$TransactionsTableReferences
    extends
        BaseReferences<_$AuroraDatabase, $TransactionsTable, MoneyTransaction> {
  $$TransactionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $CategoriesTable _categoryIdTable(_$AuroraDatabase db) =>
      db.categories.createAlias('transactions__category_id__categories__id');

  $$CategoriesTableProcessedTableManager? get categoryId {
    final $_column = $_itemColumn<String>('category_id');
    if ($_column == null) return null;
    final manager = $$CategoriesTableTableManager(
      $_db,
      $_db.categories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TransactionsTableFilterComposer
    extends Composer<_$AuroraDatabase, $TransactionsTable> {
  $$TransactionsTableFilterComposer({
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

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  $$CategoriesTableFilterComposer get categoryId {
    final $$CategoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableFilterComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $TransactionsTable> {
  $$TransactionsTableOrderingComposer({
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

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  $$CategoriesTableOrderingComposer get categoryId {
    final $$CategoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableOrderingComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $TransactionsTable> {
  $$TransactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  $$CategoriesTableAnnotationComposer get categoryId {
    final $$CategoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $TransactionsTable,
          MoneyTransaction,
          $$TransactionsTableFilterComposer,
          $$TransactionsTableOrderingComposer,
          $$TransactionsTableAnnotationComposer,
          $$TransactionsTableCreateCompanionBuilder,
          $$TransactionsTableUpdateCompanionBuilder,
          (MoneyTransaction, $$TransactionsTableReferences),
          MoneyTransaction,
          PrefetchHooks Function({bool categoryId})
        > {
  $$TransactionsTableTableManager(_$AuroraDatabase db, $TransactionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransactionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion(
                id: id,
                day: day,
                kind: kind,
                amountMinor: amountMinor,
                categoryId: categoryId,
                note: note,
                source: source,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String day,
                required String kind,
                required int amountMinor,
                Value<String?> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                required String createdAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion.insert(
                id: id,
                day: day,
                kind: kind,
                amountMinor: amountMinor,
                categoryId: categoryId,
                note: note,
                source: source,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransactionsTable, MoneyTransaction>(table),
                  $$TransactionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({categoryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (categoryId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.categoryId,
                        referencedTable: $$TransactionsTableReferences
                            ._categoryIdTable(db),
                        referencedColumn: $$TransactionsTableReferences
                            ._categoryIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TransactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $TransactionsTable,
      MoneyTransaction,
      $$TransactionsTableFilterComposer,
      $$TransactionsTableOrderingComposer,
      $$TransactionsTableAnnotationComposer,
      $$TransactionsTableCreateCompanionBuilder,
      $$TransactionsTableUpdateCompanionBuilder,
      (MoneyTransaction, $$TransactionsTableReferences),
      MoneyTransaction,
      PrefetchHooks Function({bool categoryId})
    >;
typedef $$BillsTableCreateCompanionBuilder = BillsCompanion Function({
  required String id,
  required String title,
  required int amountMinor,
  required String dueDay,
  Value<String?> taskId,
  Value<bool> settled,
  Value<String?> settledAtUtc,
  required String createdAtUtc,
  Value<int> rowid,
});
typedef $$BillsTableUpdateCompanionBuilder = BillsCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<int> amountMinor,
  Value<String> dueDay,
  Value<String?> taskId,
  Value<bool> settled,
  Value<String?> settledAtUtc,
  Value<String> createdAtUtc,
  Value<int> rowid,
});

final class $$BillsTableReferences
    extends BaseReferences<_$AuroraDatabase, $BillsTable, Bill> {
  $$BillsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TasksTable _taskIdTable(_$AuroraDatabase db) =>
      db.tasks.createAlias('bills__task_id__tasks__id');

  $$TasksTableProcessedTableManager? get taskId {
    final $_column = $_itemColumn<String>('task_id');
    if ($_column == null) return null;
    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_taskIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BillsTableFilterComposer
    extends Composer<_$AuroraDatabase, $BillsTable> {
  $$BillsTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get settled => $composableBuilder(
    column: $table.settled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get settledAtUtc => $composableBuilder(
    column: $table.settledAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get taskId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $BillsTable> {
  $$BillsTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get settled => $composableBuilder(
    column: $table.settled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get settledAtUtc => $composableBuilder(
    column: $table.settledAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get taskId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $BillsTable> {
  $$BillsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueDay =>
      $composableBuilder(column: $table.dueDay, builder: (column) => column);

  GeneratedColumn<bool> get settled =>
      $composableBuilder(column: $table.settled, builder: (column) => column);

  GeneratedColumn<String> get settledAtUtc => $composableBuilder(
    column: $table.settledAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  $$TasksTableAnnotationComposer get taskId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $BillsTable,
          Bill,
          $$BillsTableFilterComposer,
          $$BillsTableOrderingComposer,
          $$BillsTableAnnotationComposer,
          $$BillsTableCreateCompanionBuilder,
          $$BillsTableUpdateCompanionBuilder,
          (Bill, $$BillsTableReferences),
          Bill,
          PrefetchHooks Function({bool taskId})
        > {
  $$BillsTableTableManager(_$AuroraDatabase db, $BillsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BillsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BillsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BillsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> dueDay = const Value.absent(),
                Value<String?> taskId = const Value.absent(),
                Value<bool> settled = const Value.absent(),
                Value<String?> settledAtUtc = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion(
                id: id,
                title: title,
                amountMinor: amountMinor,
                dueDay: dueDay,
                taskId: taskId,
                settled: settled,
                settledAtUtc: settledAtUtc,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required int amountMinor,
                required String dueDay,
                Value<String?> taskId = const Value.absent(),
                Value<bool> settled = const Value.absent(),
                Value<String?> settledAtUtc = const Value.absent(),
                required String createdAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion.insert(
                id: id,
                title: title,
                amountMinor: amountMinor,
                dueDay: dueDay,
                taskId: taskId,
                settled: settled,
                settledAtUtc: settledAtUtc,
                createdAtUtc: createdAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BillsTable, Bill>(table),
                  $$BillsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({taskId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (taskId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.taskId,
                        referencedTable: $$BillsTableReferences._taskIdTable(
                          db,
                        ),
                        referencedColumn: $$BillsTableReferences
                            ._taskIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$BillsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $BillsTable,
      Bill,
      $$BillsTableFilterComposer,
      $$BillsTableOrderingComposer,
      $$BillsTableAnnotationComposer,
      $$BillsTableCreateCompanionBuilder,
      $$BillsTableUpdateCompanionBuilder,
      (Bill, $$BillsTableReferences),
      Bill,
      PrefetchHooks Function({bool taskId})
    >;
typedef $$CalendarEventsTableCreateCompanionBuilder =
    CalendarEventsCompanion Function({
      required String id,
      required String title,
      required String day,
      Value<int?> startMinutes,
      Value<int?> endMinutes,
      Value<bool> allDay,
      Value<String?> timeZone,
      required String source,
      Value<String?> externalId,
      Value<int> reminderLeadMinutes,
      Value<String?> location,
      Value<String?> ownLocation,
      Value<bool?> ownLocationAll,
      required String createdAtUtc,
      required String updatedAtUtc,
      Value<int> rowid,
    });
typedef $$CalendarEventsTableUpdateCompanionBuilder =
    CalendarEventsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> day,
      Value<int?> startMinutes,
      Value<int?> endMinutes,
      Value<bool> allDay,
      Value<String?> timeZone,
      Value<String> source,
      Value<String?> externalId,
      Value<int> reminderLeadMinutes,
      Value<String?> location,
      Value<String?> ownLocation,
      Value<bool?> ownLocationAll,
      Value<String> createdAtUtc,
      Value<String> updatedAtUtc,
      Value<int> rowid,
    });

class $$CalendarEventsTableFilterComposer
    extends Composer<_$AuroraDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get externalId => $composableBuilder(
    column: $table.externalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownLocation => $composableBuilder(
    column: $table.ownLocation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get ownLocationAll => $composableBuilder(
    column: $table.ownLocationAll,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CalendarEventsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timeZone => $composableBuilder(
    column: $table.timeZone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get externalId => $composableBuilder(
    column: $table.externalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownLocation => $composableBuilder(
    column: $table.ownLocation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get ownLocationAll => $composableBuilder(
    column: $table.ownLocationAll,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CalendarEventsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get startMinutes => $composableBuilder(
    column: $table.startMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get endMinutes => $composableBuilder(
    column: $table.endMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allDay =>
      $composableBuilder(column: $table.allDay, builder: (column) => column);

  GeneratedColumn<String> get timeZone =>
      $composableBuilder(column: $table.timeZone, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get externalId => $composableBuilder(
    column: $table.externalId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reminderLeadMinutes => $composableBuilder(
    column: $table.reminderLeadMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<String> get ownLocation => $composableBuilder(
    column: $table.ownLocation,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get ownLocationAll => $composableBuilder(
    column: $table.ownLocationAll,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => column,
  );
}

class $$CalendarEventsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $CalendarEventsTable,
          CalendarEvent,
          $$CalendarEventsTableFilterComposer,
          $$CalendarEventsTableOrderingComposer,
          $$CalendarEventsTableAnnotationComposer,
          $$CalendarEventsTableCreateCompanionBuilder,
          $$CalendarEventsTableUpdateCompanionBuilder,
          (
            CalendarEvent,
            BaseReferences<
              _$AuroraDatabase,
              $CalendarEventsTable,
              CalendarEvent
            >,
          ),
          CalendarEvent,
          PrefetchHooks Function()
        > {
  $$CalendarEventsTableTableManager(
    _$AuroraDatabase db,
    $CalendarEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CalendarEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CalendarEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CalendarEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<int?> startMinutes = const Value.absent(),
                Value<int?> endMinutes = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> externalId = const Value.absent(),
                Value<int> reminderLeadMinutes = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String?> ownLocation = const Value.absent(),
                Value<bool?> ownLocationAll = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String> updatedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CalendarEventsCompanion(
                id: id,
                title: title,
                day: day,
                startMinutes: startMinutes,
                endMinutes: endMinutes,
                allDay: allDay,
                timeZone: timeZone,
                source: source,
                externalId: externalId,
                reminderLeadMinutes: reminderLeadMinutes,
                location: location,
                ownLocation: ownLocation,
                ownLocationAll: ownLocationAll,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String day,
                Value<int?> startMinutes = const Value.absent(),
                Value<int?> endMinutes = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String?> timeZone = const Value.absent(),
                required String source,
                Value<String?> externalId = const Value.absent(),
                Value<int> reminderLeadMinutes = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String?> ownLocation = const Value.absent(),
                Value<bool?> ownLocationAll = const Value.absent(),
                required String createdAtUtc,
                required String updatedAtUtc,
                Value<int> rowid = const Value.absent(),
              }) => CalendarEventsCompanion.insert(
                id: id,
                title: title,
                day: day,
                startMinutes: startMinutes,
                endMinutes: endMinutes,
                allDay: allDay,
                timeZone: timeZone,
                source: source,
                externalId: externalId,
                reminderLeadMinutes: reminderLeadMinutes,
                location: location,
                ownLocation: ownLocation,
                ownLocationAll: ownLocationAll,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CalendarEventsTable, CalendarEvent>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $CalendarEventsTable,
                    CalendarEvent
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CalendarEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $CalendarEventsTable,
      CalendarEvent,
      $$CalendarEventsTableFilterComposer,
      $$CalendarEventsTableOrderingComposer,
      $$CalendarEventsTableAnnotationComposer,
      $$CalendarEventsTableCreateCompanionBuilder,
      $$CalendarEventsTableUpdateCompanionBuilder,
      (
        CalendarEvent,
        BaseReferences<_$AuroraDatabase, $CalendarEventsTable, CalendarEvent>,
      ),
      CalendarEvent,
      PrefetchHooks Function()
    >;
typedef $$ChatMessagesTableCreateCompanionBuilder =
    ChatMessagesCompanion Function({
      required String id,
      required int seq,
      required String atUtc,
      required String who,
      Value<String?> body,
      Value<String?> kind,
      Value<String?> payload,
      Value<int> rowid,
    });
typedef $$ChatMessagesTableUpdateCompanionBuilder =
    ChatMessagesCompanion Function({
      Value<String> id,
      Value<int> seq,
      Value<String> atUtc,
      Value<String> who,
      Value<String?> body,
      Value<String?> kind,
      Value<String?> payload,
      Value<int> rowid,
    });

class $$ChatMessagesTableFilterComposer
    extends Composer<_$AuroraDatabase, $ChatMessagesTable> {
  $$ChatMessagesTableFilterComposer({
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

  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChatMessagesTableOrderingComposer
    extends Composer<_$AuroraDatabase, $ChatMessagesTable> {
  $$ChatMessagesTableOrderingComposer({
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

  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChatMessagesTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $ChatMessagesTable> {
  $$ChatMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get atUtc =>
      $composableBuilder(column: $table.atUtc, builder: (column) => column);

  GeneratedColumn<String> get who =>
      $composableBuilder(column: $table.who, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);
}

class $$ChatMessagesTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $ChatMessagesTable,
          ChatMessage,
          $$ChatMessagesTableFilterComposer,
          $$ChatMessagesTableOrderingComposer,
          $$ChatMessagesTableAnnotationComposer,
          $$ChatMessagesTableCreateCompanionBuilder,
          $$ChatMessagesTableUpdateCompanionBuilder,
          (
            ChatMessage,
            BaseReferences<_$AuroraDatabase, $ChatMessagesTable, ChatMessage>,
          ),
          ChatMessage,
          PrefetchHooks Function()
        > {
  $$ChatMessagesTableTableManager(_$AuroraDatabase db, $ChatMessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChatMessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChatMessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChatMessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> seq = const Value.absent(),
                Value<String> atUtc = const Value.absent(),
                Value<String> who = const Value.absent(),
                Value<String?> body = const Value.absent(),
                Value<String?> kind = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatMessagesCompanion(
                id: id,
                seq: seq,
                atUtc: atUtc,
                who: who,
                body: body,
                kind: kind,
                payload: payload,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int seq,
                required String atUtc,
                required String who,
                Value<String?> body = const Value.absent(),
                Value<String?> kind = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatMessagesCompanion.insert(
                id: id,
                seq: seq,
                atUtc: atUtc,
                who: who,
                body: body,
                kind: kind,
                payload: payload,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChatMessagesTable, ChatMessage>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $ChatMessagesTable,
                    ChatMessage
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChatMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $ChatMessagesTable,
      ChatMessage,
      $$ChatMessagesTableFilterComposer,
      $$ChatMessagesTableOrderingComposer,
      $$ChatMessagesTableAnnotationComposer,
      $$ChatMessagesTableCreateCompanionBuilder,
      $$ChatMessagesTableUpdateCompanionBuilder,
      (
        ChatMessage,
        BaseReferences<_$AuroraDatabase, $ChatMessagesTable, ChatMessage>,
      ),
      ChatMessage,
      PrefetchHooks Function()
    >;
typedef $$SuggestionsTableCreateCompanionBuilder =
    SuggestionsCompanion Function({
      required String id,
      required String kind,
      required String title,
      Value<String> body,
      Value<String> state,
      Value<String?> day,
      Value<String?> payload,
      required String createdAtUtc,
      Value<String?> decidedAtUtc,
      Value<int> rowid,
    });
typedef $$SuggestionsTableUpdateCompanionBuilder =
    SuggestionsCompanion Function({
      Value<String> id,
      Value<String> kind,
      Value<String> title,
      Value<String> body,
      Value<String> state,
      Value<String?> day,
      Value<String?> payload,
      Value<String> createdAtUtc,
      Value<String?> decidedAtUtc,
      Value<int> rowid,
    });

class $$SuggestionsTableFilterComposer
    extends Composer<_$AuroraDatabase, $SuggestionsTable> {
  $$SuggestionsTableFilterComposer({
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

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SuggestionsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $SuggestionsTable> {
  $$SuggestionsTableOrderingComposer({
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

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SuggestionsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $SuggestionsTable> {
  $$SuggestionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => column,
  );
}

class $$SuggestionsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $SuggestionsTable,
          Suggestion,
          $$SuggestionsTableFilterComposer,
          $$SuggestionsTableOrderingComposer,
          $$SuggestionsTableAnnotationComposer,
          $$SuggestionsTableCreateCompanionBuilder,
          $$SuggestionsTableUpdateCompanionBuilder,
          (
            Suggestion,
            BaseReferences<_$AuroraDatabase, $SuggestionsTable, Suggestion>,
          ),
          Suggestion,
          PrefetchHooks Function()
        > {
  $$SuggestionsTableTableManager(_$AuroraDatabase db, $SuggestionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SuggestionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SuggestionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SuggestionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> day = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String?> decidedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SuggestionsCompanion(
                id: id,
                kind: kind,
                title: title,
                body: body,
                state: state,
                day: day,
                payload: payload,
                createdAtUtc: createdAtUtc,
                decidedAtUtc: decidedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                required String title,
                Value<String> body = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> day = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                required String createdAtUtc,
                Value<String?> decidedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SuggestionsCompanion.insert(
                id: id,
                kind: kind,
                title: title,
                body: body,
                state: state,
                day: day,
                payload: payload,
                createdAtUtc: createdAtUtc,
                decidedAtUtc: decidedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SuggestionsTable, Suggestion>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $SuggestionsTable,
                    Suggestion
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SuggestionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $SuggestionsTable,
      Suggestion,
      $$SuggestionsTableFilterComposer,
      $$SuggestionsTableOrderingComposer,
      $$SuggestionsTableAnnotationComposer,
      $$SuggestionsTableCreateCompanionBuilder,
      $$SuggestionsTableUpdateCompanionBuilder,
      (
        Suggestion,
        BaseReferences<_$AuroraDatabase, $SuggestionsTable, Suggestion>,
      ),
      Suggestion,
      PrefetchHooks Function()
    >;
typedef $$MemoryFactsTableCreateCompanionBuilder =
    MemoryFactsCompanion Function({
      required String id,
      required String content,
      required String topic,
      required String source,
      Value<String> sourceDetail,
      Value<String?> chatMessageId,
      required String createdAtUtc,
      required String updatedAtUtc,
      Value<String?> lastUsedAtUtc,
      Value<int> rowid,
    });
typedef $$MemoryFactsTableUpdateCompanionBuilder =
    MemoryFactsCompanion Function({
      Value<String> id,
      Value<String> content,
      Value<String> topic,
      Value<String> source,
      Value<String> sourceDetail,
      Value<String?> chatMessageId,
      Value<String> createdAtUtc,
      Value<String> updatedAtUtc,
      Value<String?> lastUsedAtUtc,
      Value<int> rowid,
    });

class $$MemoryFactsTableFilterComposer
    extends Composer<_$AuroraDatabase, $MemoryFactsTable> {
  $$MemoryFactsTableFilterComposer({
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

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topic => $composableBuilder(
    column: $table.topic,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastUsedAtUtc => $composableBuilder(
    column: $table.lastUsedAtUtc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MemoryFactsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $MemoryFactsTable> {
  $$MemoryFactsTableOrderingComposer({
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

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topic => $composableBuilder(
    column: $table.topic,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastUsedAtUtc => $composableBuilder(
    column: $table.lastUsedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MemoryFactsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $MemoryFactsTable> {
  $$MemoryFactsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get topic =>
      $composableBuilder(column: $table.topic, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAtUtc => $composableBuilder(
    column: $table.updatedAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastUsedAtUtc => $composableBuilder(
    column: $table.lastUsedAtUtc,
    builder: (column) => column,
  );
}

class $$MemoryFactsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $MemoryFactsTable,
          MemoryFact,
          $$MemoryFactsTableFilterComposer,
          $$MemoryFactsTableOrderingComposer,
          $$MemoryFactsTableAnnotationComposer,
          $$MemoryFactsTableCreateCompanionBuilder,
          $$MemoryFactsTableUpdateCompanionBuilder,
          (
            MemoryFact,
            BaseReferences<_$AuroraDatabase, $MemoryFactsTable, MemoryFact>,
          ),
          MemoryFact,
          PrefetchHooks Function()
        > {
  $$MemoryFactsTableTableManager(_$AuroraDatabase db, $MemoryFactsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MemoryFactsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MemoryFactsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MemoryFactsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> topic = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> sourceDetail = const Value.absent(),
                Value<String?> chatMessageId = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String> updatedAtUtc = const Value.absent(),
                Value<String?> lastUsedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemoryFactsCompanion(
                id: id,
                content: content,
                topic: topic,
                source: source,
                sourceDetail: sourceDetail,
                chatMessageId: chatMessageId,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                lastUsedAtUtc: lastUsedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String content,
                required String topic,
                required String source,
                Value<String> sourceDetail = const Value.absent(),
                Value<String?> chatMessageId = const Value.absent(),
                required String createdAtUtc,
                required String updatedAtUtc,
                Value<String?> lastUsedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemoryFactsCompanion.insert(
                id: id,
                content: content,
                topic: topic,
                source: source,
                sourceDetail: sourceDetail,
                chatMessageId: chatMessageId,
                createdAtUtc: createdAtUtc,
                updatedAtUtc: updatedAtUtc,
                lastUsedAtUtc: lastUsedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MemoryFactsTable, MemoryFact>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $MemoryFactsTable,
                    MemoryFact
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MemoryFactsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $MemoryFactsTable,
      MemoryFact,
      $$MemoryFactsTableFilterComposer,
      $$MemoryFactsTableOrderingComposer,
      $$MemoryFactsTableAnnotationComposer,
      $$MemoryFactsTableCreateCompanionBuilder,
      $$MemoryFactsTableUpdateCompanionBuilder,
      (
        MemoryFact,
        BaseReferences<_$AuroraDatabase, $MemoryFactsTable, MemoryFact>,
      ),
      MemoryFact,
      PrefetchHooks Function()
    >;
typedef $$MemoryProposalsTableCreateCompanionBuilder =
    MemoryProposalsCompanion Function({
      required String id,
      required String content,
      required String topic,
      required String key,
      Value<String> state,
      Value<String> sourceDetail,
      Value<String?> chatMessageId,
      required String createdAtUtc,
      Value<String?> decidedAtUtc,
      Value<int> rowid,
    });
typedef $$MemoryProposalsTableUpdateCompanionBuilder =
    MemoryProposalsCompanion Function({
      Value<String> id,
      Value<String> content,
      Value<String> topic,
      Value<String> key,
      Value<String> state,
      Value<String> sourceDetail,
      Value<String?> chatMessageId,
      Value<String> createdAtUtc,
      Value<String?> decidedAtUtc,
      Value<int> rowid,
    });

class $$MemoryProposalsTableFilterComposer
    extends Composer<_$AuroraDatabase, $MemoryProposalsTable> {
  $$MemoryProposalsTableFilterComposer({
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

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topic => $composableBuilder(
    column: $table.topic,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MemoryProposalsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $MemoryProposalsTable> {
  $$MemoryProposalsTableOrderingComposer({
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

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topic => $composableBuilder(
    column: $table.topic,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MemoryProposalsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $MemoryProposalsTable> {
  $$MemoryProposalsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get topic =>
      $composableBuilder(column: $table.topic, builder: (column) => column);

  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get sourceDetail => $composableBuilder(
    column: $table.sourceDetail,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chatMessageId => $composableBuilder(
    column: $table.chatMessageId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get decidedAtUtc => $composableBuilder(
    column: $table.decidedAtUtc,
    builder: (column) => column,
  );
}

class $$MemoryProposalsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $MemoryProposalsTable,
          MemoryProposal,
          $$MemoryProposalsTableFilterComposer,
          $$MemoryProposalsTableOrderingComposer,
          $$MemoryProposalsTableAnnotationComposer,
          $$MemoryProposalsTableCreateCompanionBuilder,
          $$MemoryProposalsTableUpdateCompanionBuilder,
          (
            MemoryProposal,
            BaseReferences<
              _$AuroraDatabase,
              $MemoryProposalsTable,
              MemoryProposal
            >,
          ),
          MemoryProposal,
          PrefetchHooks Function()
        > {
  $$MemoryProposalsTableTableManager(
    _$AuroraDatabase db,
    $MemoryProposalsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MemoryProposalsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MemoryProposalsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MemoryProposalsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> topic = const Value.absent(),
                Value<String> key = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String> sourceDetail = const Value.absent(),
                Value<String?> chatMessageId = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String?> decidedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemoryProposalsCompanion(
                id: id,
                content: content,
                topic: topic,
                key: key,
                state: state,
                sourceDetail: sourceDetail,
                chatMessageId: chatMessageId,
                createdAtUtc: createdAtUtc,
                decidedAtUtc: decidedAtUtc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String content,
                required String topic,
                required String key,
                Value<String> state = const Value.absent(),
                Value<String> sourceDetail = const Value.absent(),
                Value<String?> chatMessageId = const Value.absent(),
                required String createdAtUtc,
                Value<String?> decidedAtUtc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemoryProposalsCompanion.insert(
                id: id,
                content: content,
                topic: topic,
                key: key,
                state: state,
                sourceDetail: sourceDetail,
                chatMessageId: chatMessageId,
                createdAtUtc: createdAtUtc,
                decidedAtUtc: decidedAtUtc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MemoryProposalsTable, MemoryProposal>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $MemoryProposalsTable,
                    MemoryProposal
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MemoryProposalsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $MemoryProposalsTable,
      MemoryProposal,
      $$MemoryProposalsTableFilterComposer,
      $$MemoryProposalsTableOrderingComposer,
      $$MemoryProposalsTableAnnotationComposer,
      $$MemoryProposalsTableCreateCompanionBuilder,
      $$MemoryProposalsTableUpdateCompanionBuilder,
      (
        MemoryProposal,
        BaseReferences<_$AuroraDatabase, $MemoryProposalsTable, MemoryProposal>,
      ),
      MemoryProposal,
      PrefetchHooks Function()
    >;
typedef $$WishesTableCreateCompanionBuilder = WishesCompanion Function({
  required String id,
  required String name,
  required int priceMinor,
  required String plan,
  Value<String?> targetMonth,
  Value<int?> monthlyMinor,
  Value<String> note,
  required String createdAtUtc,
  Value<String?> doneDay,
  Value<int?> paidMinor,
  Value<String?> expenseTransactionId,
  Value<int> rowid,
});
typedef $$WishesTableUpdateCompanionBuilder = WishesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> priceMinor,
  Value<String> plan,
  Value<String?> targetMonth,
  Value<int?> monthlyMinor,
  Value<String> note,
  Value<String> createdAtUtc,
  Value<String?> doneDay,
  Value<int?> paidMinor,
  Value<String?> expenseTransactionId,
  Value<int> rowid,
});

final class $$WishesTableReferences
    extends BaseReferences<_$AuroraDatabase, $WishesTable, Wish> {
  $$WishesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$WishEntriesTable, List<WishEntry>>
  _wishEntriesRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.wishEntries,
    aliasName: 'wishes__id__wish_entries__wish_id',
  );

  $$WishEntriesTableProcessedTableManager get wishEntriesRefs {
    final manager = $$WishEntriesTableTableManager(
      $_db,
      $_db.wishEntries,
    ).filter((f) => f.wishId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_wishEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$WishesTableFilterComposer
    extends Composer<_$AuroraDatabase, $WishesTable> {
  $$WishesTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get priceMinor => $composableBuilder(
    column: $table.priceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get plan => $composableBuilder(
    column: $table.plan,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get monthlyMinor => $composableBuilder(
    column: $table.monthlyMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get doneDay => $composableBuilder(
    column: $table.doneDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paidMinor => $composableBuilder(
    column: $table.paidMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get expenseTransactionId => $composableBuilder(
    column: $table.expenseTransactionId,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> wishEntriesRefs(
    Expression<bool> Function($$WishEntriesTableFilterComposer f) f,
  ) {
    final $$WishEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.wishEntries,
      getReferencedColumn: (t) => t.wishId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WishEntriesTableFilterComposer(
            $db: $db,
            $table: $db.wishEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WishesTableOrderingComposer
    extends Composer<_$AuroraDatabase, $WishesTable> {
  $$WishesTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get priceMinor => $composableBuilder(
    column: $table.priceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get plan => $composableBuilder(
    column: $table.plan,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get monthlyMinor => $composableBuilder(
    column: $table.monthlyMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get doneDay => $composableBuilder(
    column: $table.doneDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paidMinor => $composableBuilder(
    column: $table.paidMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get expenseTransactionId => $composableBuilder(
    column: $table.expenseTransactionId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WishesTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $WishesTable> {
  $$WishesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get priceMinor => $composableBuilder(
    column: $table.priceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get plan =>
      $composableBuilder(column: $table.plan, builder: (column) => column);

  GeneratedColumn<String> get targetMonth => $composableBuilder(
    column: $table.targetMonth,
    builder: (column) => column,
  );

  GeneratedColumn<int> get monthlyMinor => $composableBuilder(
    column: $table.monthlyMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get createdAtUtc => $composableBuilder(
    column: $table.createdAtUtc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get doneDay =>
      $composableBuilder(column: $table.doneDay, builder: (column) => column);

  GeneratedColumn<int> get paidMinor =>
      $composableBuilder(column: $table.paidMinor, builder: (column) => column);

  GeneratedColumn<String> get expenseTransactionId => $composableBuilder(
    column: $table.expenseTransactionId,
    builder: (column) => column,
  );

  Expression<T> wishEntriesRefs<T extends Object>(
    Expression<T> Function($$WishEntriesTableAnnotationComposer a) f,
  ) {
    final $$WishEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.wishEntries,
      getReferencedColumn: (t) => t.wishId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WishEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.wishEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WishesTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $WishesTable,
          Wish,
          $$WishesTableFilterComposer,
          $$WishesTableOrderingComposer,
          $$WishesTableAnnotationComposer,
          $$WishesTableCreateCompanionBuilder,
          $$WishesTableUpdateCompanionBuilder,
          (Wish, $$WishesTableReferences),
          Wish,
          PrefetchHooks Function({bool wishEntriesRefs})
        > {
  $$WishesTableTableManager(_$AuroraDatabase db, $WishesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WishesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WishesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WishesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> priceMinor = const Value.absent(),
                Value<String> plan = const Value.absent(),
                Value<String?> targetMonth = const Value.absent(),
                Value<int?> monthlyMinor = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> createdAtUtc = const Value.absent(),
                Value<String?> doneDay = const Value.absent(),
                Value<int?> paidMinor = const Value.absent(),
                Value<String?> expenseTransactionId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WishesCompanion(
                id: id,
                name: name,
                priceMinor: priceMinor,
                plan: plan,
                targetMonth: targetMonth,
                monthlyMinor: monthlyMinor,
                note: note,
                createdAtUtc: createdAtUtc,
                doneDay: doneDay,
                paidMinor: paidMinor,
                expenseTransactionId: expenseTransactionId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required int priceMinor,
                required String plan,
                Value<String?> targetMonth = const Value.absent(),
                Value<int?> monthlyMinor = const Value.absent(),
                Value<String> note = const Value.absent(),
                required String createdAtUtc,
                Value<String?> doneDay = const Value.absent(),
                Value<int?> paidMinor = const Value.absent(),
                Value<String?> expenseTransactionId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WishesCompanion.insert(
                id: id,
                name: name,
                priceMinor: priceMinor,
                plan: plan,
                targetMonth: targetMonth,
                monthlyMinor: monthlyMinor,
                note: note,
                createdAtUtc: createdAtUtc,
                doneDay: doneDay,
                paidMinor: paidMinor,
                expenseTransactionId: expenseTransactionId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WishesTable, Wish>(table),
                  $$WishesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({wishEntriesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (wishEntriesRefs) db.wishEntries],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (wishEntriesRefs)
                    await $_getPrefetchedDataByColumns<
                      Wish,
                      $WishesTable,
                      WishEntry,
                      $WishEntriesTable
                    >(
                      currentTable: table,
                      referencedTable: $$WishesTableReferences
                          ._wishEntriesRefsTable(db),
                      managerFromTypedResult: (p0) => $$WishesTableReferences(
                        db,
                        table,
                        p0,
                      ).wishEntriesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'wish_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$WishesTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $WishesTable,
      Wish,
      $$WishesTableFilterComposer,
      $$WishesTableOrderingComposer,
      $$WishesTableAnnotationComposer,
      $$WishesTableCreateCompanionBuilder,
      $$WishesTableUpdateCompanionBuilder,
      (Wish, $$WishesTableReferences),
      Wish,
      PrefetchHooks Function({bool wishEntriesRefs})
    >;
typedef $$WishEntriesTableCreateCompanionBuilder =
    WishEntriesCompanion Function({
      required String id,
      Value<String?> wishId,
      required int amountMinor,
      required String month,
      required String day,
      required String madeAtUtc,
      Value<bool> start,
      Value<int> rowid,
    });
typedef $$WishEntriesTableUpdateCompanionBuilder =
    WishEntriesCompanion Function({
      Value<String> id,
      Value<String?> wishId,
      Value<int> amountMinor,
      Value<String> month,
      Value<String> day,
      Value<String> madeAtUtc,
      Value<bool> start,
      Value<int> rowid,
    });

final class $$WishEntriesTableReferences
    extends BaseReferences<_$AuroraDatabase, $WishEntriesTable, WishEntry> {
  $$WishEntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $WishesTable _wishIdTable(_$AuroraDatabase db) =>
      db.wishes.createAlias('wish_entries__wish_id__wishes__id');

  $$WishesTableProcessedTableManager? get wishId {
    final $_column = $_itemColumn<String>('wish_id');
    if ($_column == null) return null;
    final manager = $$WishesTableTableManager(
      $_db,
      $_db.wishes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_wishIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$WishEntriesTableFilterComposer
    extends Composer<_$AuroraDatabase, $WishEntriesTable> {
  $$WishEntriesTableFilterComposer({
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

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get madeAtUtc => $composableBuilder(
    column: $table.madeAtUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get start => $composableBuilder(
    column: $table.start,
    builder: (column) => ColumnFilters(column),
  );

  $$WishesTableFilterComposer get wishId {
    final $$WishesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wishId,
      referencedTable: $db.wishes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WishesTableFilterComposer(
            $db: $db,
            $table: $db.wishes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WishEntriesTableOrderingComposer
    extends Composer<_$AuroraDatabase, $WishEntriesTable> {
  $$WishEntriesTableOrderingComposer({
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

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get madeAtUtc => $composableBuilder(
    column: $table.madeAtUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get start => $composableBuilder(
    column: $table.start,
    builder: (column) => ColumnOrderings(column),
  );

  $$WishesTableOrderingComposer get wishId {
    final $$WishesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wishId,
      referencedTable: $db.wishes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WishesTableOrderingComposer(
            $db: $db,
            $table: $db.wishes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WishEntriesTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $WishEntriesTable> {
  $$WishEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get madeAtUtc =>
      $composableBuilder(column: $table.madeAtUtc, builder: (column) => column);

  GeneratedColumn<bool> get start =>
      $composableBuilder(column: $table.start, builder: (column) => column);

  $$WishesTableAnnotationComposer get wishId {
    final $$WishesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wishId,
      referencedTable: $db.wishes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WishesTableAnnotationComposer(
            $db: $db,
            $table: $db.wishes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WishEntriesTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $WishEntriesTable,
          WishEntry,
          $$WishEntriesTableFilterComposer,
          $$WishEntriesTableOrderingComposer,
          $$WishEntriesTableAnnotationComposer,
          $$WishEntriesTableCreateCompanionBuilder,
          $$WishEntriesTableUpdateCompanionBuilder,
          (WishEntry, $$WishEntriesTableReferences),
          WishEntry,
          PrefetchHooks Function({bool wishId})
        > {
  $$WishEntriesTableTableManager(_$AuroraDatabase db, $WishEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WishEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WishEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WishEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> wishId = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> month = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> madeAtUtc = const Value.absent(),
                Value<bool> start = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WishEntriesCompanion(
                id: id,
                wishId: wishId,
                amountMinor: amountMinor,
                month: month,
                day: day,
                madeAtUtc: madeAtUtc,
                start: start,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> wishId = const Value.absent(),
                required int amountMinor,
                required String month,
                required String day,
                required String madeAtUtc,
                Value<bool> start = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WishEntriesCompanion.insert(
                id: id,
                wishId: wishId,
                amountMinor: amountMinor,
                month: month,
                day: day,
                madeAtUtc: madeAtUtc,
                start: start,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WishEntriesTable, WishEntry>(table),
                  $$WishEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({wishId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (wishId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.wishId,
                        referencedTable: $$WishEntriesTableReferences
                            ._wishIdTable(db),
                        referencedColumn: $$WishEntriesTableReferences
                            ._wishIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$WishEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $WishEntriesTable,
      WishEntry,
      $$WishEntriesTableFilterComposer,
      $$WishEntriesTableOrderingComposer,
      $$WishEntriesTableAnnotationComposer,
      $$WishEntriesTableCreateCompanionBuilder,
      $$WishEntriesTableUpdateCompanionBuilder,
      (WishEntry, $$WishEntriesTableReferences),
      WishEntry,
      PrefetchHooks Function({bool wishId})
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String type,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> type,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$AuroraDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $SettingsTable,
          Setting,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (Setting, BaseReferences<_$AuroraDatabase, $SettingsTable, Setting>),
          Setting,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$AuroraDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion(
                key: key,
                type: type,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String type,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion.insert(
                key: key,
                type: type,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, Setting>(table),
                  BaseReferences<_$AuroraDatabase, $SettingsTable, Setting>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $SettingsTable,
      Setting,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (Setting, BaseReferences<_$AuroraDatabase, $SettingsTable, Setting>),
      Setting,
      PrefetchHooks Function()
    >;
typedef $$ChangeLogsTableCreateCompanionBuilder = ChangeLogsCompanion Function({
  required String id,
  required int seq,
  required String atUtc,
  required String day,
  required String zone,
  required String who,
  required String kind,
  required String summary,
  Value<String?> beforeState,
  Value<String?> afterState,
  Value<bool> visible,
  Value<bool> undone,
  Value<String?> undoOf,
  Value<int> rowid,
});
typedef $$ChangeLogsTableUpdateCompanionBuilder = ChangeLogsCompanion Function({
  Value<String> id,
  Value<int> seq,
  Value<String> atUtc,
  Value<String> day,
  Value<String> zone,
  Value<String> who,
  Value<String> kind,
  Value<String> summary,
  Value<String?> beforeState,
  Value<String?> afterState,
  Value<bool> visible,
  Value<bool> undone,
  Value<String?> undoOf,
  Value<int> rowid,
});

final class $$ChangeLogsTableReferences
    extends BaseReferences<_$AuroraDatabase, $ChangeLogsTable, ChangeLog> {
  $$ChangeLogsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ChangeTargetsTable, List<ChangeTarget>>
  _changeTargetsRefsTable(_$AuroraDatabase db) => MultiTypedResultKey.fromTable(
    db.changeTargets,
    aliasName: 'change_logs__id__change_targets__change_id',
  );

  $$ChangeTargetsTableProcessedTableManager get changeTargetsRefs {
    final manager = $$ChangeTargetsTableTableManager(
      $_db,
      $_db.changeTargets,
    ).filter((f) => f.changeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_changeTargetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ChangeLogsTableFilterComposer
    extends Composer<_$AuroraDatabase, $ChangeLogsTable> {
  $$ChangeLogsTableFilterComposer({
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

  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get zone => $composableBuilder(
    column: $table.zone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get beforeState => $composableBuilder(
    column: $table.beforeState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get afterState => $composableBuilder(
    column: $table.afterState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get visible => $composableBuilder(
    column: $table.visible,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get undone => $composableBuilder(
    column: $table.undone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get undoOf => $composableBuilder(
    column: $table.undoOf,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> changeTargetsRefs(
    Expression<bool> Function($$ChangeTargetsTableFilterComposer f) f,
  ) {
    final $$ChangeTargetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.changeTargets,
      getReferencedColumn: (t) => t.changeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChangeTargetsTableFilterComposer(
            $db: $db,
            $table: $db.changeTargets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ChangeLogsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $ChangeLogsTable> {
  $$ChangeLogsTableOrderingComposer({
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

  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get atUtc => $composableBuilder(
    column: $table.atUtc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get zone => $composableBuilder(
    column: $table.zone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get beforeState => $composableBuilder(
    column: $table.beforeState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get afterState => $composableBuilder(
    column: $table.afterState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get visible => $composableBuilder(
    column: $table.visible,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get undone => $composableBuilder(
    column: $table.undone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get undoOf => $composableBuilder(
    column: $table.undoOf,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChangeLogsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $ChangeLogsTable> {
  $$ChangeLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get atUtc =>
      $composableBuilder(column: $table.atUtc, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get zone =>
      $composableBuilder(column: $table.zone, builder: (column) => column);

  GeneratedColumn<String> get who =>
      $composableBuilder(column: $table.who, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get beforeState => $composableBuilder(
    column: $table.beforeState,
    builder: (column) => column,
  );

  GeneratedColumn<String> get afterState => $composableBuilder(
    column: $table.afterState,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get visible =>
      $composableBuilder(column: $table.visible, builder: (column) => column);

  GeneratedColumn<bool> get undone =>
      $composableBuilder(column: $table.undone, builder: (column) => column);

  GeneratedColumn<String> get undoOf =>
      $composableBuilder(column: $table.undoOf, builder: (column) => column);

  Expression<T> changeTargetsRefs<T extends Object>(
    Expression<T> Function($$ChangeTargetsTableAnnotationComposer a) f,
  ) {
    final $$ChangeTargetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.changeTargets,
      getReferencedColumn: (t) => t.changeId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChangeTargetsTableAnnotationComposer(
            $db: $db,
            $table: $db.changeTargets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ChangeLogsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $ChangeLogsTable,
          ChangeLog,
          $$ChangeLogsTableFilterComposer,
          $$ChangeLogsTableOrderingComposer,
          $$ChangeLogsTableAnnotationComposer,
          $$ChangeLogsTableCreateCompanionBuilder,
          $$ChangeLogsTableUpdateCompanionBuilder,
          (ChangeLog, $$ChangeLogsTableReferences),
          ChangeLog,
          PrefetchHooks Function({bool changeTargetsRefs})
        > {
  $$ChangeLogsTableTableManager(_$AuroraDatabase db, $ChangeLogsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChangeLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChangeLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChangeLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> seq = const Value.absent(),
                Value<String> atUtc = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> zone = const Value.absent(),
                Value<String> who = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<String?> beforeState = const Value.absent(),
                Value<String?> afterState = const Value.absent(),
                Value<bool> visible = const Value.absent(),
                Value<bool> undone = const Value.absent(),
                Value<String?> undoOf = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChangeLogsCompanion(
                id: id,
                seq: seq,
                atUtc: atUtc,
                day: day,
                zone: zone,
                who: who,
                kind: kind,
                summary: summary,
                beforeState: beforeState,
                afterState: afterState,
                visible: visible,
                undone: undone,
                undoOf: undoOf,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int seq,
                required String atUtc,
                required String day,
                required String zone,
                required String who,
                required String kind,
                required String summary,
                Value<String?> beforeState = const Value.absent(),
                Value<String?> afterState = const Value.absent(),
                Value<bool> visible = const Value.absent(),
                Value<bool> undone = const Value.absent(),
                Value<String?> undoOf = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChangeLogsCompanion.insert(
                id: id,
                seq: seq,
                atUtc: atUtc,
                day: day,
                zone: zone,
                who: who,
                kind: kind,
                summary: summary,
                beforeState: beforeState,
                afterState: afterState,
                visible: visible,
                undone: undone,
                undoOf: undoOf,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChangeLogsTable, ChangeLog>(table),
                  $$ChangeLogsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({changeTargetsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (changeTargetsRefs) db.changeTargets,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (changeTargetsRefs)
                    await $_getPrefetchedDataByColumns<
                      ChangeLog,
                      $ChangeLogsTable,
                      ChangeTarget,
                      $ChangeTargetsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ChangeLogsTableReferences
                          ._changeTargetsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ChangeLogsTableReferences(
                            db,
                            table,
                            p0,
                          ).changeTargetsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'change_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ChangeLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $ChangeLogsTable,
      ChangeLog,
      $$ChangeLogsTableFilterComposer,
      $$ChangeLogsTableOrderingComposer,
      $$ChangeLogsTableAnnotationComposer,
      $$ChangeLogsTableCreateCompanionBuilder,
      $$ChangeLogsTableUpdateCompanionBuilder,
      (ChangeLog, $$ChangeLogsTableReferences),
      ChangeLog,
      PrefetchHooks Function({bool changeTargetsRefs})
    >;
typedef $$ChangeTargetsTableCreateCompanionBuilder =
    ChangeTargetsCompanion Function({
      required String changeId,
      required String target,
      Value<int> rowid,
    });
typedef $$ChangeTargetsTableUpdateCompanionBuilder =
    ChangeTargetsCompanion Function({
      Value<String> changeId,
      Value<String> target,
      Value<int> rowid,
    });

final class $$ChangeTargetsTableReferences
    extends
        BaseReferences<_$AuroraDatabase, $ChangeTargetsTable, ChangeTarget> {
  $$ChangeTargetsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ChangeLogsTable _changeIdTable(_$AuroraDatabase db) =>
      db.changeLogs.createAlias('change_targets__change_id__change_logs__id');

  $$ChangeLogsTableProcessedTableManager get changeId {
    final $_column = $_itemColumn<String>('change_id')!;

    final manager = $$ChangeLogsTableTableManager(
      $_db,
      $_db.changeLogs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_changeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ChangeTargetsTableFilterComposer
    extends Composer<_$AuroraDatabase, $ChangeTargetsTable> {
  $$ChangeTargetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnFilters(column),
  );

  $$ChangeLogsTableFilterComposer get changeId {
    final $$ChangeLogsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.changeId,
      referencedTable: $db.changeLogs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChangeLogsTableFilterComposer(
            $db: $db,
            $table: $db.changeLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChangeTargetsTableOrderingComposer
    extends Composer<_$AuroraDatabase, $ChangeTargetsTable> {
  $$ChangeTargetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnOrderings(column),
  );

  $$ChangeLogsTableOrderingComposer get changeId {
    final $$ChangeLogsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.changeId,
      referencedTable: $db.changeLogs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChangeLogsTableOrderingComposer(
            $db: $db,
            $table: $db.changeLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChangeTargetsTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $ChangeTargetsTable> {
  $$ChangeTargetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => column);

  $$ChangeLogsTableAnnotationComposer get changeId {
    final $$ChangeLogsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.changeId,
      referencedTable: $db.changeLogs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChangeLogsTableAnnotationComposer(
            $db: $db,
            $table: $db.changeLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChangeTargetsTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $ChangeTargetsTable,
          ChangeTarget,
          $$ChangeTargetsTableFilterComposer,
          $$ChangeTargetsTableOrderingComposer,
          $$ChangeTargetsTableAnnotationComposer,
          $$ChangeTargetsTableCreateCompanionBuilder,
          $$ChangeTargetsTableUpdateCompanionBuilder,
          (ChangeTarget, $$ChangeTargetsTableReferences),
          ChangeTarget,
          PrefetchHooks Function({bool changeId})
        > {
  $$ChangeTargetsTableTableManager(
    _$AuroraDatabase db,
    $ChangeTargetsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChangeTargetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChangeTargetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChangeTargetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> changeId = const Value.absent(),
                Value<String> target = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChangeTargetsCompanion(
                changeId: changeId,
                target: target,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String changeId,
                required String target,
                Value<int> rowid = const Value.absent(),
              }) => ChangeTargetsCompanion.insert(
                changeId: changeId,
                target: target,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChangeTargetsTable, ChangeTarget>(table),
                  $$ChangeTargetsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({changeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (changeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.changeId,
                        referencedTable: $$ChangeTargetsTableReferences
                            ._changeIdTable(db),
                        referencedColumn: $$ChangeTargetsTableReferences
                            ._changeIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ChangeTargetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $ChangeTargetsTable,
      ChangeTarget,
      $$ChangeTargetsTableFilterComposer,
      $$ChangeTargetsTableOrderingComposer,
      $$ChangeTargetsTableAnnotationComposer,
      $$ChangeTargetsTableCreateCompanionBuilder,
      $$ChangeTargetsTableUpdateCompanionBuilder,
      (ChangeTarget, $$ChangeTargetsTableReferences),
      ChangeTarget,
      PrefetchHooks Function({bool changeId})
    >;
typedef $$SyncMarksTableCreateCompanionBuilder = SyncMarksCompanion Function({
  required String tbl,
  required String pk,
  required int stamp,
  Value<bool> dirty,
  Value<String?> sent,
  Value<int> seen,
  Value<int> rowid,
});
typedef $$SyncMarksTableUpdateCompanionBuilder = SyncMarksCompanion Function({
  Value<String> tbl,
  Value<String> pk,
  Value<int> stamp,
  Value<bool> dirty,
  Value<String?> sent,
  Value<int> seen,
  Value<int> rowid,
});

class $$SyncMarksTableFilterComposer
    extends Composer<_$AuroraDatabase, $SyncMarksTable> {
  $$SyncMarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get tbl => $composableBuilder(
    column: $table.tbl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pk => $composableBuilder(
    column: $table.pk,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stamp => $composableBuilder(
    column: $table.stamp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get dirty => $composableBuilder(
    column: $table.dirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sent => $composableBuilder(
    column: $table.sent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncMarksTableOrderingComposer
    extends Composer<_$AuroraDatabase, $SyncMarksTable> {
  $$SyncMarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get tbl => $composableBuilder(
    column: $table.tbl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pk => $composableBuilder(
    column: $table.pk,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stamp => $composableBuilder(
    column: $table.stamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get dirty => $composableBuilder(
    column: $table.dirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sent => $composableBuilder(
    column: $table.sent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncMarksTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $SyncMarksTable> {
  $$SyncMarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get tbl =>
      $composableBuilder(column: $table.tbl, builder: (column) => column);

  GeneratedColumn<String> get pk =>
      $composableBuilder(column: $table.pk, builder: (column) => column);

  GeneratedColumn<int> get stamp =>
      $composableBuilder(column: $table.stamp, builder: (column) => column);

  GeneratedColumn<bool> get dirty =>
      $composableBuilder(column: $table.dirty, builder: (column) => column);

  GeneratedColumn<String> get sent =>
      $composableBuilder(column: $table.sent, builder: (column) => column);

  GeneratedColumn<int> get seen =>
      $composableBuilder(column: $table.seen, builder: (column) => column);
}

class $$SyncMarksTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $SyncMarksTable,
          SyncMark,
          $$SyncMarksTableFilterComposer,
          $$SyncMarksTableOrderingComposer,
          $$SyncMarksTableAnnotationComposer,
          $$SyncMarksTableCreateCompanionBuilder,
          $$SyncMarksTableUpdateCompanionBuilder,
          (
            SyncMark,
            BaseReferences<_$AuroraDatabase, $SyncMarksTable, SyncMark>,
          ),
          SyncMark,
          PrefetchHooks Function()
        > {
  $$SyncMarksTableTableManager(_$AuroraDatabase db, $SyncMarksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncMarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncMarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncMarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> tbl = const Value.absent(),
                Value<String> pk = const Value.absent(),
                Value<int> stamp = const Value.absent(),
                Value<bool> dirty = const Value.absent(),
                Value<String?> sent = const Value.absent(),
                Value<int> seen = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncMarksCompanion(
                tbl: tbl,
                pk: pk,
                stamp: stamp,
                dirty: dirty,
                sent: sent,
                seen: seen,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String tbl,
                required String pk,
                required int stamp,
                Value<bool> dirty = const Value.absent(),
                Value<String?> sent = const Value.absent(),
                Value<int> seen = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncMarksCompanion.insert(
                tbl: tbl,
                pk: pk,
                stamp: stamp,
                dirty: dirty,
                sent: sent,
                seen: seen,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncMarksTable, SyncMark>(table),
                  BaseReferences<_$AuroraDatabase, $SyncMarksTable, SyncMark>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncMarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $SyncMarksTable,
      SyncMark,
      $$SyncMarksTableFilterComposer,
      $$SyncMarksTableOrderingComposer,
      $$SyncMarksTableAnnotationComposer,
      $$SyncMarksTableCreateCompanionBuilder,
      $$SyncMarksTableUpdateCompanionBuilder,
      (SyncMark, BaseReferences<_$AuroraDatabase, $SyncMarksTable, SyncMark>),
      SyncMark,
      PrefetchHooks Function()
    >;
typedef $$SyncStateTableCreateCompanionBuilder = SyncStateCompanion Function({
  Value<int> id,
  Value<bool> following,
  Value<bool> applying,
  Value<int> lastStamp,
});
typedef $$SyncStateTableUpdateCompanionBuilder = SyncStateCompanion Function({
  Value<int> id,
  Value<bool> following,
  Value<bool> applying,
  Value<int> lastStamp,
});

class $$SyncStateTableFilterComposer
    extends Composer<_$AuroraDatabase, $SyncStateTable> {
  $$SyncStateTableFilterComposer({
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

  ColumnFilters<bool> get following => $composableBuilder(
    column: $table.following,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get applying => $composableBuilder(
    column: $table.applying,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastStamp => $composableBuilder(
    column: $table.lastStamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncStateTableOrderingComposer
    extends Composer<_$AuroraDatabase, $SyncStateTable> {
  $$SyncStateTableOrderingComposer({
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

  ColumnOrderings<bool> get following => $composableBuilder(
    column: $table.following,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get applying => $composableBuilder(
    column: $table.applying,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastStamp => $composableBuilder(
    column: $table.lastStamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncStateTableAnnotationComposer
    extends Composer<_$AuroraDatabase, $SyncStateTable> {
  $$SyncStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<bool> get following =>
      $composableBuilder(column: $table.following, builder: (column) => column);

  GeneratedColumn<bool> get applying =>
      $composableBuilder(column: $table.applying, builder: (column) => column);

  GeneratedColumn<int> get lastStamp =>
      $composableBuilder(column: $table.lastStamp, builder: (column) => column);
}

class $$SyncStateTableTableManager
    extends
        RootTableManager<
          _$AuroraDatabase,
          $SyncStateTable,
          SyncStateRow,
          $$SyncStateTableFilterComposer,
          $$SyncStateTableOrderingComposer,
          $$SyncStateTableAnnotationComposer,
          $$SyncStateTableCreateCompanionBuilder,
          $$SyncStateTableUpdateCompanionBuilder,
          (
            SyncStateRow,
            BaseReferences<_$AuroraDatabase, $SyncStateTable, SyncStateRow>,
          ),
          SyncStateRow,
          PrefetchHooks Function()
        > {
  $$SyncStateTableTableManager(_$AuroraDatabase db, $SyncStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<bool> following = const Value.absent(),
                Value<bool> applying = const Value.absent(),
                Value<int> lastStamp = const Value.absent(),
              }) => SyncStateCompanion(
                id: id,
                following: following,
                applying: applying,
                lastStamp: lastStamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<bool> following = const Value.absent(),
                Value<bool> applying = const Value.absent(),
                Value<int> lastStamp = const Value.absent(),
              }) => SyncStateCompanion.insert(
                id: id,
                following: following,
                applying: applying,
                lastStamp: lastStamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncStateTable, SyncStateRow>(table),
                  BaseReferences<
                    _$AuroraDatabase,
                    $SyncStateTable,
                    SyncStateRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncStateTableProcessedTableManager =
    ProcessedTableManager<
      _$AuroraDatabase,
      $SyncStateTable,
      SyncStateRow,
      $$SyncStateTableFilterComposer,
      $$SyncStateTableOrderingComposer,
      $$SyncStateTableAnnotationComposer,
      $$SyncStateTableCreateCompanionBuilder,
      $$SyncStateTableUpdateCompanionBuilder,
      (
        SyncStateRow,
        BaseReferences<_$AuroraDatabase, $SyncStateTable, SyncStateRow>,
      ),
      SyncStateRow,
      PrefetchHooks Function()
    >;

class $AuroraDatabaseManager {
  final _$AuroraDatabase _db;
  $AuroraDatabaseManager(this._db);
  $$TaskGroupsTableTableManager get taskGroups =>
      $$TaskGroupsTableTableManager(_db, _db.taskGroups);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db, _db.tasks);
  $$TaskCompletionsTableTableManager get taskCompletions =>
      $$TaskCompletionsTableTableManager(_db, _db.taskCompletions);
  $$HabitsTableTableManager get habits =>
      $$HabitsTableTableManager(_db, _db.habits);
  $$HabitStepsTableTableManager get habitSteps =>
      $$HabitStepsTableTableManager(_db, _db.habitSteps);
  $$HabitEntriesTableTableManager get habitEntries =>
      $$HabitEntriesTableTableManager(_db, _db.habitEntries);
  $$MealsTableTableManager get meals =>
      $$MealsTableTableManager(_db, _db.meals);
  $$MealItemsTableTableManager get mealItems =>
      $$MealItemsTableTableManager(_db, _db.mealItems);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$TransactionsTableTableManager get transactions =>
      $$TransactionsTableTableManager(_db, _db.transactions);
  $$BillsTableTableManager get bills =>
      $$BillsTableTableManager(_db, _db.bills);
  $$CalendarEventsTableTableManager get calendarEvents =>
      $$CalendarEventsTableTableManager(_db, _db.calendarEvents);
  $$ChatMessagesTableTableManager get chatMessages =>
      $$ChatMessagesTableTableManager(_db, _db.chatMessages);
  $$SuggestionsTableTableManager get suggestions =>
      $$SuggestionsTableTableManager(_db, _db.suggestions);
  $$MemoryFactsTableTableManager get memoryFacts =>
      $$MemoryFactsTableTableManager(_db, _db.memoryFacts);
  $$MemoryProposalsTableTableManager get memoryProposals =>
      $$MemoryProposalsTableTableManager(_db, _db.memoryProposals);
  $$WishesTableTableManager get wishes =>
      $$WishesTableTableManager(_db, _db.wishes);
  $$WishEntriesTableTableManager get wishEntries =>
      $$WishEntriesTableTableManager(_db, _db.wishEntries);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$ChangeLogsTableTableManager get changeLogs =>
      $$ChangeLogsTableTableManager(_db, _db.changeLogs);
  $$ChangeTargetsTableTableManager get changeTargets =>
      $$ChangeTargetsTableTableManager(_db, _db.changeTargets);
  $$SyncMarksTableTableManager get syncMarks =>
      $$SyncMarksTableTableManager(_db, _db.syncMarks);
  $$SyncStateTableTableManager get syncState =>
      $$SyncStateTableTableManager(_db, _db.syncState);
}
