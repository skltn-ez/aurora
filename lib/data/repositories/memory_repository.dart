/// Memory: short facts about the user, kept on the phone.
///
/// A fact is saved only when the user says so ("remember that...") or agrees
/// after Aurora notices a pattern ([propose] then [accept]); a declined
/// pattern is never proposed again. Secrets — API keys, passwords, PINs,
/// card numbers — are refused. With memory off nothing new is saved and no
/// fact is used, but the user can still view, edit, delete and clear.
///
/// add, accept, edit and delete are logged as kind 'memory' changes with the
/// design's wording ("Remembered: ...", "Memory changed to: ...",
/// "Forgot: ...") and undo like every other change. [clearAll] removes the
/// fact text from the change log and its undo data at once and returns an
/// in-memory [MemoryUndoHandle] instead of a logged change.
library;

import 'package:drift/drift.dart';

import '../aurora_database.dart';
import '../change_log.dart';
import '../ids.dart';
import '../settings_keys.dart';
import '../snapshots.dart';
import '../time.dart';
import '../watch.dart';

/// The "It's about" groups from the design.
abstract final class MemoryTopics {
  static const routine = 'routine';
  static const food = 'food';
  static const money = 'money';
  static const talk = 'talk';

  /// Display order on the Memory page.
  static const all = [routine, food, money, talk];
}

/// Where a fact came from.
abstract final class MemorySources {
  /// The user said it ("remember that...").
  static const user = 'user';

  /// Aurora noticed a pattern and the user said yes.
  static const noticed = 'noticed';
}

/// Proposal states.
abstract final class MemoryProposalStates {
  static const pending = 'pending';
  static const accepted = 'accepted';
  static const declined = 'declined';

  /// An accept was undone while another proposal was already waiting. The
  /// proposal is kept (so the pattern can be offered again) but it is not
  /// pending and, unlike [declined], its key does not block re-proposing.
  static const reverted = 'reverted';
}

/// The result of a memory write. Every refusal is a distinct type so callers
/// can answer appropriately; refusals never carry the refused text.
sealed class MemoryResult {
  const MemoryResult();
}

/// The fact was written. [updated] means the text matched an existing fact
/// (ignoring case, spaces and end punctuation) and that fact was refreshed.
final class MemorySaved extends MemoryResult {
  const MemorySaved(this.fact, {this.updated = false});

  final MemoryFact fact;
  final bool updated;
}

/// The text matches a fact already known; nothing was written.
final class MemoryAlreadyKnown extends MemoryResult {
  const MemoryAlreadyKnown(this.fact);

  final MemoryFact fact;
}

/// A noticed pattern is waiting for the user's answer.
final class MemoryProposalReady extends MemoryResult {
  const MemoryProposalReady(this.proposal);

  final MemoryProposal proposal;
}

/// Memory is off: nothing new is saved and no fact is used.
final class MemoryOff extends MemoryResult {
  const MemoryOff();
}

/// "Notice patterns" is off, so [MemoryRepository.propose] refuses.
final class MemoryNoticingOff extends MemoryResult {
  const MemoryNoticingOff();
}

/// The user already said no to this pattern; it is not proposed again.
final class MemoryDeclinedBefore extends MemoryResult {
  const MemoryDeclinedBefore();
}

/// Another noticed pattern is still waiting for an answer.
final class MemoryProposalPending extends MemoryResult {
  const MemoryProposalPending();
}

/// The text looked like a secret (key, password, PIN or card number) and was
/// refused. It holds no part of the text, so it is safe to show or log.
final class MemorySecret extends MemoryResult {
  const MemorySecret();
}

/// Empty text, over 140 characters, an unknown topic, or a missing target.
final class MemoryInvalid extends MemoryResult {
  const MemoryInvalid(this.reason);

  final String reason;
}

final _whitespace = RegExp(r'\s+');
final _endPunctuation = RegExp(r'[.!?,;:…]+$');

/// The comparison form for "same fact": lowercase, no whitespace, no end
/// punctuation. Used for duplicate detection and proposal keys.
String normalizeMemoryText(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(_whitespace, '')
    .replaceAll(_endPunctuation, '');

final _apiKeyLike = RegExp(
  r'\b(?:sk|pk|rk|xox[baprs]?|gh[pousr]|glpat|AIza|AKIA|ASIA|ya29|dop_v1|'
  r'npm_|pypi-|hf_|github_pat_|shpat_|sq0[a-z]*-|EAA|eyJ)'
  r'[A-Za-z0-9_-]{8,}',
);
final _passwordish = RegExp(
  r'\b(?:password|passwd|passcode|pwd)\b\s*(?::|=|\bis\b|\bwas\b)\s*\S+',
  caseSensitive: false,
);
final _pinish = RegExp(
  r'\bpin(?:\s+number)?\b\s*(?::|=|\bis\b|\bwas\b)?\s*\d{3,}\b',
  caseSensitive: false,
);
final _cardCandidate = RegExp(r'(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)');
final _tokenRun = RegExp(r'[A-Za-z0-9+/=_-]{20,}');
final _nonWord = RegExp(r'[^a-z0-9]+');

/// Words too common to count as a real word when matching a request or a
/// "forget that ..." phrase against stored facts.
const _commonWords = {
  'a',
  'an',
  'the',
  'and',
  'or',
  'but',
  'if',
  'then',
  'else',
  'of',
  'to',
  'in',
  'on',
  'for',
  'with',
  'at',
  'by',
  'from',
  'as',
  'is',
  'are',
  'was',
  'were',
  'be',
  'been',
  'being',
  'am',
  'i',
  'me',
  'my',
  'mine',
  'we',
  'our',
  'ours',
  'you',
  'your',
  'yours',
  'he',
  'him',
  'his',
  'she',
  'her',
  'hers',
  'it',
  'its',
  'they',
  'them',
  'their',
  'this',
  'that',
  'these',
  'those',
  'there',
  'here',
  'have',
  'has',
  'had',
  'having',
  'do',
  'does',
  'did',
  'done',
  'will',
  'would',
  'can',
  'could',
  'shall',
  'should',
  'may',
  'might',
  'must',
  'not',
  'no',
  'yes',
  'any',
  'some',
  'all',
  'each',
  'every',
  'what',
  'when',
  'where',
  'who',
  'whom',
  'whose',
  'which',
  'why',
  'how',
  'about',
  'into',
  'onto',
  'over',
  'under',
  'again',
  'once',
  'just',
  'also',
  'very',
  'too',
  'only',
  'own',
  'same',
  'than',
  'so',
  'such',
  'forget',
  'remember',
};

bool _luhn(String digits) {
  var sum = 0;
  var doubleIt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var d = digits.codeUnitAt(i) - 48;
    if (doubleIt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
    doubleIt = !doubleIt;
  }
  return sum % 10 == 0;
}

/// Does a long unbroken token look randomly generated (a key or token)
/// rather than a word? Needs digits plus mixed character classes.
bool _looksRandom(String token) {
  final hasDigit = RegExp(r'\d').hasMatch(token);
  if (!hasDigit) return false;
  final classes = {
    if (RegExp(r'[a-z]').hasMatch(token)) 1,
    if (RegExp(r'[A-Z]').hasMatch(token)) 2,
    if (hasDigit) 3,
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(token)) 4,
  }.length;
  if (token.length >= 32) return classes >= 2;
  return classes >= 3;
}

/// True when [text] looks like it holds a secret: an API key or token, a
/// password or PIN with its value, or a card number that passes Luhn.
/// Ordinary facts about the user return false.
bool memoryTextLooksSecret(String text) {
  if (_apiKeyLike.hasMatch(text)) return true;
  if (_passwordish.hasMatch(text) || _pinish.hasMatch(text)) return true;
  for (final m in _cardCandidate.allMatches(text)) {
    final digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 13 && digits.length <= 19 && _luhn(digits)) {
      return true;
    }
  }
  for (final m in _tokenRun.allMatches(text)) {
    if (_looksRandom(m.group(0)!)) return true;
  }
  return false;
}

/// In-memory undo for [MemoryRepository.clearAll]. Restoring puts the facts
/// (and proposals) back exactly as they were; it works until the app closes
/// or the handle is dropped, and it writes nothing to the change log.
class MemoryUndoHandle {
  MemoryUndoHandle._(this._db, this.facts, this.proposals);

  final AuroraDatabase _db;

  /// The facts as they were before the clear, for inspection.
  final List<MemoryFact> facts;

  /// The proposals as they were before the clear.
  final List<MemoryProposal> proposals;

  var _restored = false;

  /// Put the cleared rows back. The second call is a no-op.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    await _db.transaction(() async {
      for (final f in facts) {
        await _db
            .into(_db.memoryFacts)
            .insert(f, mode: InsertMode.insertOrIgnore);
      }
      for (final p in proposals) {
        await _db
            .into(_db.memoryProposals)
            .insert(p, mode: InsertMode.insertOrIgnore);
      }
    });
  }
}

class MemoryRepository {
  MemoryRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  /// Facts are short; the design's sheet caps the text at 140 characters.
  static const maxTextLength = 140;

  late final _snap = Snapshots(db);
  late final _recorder = ChangeRecorder(db, ctx);

  Future<bool> _flagOn(String key) async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value != 'false';
  }

  /// The "Use memory" switch (settings > Memory).
  Future<bool> memoryOn() => _flagOn(SettingKeys.useMemory);

  /// The "Notice patterns" switch.
  Future<bool> noticingOn() => _flagOn(SettingKeys.noticePatterns);

  /// null when [text] and [topic] are usable, else the refusal reason.
  String? _invalidReason(String text, String topic) {
    final t = text.trim();
    if (t.isEmpty) return 'empty';
    if (t.length > maxTextLength) return 'too long';
    if (!MemoryTopics.all.contains(topic)) return 'unknown topic';
    return null;
  }

  Future<MemoryFact?> _factById(String id) => (db.select(
    db.memoryFacts,
  )..where((f) => f.id.equals(id))).getSingleOrNull();

  Future<MemoryProposal?> _proposalById(String id) => (db.select(
    db.memoryProposals,
  )..where((p) => p.id.equals(id))).getSingleOrNull();

  /// The fact whose normalized text equals [key], or null. Facts are few, so
  /// the comparison runs in Dart.
  Future<MemoryFact?> _factByKey(String key) async {
    for (final f in await db.select(db.memoryFacts).get()) {
      if (normalizeMemoryText(f.content) == key) return f;
    }
    return null;
  }

  String _now() => ctx.clock().toUtc().toIso8601String();

  /// Save a fact the user stated. A duplicate (same text ignoring case,
  /// spaces and end punctuation) refreshes the existing fact instead.
  /// Refused with [MemoryOff] when memory is off, [MemorySecret] for secret-
  /// looking text and [MemoryInvalid] for empty/overlong/unknown-topic text.
  Future<MemoryResult> add({
    required String text,
    required String topic,
    String source = MemorySources.user,
    String sourceDetail = '',
    String? chatMessageId,
    String who = 'user',
  }) => db.transaction(() async {
    if (!await memoryOn()) return const MemoryOff();
    final reason = _invalidReason(text, topic);
    if (reason != null) return MemoryInvalid(reason);
    final clean = text.trim();
    if (memoryTextLooksSecret(clean)) return const MemorySecret();
    final key = normalizeMemoryText(clean);
    final existing = await _factByKey(key);
    if (existing != null) {
      final before = {
        'memory:${existing.id}': await _snap.memoryFact(existing.id),
      };
      await (db.update(
        db.memoryFacts,
      )..where((f) => f.id.equals(existing.id))).write(
        existing
            .copyWith(content: clean, topic: topic, updatedAtUtc: _now())
            .toCompanion(false),
      );
      final after = {
        'memory:${existing.id}': await _snap.memoryFact(existing.id),
      };
      await _recorder.record(
        who: who,
        kind: 'memory',
        summary: 'Memory changed to: $clean',
        before: before,
        after: after,
      );
      return MemorySaved((await _factById(existing.id))!, updated: true);
    }
    final id = newId();
    await db
        .into(db.memoryFacts)
        .insert(
          MemoryFact(
            id: id,
            content: clean,
            topic: topic,
            source: source,
            sourceDetail: sourceDetail,
            chatMessageId: chatMessageId,
            createdAtUtc: _now(),
            updatedAtUtc: _now(),
          ),
        );
    final after = {'memory:$id': await _snap.memoryFact(id)};
    await _recorder.record(
      who: who,
      kind: 'memory',
      summary: 'Remembered: $clean',
      before: const {},
      after: after,
    );
    return MemorySaved((await _factById(id))!);
  });

  /// Offer a noticed pattern for the user to confirm. At most one proposal
  /// is pending at a time; a declined pattern's key is never proposed again.
  /// Refused with [MemoryOff] when memory is off and [MemoryNoticingOff]
  /// when "Notice patterns" is off.
  Future<MemoryResult> propose({
    required String text,
    required String topic,
    String sourceDetail = '',
    String? chatMessageId,
  }) => db.transaction(() async {
    if (!await memoryOn()) return const MemoryOff();
    if (!await noticingOn()) return const MemoryNoticingOff();
    final reason = _invalidReason(text, topic);
    if (reason != null) return MemoryInvalid(reason);
    final clean = text.trim();
    if (memoryTextLooksSecret(clean)) return const MemorySecret();
    final key = normalizeMemoryText(clean);
    final known = await _factByKey(key);
    if (known != null) return MemoryAlreadyKnown(known);
    final declined =
        await (db.select(db.memoryProposals)..where(
              (p) =>
                  p.key.equals(key) &
                  p.state.equals(MemoryProposalStates.declined),
            ))
            .getSingleOrNull();
    if (declined != null) return const MemoryDeclinedBefore();
    final pending = await (db.select(
      db.memoryProposals,
    )..where((p) => p.state.equals(MemoryProposalStates.pending))).get();
    if (pending.isNotEmpty) return const MemoryProposalPending();
    final id = newId();
    await db
        .into(db.memoryProposals)
        .insert(
          MemoryProposal(
            id: id,
            content: clean,
            topic: topic,
            key: key,
            state: MemoryProposalStates.pending,
            sourceDetail: sourceDetail,
            chatMessageId: chatMessageId,
            createdAtUtc: _now(),
          ),
        );
    return MemoryProposalReady((await _proposalById(id))!);
  });

  /// The user said yes: the proposal becomes a fact (source 'noticed') and
  /// the proposal is marked accepted. Logged like an add. Refused with
  /// [MemoryOff] when memory is off: nothing is saved while it is off.
  Future<MemoryResult> accept(String proposalId, {String who = 'user'}) =>
      db.transaction(() async {
        if (!await memoryOn()) return const MemoryOff();
        final p = await _proposalById(proposalId);
        if (p == null || p.state != MemoryProposalStates.pending) {
          return const MemoryInvalid('no pending proposal');
        }
        final before = <String, Object?>{
          'memoryProposal:$proposalId': await _snap.memoryProposal(proposalId),
        };
        var updated = false;
        final MemoryFact fact;
        final existing = await _factByKey(p.key);
        if (existing != null) {
          before['memory:${existing.id}'] = await _snap.memoryFact(existing.id);
          await (db.update(
            db.memoryFacts,
          )..where((f) => f.id.equals(existing.id))).write(
            existing
                .copyWith(
                  content: p.content,
                  topic: p.topic,
                  updatedAtUtc: _now(),
                )
                .toCompanion(false),
          );
          fact = (await _factById(existing.id))!;
          updated = true;
        } else {
          final id = newId();
          before['memory:$id'] = null;
          await db
              .into(db.memoryFacts)
              .insert(
                MemoryFact(
                  id: id,
                  content: p.content,
                  topic: p.topic,
                  source: MemorySources.noticed,
                  sourceDetail: p.sourceDetail.isEmpty
                      ? 'I noticed a pattern'
                      : p.sourceDetail,
                  chatMessageId: p.chatMessageId,
                  createdAtUtc: _now(),
                  updatedAtUtc: _now(),
                ),
              );
          fact = (await _factById(id))!;
        }
        await (db.update(
          db.memoryProposals,
        )..where((x) => x.id.equals(proposalId))).write(
          p
              .copyWith(
                state: MemoryProposalStates.accepted,
                decidedAtUtc: Value<String?>(_now()),
              )
              .toCompanion(false),
        );
        final after = <String, Object?>{
          'memory:${fact.id}': await _snap.memoryFact(fact.id),
          'memoryProposal:$proposalId': await _snap.memoryProposal(proposalId),
        };
        await _recorder.record(
          who: who,
          kind: 'memory',
          summary: updated
              ? 'Memory changed to: ${fact.content}'
              : 'Remembered: ${fact.content}',
          before: before,
          after: after,
        );
        return MemorySaved(fact, updated: updated);
      });

  /// The user said no: the proposal is marked declined and its normalized
  /// key blocks any future proposal of the same pattern. Not logged.
  Future<MemoryProposal?> decline(String proposalId) =>
      db.transaction(() async {
        final p = await _proposalById(proposalId);
        if (p == null || p.state != MemoryProposalStates.pending) return null;
        await (db.update(
          db.memoryProposals,
        )..where((x) => x.id.equals(proposalId))).write(
          p
              .copyWith(
                state: MemoryProposalStates.declined,
                decidedAtUtc: Value<String?>(_now()),
              )
              .toCompanion(false),
        );
        return _proposalById(proposalId);
      });

  /// Change a fact's text, topic or source detail. Works while memory is
  /// off: the user can always manage what is stored. Secrets are still
  /// refused. Logged as "Memory changed to: ...".
  Future<MemoryResult> edit(
    String id, {
    String? text,
    String? topic,
    String? sourceDetail,
    String who = 'user',
  }) => db.transaction(() async {
    final fact = await _factById(id);
    if (fact == null) return const MemoryInvalid('missing');
    final nextTopic = topic ?? fact.topic;
    var clean = fact.content;
    if (text != null) {
      final reason = _invalidReason(text, nextTopic);
      if (reason != null) return MemoryInvalid(reason);
      clean = text.trim();
      if (memoryTextLooksSecret(clean)) return const MemorySecret();
    } else if (!MemoryTopics.all.contains(nextTopic)) {
      return const MemoryInvalid('unknown topic');
    }
    final before = {'memory:$id': await _snap.memoryFact(id)};
    final next = fact.copyWith(
      content: clean,
      topic: nextTopic,
      sourceDetail: sourceDetail ?? fact.sourceDetail,
      updatedAtUtc: _now(),
    );
    await (db.update(
      db.memoryFacts,
    )..where((f) => f.id.equals(id))).write(next.toCompanion(false));
    final after = {'memory:$id': await _snap.memoryFact(id)};
    await _recorder.record(
      who: who,
      kind: 'memory',
      summary: 'Memory changed to: ${next.content}',
      before: before,
      after: after,
    );
    return MemorySaved(next);
  });

  /// Forget one fact. Logged as "Forgot: ..."; Undo restores it.
  /// Returns false when there is no such fact.
  Future<bool> delete(String id, {String who = 'user'}) =>
      db.transaction(() async {
        final fact = await _factById(id);
        if (fact == null) return false;
        final before = {'memory:$id': await _snap.memoryFact(id)};
        await (db.delete(db.memoryFacts)..where((f) => f.id.equals(id))).go();
        await _recorder.record(
          who: who,
          kind: 'memory',
          summary: 'Forgot: ${fact.content}',
          before: before,
          after: {'memory:$id': null},
        );
        return true;
      });

  /// Forget everything: all facts and proposals go, every 'memory' change
  /// row (including undo rows, visible or not) is removed so no fact text
  /// stays in the history or its undo data, and an in-memory
  /// [MemoryUndoHandle] is returned that can restore the rows until the app
  /// closes. Works while memory is off. Nothing is written to the change
  /// log: the log itself is being scrubbed. Afterwards the WAL is
  /// checkpointed and truncated so no cleared text survives in the -wal
  /// file either.
  Future<MemoryUndoHandle> clearAll() async {
    final handle = await db.transaction(() async {
      final facts = await db.select(db.memoryFacts).get();
      final proposals = await db.select(db.memoryProposals).get();
      final memoryRows = await (db.select(
        db.changeLogs,
      )..where((c) => c.kind.equals('memory'))).get();
      for (final row in memoryRows) {
        await (db.delete(
          db.changeTargets,
        )..where((t) => t.changeId.equals(row.id))).go();
        await (db.delete(
          db.changeLogs,
        )..where((c) => c.id.equals(row.id))).go();
      }
      await db.delete(db.memoryProposals).go();
      await db.delete(db.memoryFacts).go();
      return MemoryUndoHandle._(db, facts, proposals);
    });
    // secure_delete zeroes the deleted rows inside the database file, but
    // the write-ahead log still holds the old pages until it is
    // checkpointed. TRUNCATE empties the -wal file; run it outside the
    // transaction so the checkpoint sees the committed deletes.
    await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    return handle;
  }

  /// Note that a fact was picked for a request. Not logged: use is not a
  /// change to the data.
  Future<void> markUsed(String id) =>
      (db.update(db.memoryFacts)..where((f) => f.id.equals(id))).write(
        MemoryFactsCompanion(lastUsedAtUtc: Value<String?>(_now())),
      );

  /// All facts in the design's group order (routine, food, money, talk),
  /// oldest first inside a group. [topic] narrows to one group.
  Stream<List<MemoryFact>> watchFacts({String? topic}) =>
      watchTables(db, [db.memoryFacts], () async {
        var rows = await db.select(db.memoryFacts).get();
        if (topic != null) {
          rows = rows.where((f) => f.topic == topic).toList();
        }
        rows.sort((a, b) {
          final t = MemoryTopics.all
              .indexOf(a.topic)
              .compareTo(MemoryTopics.all.indexOf(b.topic));
          return t != 0 ? t : a.createdAtUtc.compareTo(b.createdAtUtc);
        });
        return rows;
      });

  /// Facts of one topic, for the Memory page's groups.
  Stream<List<MemoryFact>> watchByTopic(String topic) =>
      watchFacts(topic: topic);

  /// Every proposal, newest first.
  Stream<List<MemoryProposal>> watchProposals() =>
      watchTables(db, [db.memoryProposals], () {
        return (db.select(
          db.memoryProposals,
        )..orderBy([(p) => OrderingTerm.desc(p.createdAtUtc)])).get();
      });

  /// The one proposal waiting for an answer, or null. At most one is ever
  /// pending.
  Stream<MemoryProposal?> watchPendingProposal() =>
      watchTables(db, [db.memoryProposals], () async {
        final rows =
            await (db.select(db.memoryProposals)
                  ..where((p) => p.state.equals(MemoryProposalStates.pending))
                  ..limit(1))
                .get();
        return rows.isEmpty ? null : rows.single;
      });

  /// The facts a request needs, for the agent to send to the AI service.
  ///
  /// Returns nothing while memory is off. Privacy rule: a fact is sent only
  /// when it shares a real (non-common) word with [words], or when its topic
  /// was explicitly asked for in [topics]. With no words and no topics the
  /// caller gets the general set. [topics] limits to those groups (empty =
  /// all); results are ranked by word overlap first, then by recency (last
  /// used, else last updated), and cut to [limit].
  Future<List<MemoryFact>> factsForRequest({
    List<String> topics = const [],
    String words = '',
    int limit = 5,
  }) async {
    if (!await memoryOn()) return const [];
    final wanted = topics.where(MemoryTopics.all.contains).toSet();
    final query = _tokens(words)
        .where((t) => !_commonWords.contains(t))
        .toSet();
    final scored = <(MemoryFact, int)>[];
    for (final f in await db.select(db.memoryFacts).get()) {
      if (wanted.isNotEmpty && !wanted.contains(f.topic)) continue;
      if (wanted.isEmpty &&
          words.trim().isNotEmpty &&
          _relevance(f, query) == 0) {
        continue;
      }
      scored.add((f, _relevance(f, query)));
    }
    scored.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      if (c != 0) return c;
      final r = _recency(b.$1).compareTo(_recency(a.$1));
      return r != 0 ? r : a.$1.id.compareTo(b.$1.id);
    });
    final out = [for (final s in scored) s.$1];
    return limit < 0 ? out : out.take(limit).toList();
  }

  /// The fact "forget that ..." most likely means, or null when nothing is
  /// close. Common words ("that", "have", "with", ...) are ignored and at
  /// least half of the remaining words must appear in the fact; short words
  /// like "gym" or "mum" count. Ties go to the most recently used or
  /// updated fact.
  Future<MemoryFact?> closestMatch(String text) async {
    final want = _tokens(text).where((t) => !_commonWords.contains(t)).toSet();
    if (want.isEmpty) return null;
    final need = (want.length + 1) ~/ 2;
    MemoryFact? best;
    var bestScore = 0;
    for (final f in await db.select(db.memoryFacts).get()) {
      final hay = _tokens(f.content);
      var score = 0;
      for (final w in want) {
        if (_wordIn(hay, w)) score++;
      }
      if (score < need) continue;
      if (score > bestScore ||
          (score == bestScore &&
              best != null &&
              _recency(f).compareTo(_recency(best)) > 0)) {
        best = f;
        bestScore = score;
      }
    }
    return best;
  }

  Set<String> _tokens(String text) => {
    for (final t in text.toLowerCase().split(_nonWord))
      if (t.length >= 2) t,
  };

  /// Does [w] appear among [tokens]? A shared prefix counts for longer
  /// words so plurals still match; both sides need 4+ letters so tiny
  /// tokens like "re" cannot match "remember".
  bool _wordIn(Set<String> tokens, String w) {
    if (tokens.contains(w)) return true;
    if (w.length < 4) return false;
    return tokens.any(
      (t) => t.length >= 4 && (t.startsWith(w) || w.startsWith(t)),
    );
  }

  int _relevance(MemoryFact fact, Set<String> query) {
    if (query.isEmpty) return 0;
    final tokens = _tokens(fact.content);
    var score = 0;
    for (final w in query) {
      if (tokens.contains(w)) {
        score += 2;
      } else if (_wordIn(tokens, w)) {
        score += 1;
      }
    }
    return score;
  }

  /// Sort key for "most recent": last use wins over last edit.
  String _recency(MemoryFact f) => f.lastUsedAtUtc ?? f.updatedAtUtc;
}
