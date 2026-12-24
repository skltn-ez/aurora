# Aurora online

A copy of the data, locked on the phone with a passphrase, kept by Supabase, and opened by a web page on Vercel. The phone keeps its own full database and works without internet as before. Off by default. Nothing in the app needs it.

## What the server knows
Email, password hash, device names, IP addresses, how many rows there are, how big they are and when they changed. Never: the passphrase, a key, a table name, a title or an amount. AI keys and food photos are never uploaded. The server is `online/supabase/schema.sql`: tables nobody can reach, and nine functions. Its test is beside it.

## Keys
- The data key is 32 random bytes, made on the phone, a new one for every epoch.
- KEK = PBKDF2-HMAC-SHA256(passphrase without outer spaces, UTF-8; 16 byte random salt; 1,000,000 rounds), 32 bytes. `kdf` online is `{"v":1,"alg":"pbkdf2-sha256","rounds":1000000,"salt":"<base64url>"}`. A client refuses another alg, and fewer than 600,000 or more than 10,000,000 rounds.
- `wrapped` = base64url(nonce 12 ‖ AES-256-GCM(KEK, data key)), additional data `aurora/1/wrap/<user id>`. Opening it is also the passphrase check.
- From the data key by HKDF-SHA256 (empty salt): `aurora/1/rows` for rows, `aurora/1/names` for names.
- On the phone the data key and the sign-in tokens live in secure storage, never in the database, never in an export, never in a log.

## A row online
- `k` = base64url without padding(HMAC-SHA256(names key, table + "\0" + primary key values joined with "\0")): 43 characters.
- `s` = stamp, milliseconds.
- `b` = base64url(nonce 12 ‖ AES-256-GCM(rows key, text)), additional data `aurora/1/row/<user id>/<epoch>/<k>/<s>`. The text is JSON `{"v":<schema version>,"t":"<table>","p":[primary key],"d":{column: value} or null when deleted}` filled with spaces to a multiple of 256 bytes. Column names are the SQL ones.
- A row that does not open, or whose `t` and `p` do not give its `k`, is skipped and counted, never written.

## Which rows
Every table except change_targets (rebuilt from the change log's before and after). Settings that belong to one device stay there: `phoneOnlySettings`, `timeZone`, `computerLinkIdleOff`, the update, voice, read aloud and answer quality settings, and everything starting with `online`.

## Following changes: schema 7
- `sync_marks(tbl, pk, stamp, dirty, sent, seen)`: one per row that is or was online. `pk` is the JSON list of key values, `sent` a hash of the last text sent or received, `seen` the highest stamp known to be online: an older version of the row is never taken from there again.
- `sync_state(id = 1, following, applying, last_stamp)`.
- Triggers after insert, update and delete on every followed table write the mark: stamp = max(now, last_stamp + 1), dirty = 1. They do nothing while `following` is 0 (Aurora online is off) or `applying` is 1. So people who never use this pay nothing.
- "now" is the device's clock plus the offset learned from the server's `now`.
- Turning it on marks what is not online in this form: rows without a mark, rows whose text is not the last one sent, and rows that are gone. When joining a copy, rows without a mark get stamp 1, so the online version of the same row wins and fresh defaults never replace real settings.

## Syncing
1. `aurora_state` (or `aurora_hello` right after signing in). Another epoch than ours: signed out here, the passphrase was changed.
2. Pull pages after our cursor until the head is reached. All pages of one sync are applied in one transaction with `applying` = 1.
   - A row is written when its stamp is higher than ours. Equal text only moves the stamp.
   - Parents before children when writing, children before parents when deleting. A category being deleted first leaves its transactions.
   - Afterwards nothing may point at a missing row: a child whose parent is gone is deleted, `bills.task_id` and `transactions.category_id` become null. These repairs, and rows that a cascade removed, are marked as changes of our own.
   - Drift is told which tables changed, so screens follow.
3. Push dirty marks, at most 200 rows or 1 MB a call. Unchanged text (same hash) is only unmarked. A mark is cleaned only when its stamp is still the one sent.
4. When: 2 seconds after a change here, when the app opens or comes back, when internet returns, every 20 seconds while Aurora is on screen, and on the phone once in a while in the background. After a failure: 5 s, 15 s, 45 s, then every 2 minutes. Never two at once.

`seq` in the change log and chat may repeat between devices. Order by `seq`, then `at_utc`, then `id`.

## New passphrase
Sync, `begin_epoch`, push every row to it with its own stamp, sync the old copy again, push what changed, `commit_epoch(epoch, head read)`. "behind" means repeat the last part. The old epoch and all other devices' keys end there. If the app closes in between, it begins again next time: until the commit the old copy is untouched, and the new passphrase is not in use yet.

## The browser
The page has its own database in memory (sqlite in WebAssembly). IndexedDB keeps the locked rows exactly as they are online, plus our own waiting changes, locked too. So a second visit only fetches what is new, and nothing readable is stored. Without "Stay unlocked here" the key is only in memory. With it, the data key is kept in IndexedDB locked by a second key that the page can use but not read out (a non-extractable CryptoKey).

## Keeping
`lib/online/core/keeping.dart`: the engine hands keys to an `OnlineKeeper` and locked rows to an `OnlineCache`. A new copy is kept as a `PreparedCopy` from before its first row until its commit, so it carries on after the app was closed, and so that a commit whose answer got lost is recognised: when the live epoch is the prepared one, it is ours.
