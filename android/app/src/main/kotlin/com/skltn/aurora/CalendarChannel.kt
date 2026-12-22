package com.skltn.aurora

import android.Manifest
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.app.ActivityCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The native half of calendar sync, on the `com.skltn.aurora/calendar`
 * channel. All provider work runs on a single background thread; replies
 * go back on the main thread. Recurring events are expanded by the
 * provider's Instances table, never in Dart or here.
 */
class CalendarChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    private val executor = Executors.newSingleThreadExecutor()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        executor.execute {
            val out = runCatching { handle(call) }
            main.post {
                out.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("calendar_failed", it.message, null) },
                )
            }
        }
    }

    private fun handle(call: MethodCall): Any? {
        val resolver = context.contentResolver
        return when (call.method) {
            "permissionState" -> permissionState()
            "listCalendars" -> listCalendars(resolver)
            "readEvents" -> {
                val args = call.arguments as? Map<*, *>
                    ?: error("readEvents needs arguments")
                val ids = (args["calendarIds"] as? List<*>)?.map { it.toString() }
                    ?: emptyList()
                val from = (args["fromMs"] as? Number)?.toLong() ?: 0L
                val to = (args["toMs"] as? Number)?.toLong() ?: 0L
                readEvents(resolver, ids, from, to)
            }
            "insertEvent" -> {
                val args = call.arguments as? Map<*, *> ?: error("bad args")
                insertEvent(resolver, args)
            }
            "updateEvent" -> {
                val args = call.arguments as? Map<*, *> ?: error("bad args")
                val id = (args["eventId"] as? Number)?.toLong()
                    ?: error("updateEvent needs eventId")
                updateEvent(resolver, id, args)
                null
            }
            "deleteEvent" -> {
                val id = (call.arguments as? Number)?.toLong()
                    ?: error("deleteEvent needs eventId")
                resolver.delete(
                    eventUri(id),
                    "${CalendarContract.Events._ID}=?",
                    arrayOf(id.toString()),
                )
                null
            }
            "readEvent" -> {
                val id = (call.arguments as? Number)?.toLong()
                    ?: error("readEvent needs eventId")
                readEvent(resolver, id)
            }
            "deleteOccurrence" -> {
                val args = call.arguments as? Map<*, *> ?: error("bad args")
                deleteOccurrence(resolver, args)
                null
            }
            "updateOccurrence" -> {
                val args = call.arguments as? Map<*, *> ?: error("bad args")
                updateOccurrence(resolver, args)
            }
            else -> throw UnsupportedOperationException(call.method)
        }
    }

    // ---- permission --------------------------------------------------------

    private fun granted(permission: String) =
        ActivityCompat.checkSelfPermission(context, permission) ==
            PackageManager.PERMISSION_GRANTED

    private fun permissionState(): String =
        if (granted(Manifest.permission.READ_CALENDAR) &&
            granted(Manifest.permission.WRITE_CALENDAR)
        ) "granted" else "denied"

    // ---- calendars ---------------------------------------------------------

    private fun listCalendars(resolver: ContentResolver): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        resolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.ACCOUNT_NAME,
                CalendarContract.Calendars.ACCOUNT_TYPE,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.CALENDAR_COLOR,
                CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                CalendarContract.Calendars.VISIBLE,
                CalendarContract.Calendars.IS_PRIMARY,
            ),
            null,
            null,
            null,
        )?.use { c ->
            val iId = c.getColumnIndexOrThrow(CalendarContract.Calendars._ID)
            val iAcc = c.getColumnIndexOrThrow(CalendarContract.Calendars.ACCOUNT_NAME)
            val iType = c.getColumnIndexOrThrow(CalendarContract.Calendars.ACCOUNT_TYPE)
            val iName = c.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME)
            val iColor = c.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_COLOR)
            val iAccess = c.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL)
            val iPrimary = c.getColumnIndexOrThrow(CalendarContract.Calendars.IS_PRIMARY)
            val iVisible = c.getColumnIndexOrThrow(CalendarContract.Calendars.VISIBLE)
            while (c.moveToNext()) {
                val access = c.getInt(iAccess)
                out += mapOf(
                    "id" to c.getLong(iId).toString(),
                    "accountName" to c.getString(iAcc),
                    "accountType" to c.getString(iType),
                    "displayName" to (c.getString(iName) ?: ""),
                    "color" to if (c.isNull(iColor)) null else c.getInt(iColor),
                    "writable" to (access >= CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR),
                    "primary" to (c.getInt(iPrimary) == 1),
                    "visible" to (c.getInt(iVisible) == 1),
                )
            }
        }
        return out
    }

    // ---- events --------------------------------------------------------------

    private fun eventUri(id: Long) =
        ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id)

    private fun readEvents(
        resolver: ContentResolver,
        calendarIds: List<String>,
        fromMs: Long,
        toMs: Long,
    ): List<Map<String, Any?>> {
        if (calendarIds.isEmpty()) return emptyList()
        val wanted = calendarIds.toSet()

        // Instances gives one row per occurrence (recurrence expanded).
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
            .appendPath(fromMs.toString())
            .appendPath(toMs.toString())
            .build()
        data class Occ(val eventId: Long, val begin: Long, val end: Long)
        val occs = mutableListOf<Occ>()
        resolver.query(
            uri,
            arrayOf(
                CalendarContract.Instances.EVENT_ID,
                CalendarContract.Instances.BEGIN,
                CalendarContract.Instances.END,
            ),
            null,
            null,
            "${CalendarContract.Instances.BEGIN} ASC",
        )?.use { c ->
            val iE = c.getColumnIndexOrThrow(CalendarContract.Instances.EVENT_ID)
            val iB = c.getColumnIndexOrThrow(CalendarContract.Instances.BEGIN)
            val iN = c.getColumnIndexOrThrow(CalendarContract.Instances.END)
            while (c.moveToNext()) {
                occs += Occ(c.getLong(iE), c.getLong(iB), c.getLong(iN))
            }
        }
        if (occs.isEmpty()) return emptyList()

        // Master event details, filtered to the wanted calendars.
        data class Master(
            val calendarId: Long,
            val title: String?,
            val description: String?,
            val location: String?,
            val allDay: Boolean,
            val timeZone: String?,
            val rrule: String?,
            val dtstart: Long?,
            val dtend: Long?,
            val duration: String?,
            val originalId: Long?,
            val originalBegin: Long?,
        )
        val masters = mutableMapOf<Long, Master>()
        val ids = occs.map { it.eventId }.distinct()
        for (chunk in ids.chunked(400)) {
            val placeholders = chunk.joinToString(",") { "?" }
            resolver.query(
                CalendarContract.Events.CONTENT_URI,
                arrayOf(
                    CalendarContract.Events._ID,
                    CalendarContract.Events.CALENDAR_ID,
                    CalendarContract.Events.TITLE,
                    CalendarContract.Events.DESCRIPTION,
                    CalendarContract.Events.EVENT_LOCATION,
                    CalendarContract.Events.ALL_DAY,
                    CalendarContract.Events.EVENT_TIMEZONE,
                    CalendarContract.Events.RRULE,
                    CalendarContract.Events.DTSTART,
                    CalendarContract.Events.DTEND,
                    CalendarContract.Events.DURATION,
                    CalendarContract.Events.ORIGINAL_ID,
                    CalendarContract.Events.ORIGINAL_INSTANCE_TIME,
                ),
                "${CalendarContract.Events._ID} IN ($placeholders)",
                chunk.map { it.toString() }.toTypedArray(),
                null,
            )?.use { c ->
                val iId = c.getColumnIndexOrThrow(CalendarContract.Events._ID)
                val iCal = c.getColumnIndexOrThrow(CalendarContract.Events.CALENDAR_ID)
                val iTitle = c.getColumnIndexOrThrow(CalendarContract.Events.TITLE)
                val iDesc = c.getColumnIndexOrThrow(CalendarContract.Events.DESCRIPTION)
                val iLoc = c.getColumnIndexOrThrow(CalendarContract.Events.EVENT_LOCATION)
                val iAllDay = c.getColumnIndexOrThrow(CalendarContract.Events.ALL_DAY)
                val iTz = c.getColumnIndexOrThrow(CalendarContract.Events.EVENT_TIMEZONE)
                val iRrule = c.getColumnIndexOrThrow(CalendarContract.Events.RRULE)
                val iStart = c.getColumnIndexOrThrow(CalendarContract.Events.DTSTART)
                val iEnd = c.getColumnIndexOrThrow(CalendarContract.Events.DTEND)
                val iDur = c.getColumnIndexOrThrow(CalendarContract.Events.DURATION)
                val iOrig = c.getColumnIndexOrThrow(CalendarContract.Events.ORIGINAL_ID)
                val iOrigTime = c.getColumnIndexOrThrow(CalendarContract.Events.ORIGINAL_INSTANCE_TIME)
                while (c.moveToNext()) {
                    val calId = c.getLong(iCal)
                    if (calId.toString() !in wanted) continue
                    masters[c.getLong(iId)] = Master(
                        calendarId = calId,
                        title = c.getString(iTitle),
                        description = c.getString(iDesc),
                        location = c.getString(iLoc),
                        allDay = c.getInt(iAllDay) == 1,
                        timeZone = c.getString(iTz),
                        rrule = c.getString(iRrule),
                        dtstart = if (c.isNull(iStart)) null else c.getLong(iStart),
                        dtend = if (c.isNull(iEnd)) null else c.getLong(iEnd),
                        duration = if (c.isNull(iDur)) null else c.getString(iDur),
                        originalId = if (c.isNull(iOrig)) null else c.getLong(iOrig),
                        originalBegin = if (c.isNull(iOrigTime)) null else c.getLong(iOrigTime),
                    )
                }
            }
        }

        // Attendees and reminders of the same events: only presence and
        // offsets are needed, so one query per chunk each.
        val guests = mutableSetOf<Long>()
        val reminders = mutableMapOf<Long, MutableList<Long>>()
        for (chunk in ids.chunked(400)) {
            val placeholders = chunk.joinToString(",") { "?" }
            val args = chunk.map { it.toString() }.toTypedArray()
            resolver.query(
                CalendarContract.Attendees.CONTENT_URI,
                arrayOf(CalendarContract.Attendees.EVENT_ID),
                "${CalendarContract.Attendees.EVENT_ID} IN ($placeholders)",
                args,
                null,
            )?.use { c -> while (c.moveToNext()) guests += c.getLong(0) }
            resolver.query(
                CalendarContract.Reminders.CONTENT_URI,
                arrayOf(
                    CalendarContract.Reminders.EVENT_ID,
                    CalendarContract.Reminders.MINUTES,
                ),
                "${CalendarContract.Reminders.EVENT_ID} IN ($placeholders)",
                args,
                null,
            )?.use { c ->
                while (c.moveToNext()) {
                    reminders.getOrPut(c.getLong(0)) { mutableListOf() }.add(c.getLong(1))
                }
            }
        }

        val out = mutableListOf<Map<String, Any?>>()
        for (occ in occs) {
            val m = masters[occ.eventId] ?: continue
            out += mapOf(
                "calendarId" to m.calendarId.toString(),
                "eventId" to occ.eventId,
                "beginMs" to occ.begin,
                "endMs" to occ.end,
                "title" to (m.title ?: ""),
                "description" to m.description,
                "location" to m.location,
                "allDay" to m.allDay,
                "timeZone" to m.timeZone,
                "rrule" to m.rrule,
                "masterStartMs" to m.dtstart,
                "masterEndMs" to m.dtend,
                "masterDurationMs" to parseDurationMs(m.duration),
                "originalEventId" to m.originalId,
                "originalBeginMs" to m.originalBegin,
                "guests" to guests.contains(occ.eventId),
                "reminderMinutes" to (reminders[occ.eventId] ?: emptyList<Long>()),
            )
        }
        return out
    }

    // ---- writes ----------------------------------------------------------------

    private fun insertEvent(
        resolver: ContentResolver,
        args: Map<*, *>,
    ): Long {
        val values = eventValues(args, includeCalendar = true)
        val uri = resolver.insert(CalendarContract.Events.CONTENT_URI, values)
            ?: error("insert failed")
        val eventId = ContentUris.parseId(uri)
        // Reminders are separate rows. If one cannot be written the event
        // is removed again, so a failed insert never leaves a copy behind.
        try {
            val minutes = (args["reminderMinutes"] as? List<*>)
                ?.mapNotNull { (it as? Number)?.toInt() }
                ?: emptyList()
            for (m in minutes) {
                val rv = ContentValues().apply {
                    put(CalendarContract.Reminders.EVENT_ID, eventId)
                    put(CalendarContract.Reminders.MINUTES, m)
                    put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
                }
                resolver.insert(CalendarContract.Reminders.CONTENT_URI, rv)
                    ?: error("reminder insert failed")
            }
        } catch (e: Exception) {
            resolver.delete(eventUri(eventId), null, null)
            throw e
        }
        return eventId
    }

    /**
     * The provider's current state of one event, read again right before a
     * write or delete. Same keys as readEvents; for a series beginMs is
     * DTSTART. Null when the event no longer exists.
     */
    private fun readEvent(resolver: ContentResolver, id: Long): Map<String, Any?>? {
        val cols = arrayOf(
            CalendarContract.Events.CALENDAR_ID,
            CalendarContract.Events.TITLE,
            CalendarContract.Events.DESCRIPTION,
            CalendarContract.Events.EVENT_LOCATION,
            CalendarContract.Events.ALL_DAY,
            CalendarContract.Events.EVENT_TIMEZONE,
            CalendarContract.Events.RRULE,
            CalendarContract.Events.DTSTART,
            CalendarContract.Events.DTEND,
            CalendarContract.Events.DURATION,
            CalendarContract.Events.ORIGINAL_ID,
            CalendarContract.Events.ORIGINAL_INSTANCE_TIME,
        )
        val row = resolver.query(eventUri(id), cols, null, null, null)?.use { c ->
            if (!c.moveToFirst()) return null
            fun str(name: String): String? =
                c.getString(c.getColumnIndexOrThrow(name))
            fun long(name: String): Long? {
                val i = c.getColumnIndexOrThrow(name)
                return if (c.isNull(i)) null else c.getLong(i)
            }
            mapOf(
                "calendarId" to (long(CalendarContract.Events.CALENDAR_ID) ?: 0L).toString(),
                "title" to (str(CalendarContract.Events.TITLE) ?: ""),
                "description" to str(CalendarContract.Events.DESCRIPTION),
                "location" to str(CalendarContract.Events.EVENT_LOCATION),
                "allDay" to (long(CalendarContract.Events.ALL_DAY) == 1L),
                "timeZone" to str(CalendarContract.Events.EVENT_TIMEZONE),
                "rrule" to str(CalendarContract.Events.RRULE),
                "start" to long(CalendarContract.Events.DTSTART),
                "dtend" to long(CalendarContract.Events.DTEND),
                "duration" to parseDurationMs(str(CalendarContract.Events.DURATION)),
                "originalId" to long(CalendarContract.Events.ORIGINAL_ID),
                "originalBegin" to long(CalendarContract.Events.ORIGINAL_INSTANCE_TIME),
            )
        } ?: return null
        val start = (row["start"] as? Long) ?: 0L
        val duration = row["duration"] as? Long
        val end = (row["dtend"] as? Long) ?: (duration?.let { start + it } ?: start)
        var guests = false
        resolver.query(
            CalendarContract.Attendees.CONTENT_URI,
            arrayOf(CalendarContract.Attendees.EVENT_ID),
            "${CalendarContract.Attendees.EVENT_ID}=?",
            arrayOf(id.toString()),
            null,
        )?.use { c -> guests = c.moveToFirst() }
        val minutes = mutableListOf<Long>()
        resolver.query(
            CalendarContract.Reminders.CONTENT_URI,
            arrayOf(CalendarContract.Reminders.MINUTES),
            "${CalendarContract.Reminders.EVENT_ID}=?",
            arrayOf(id.toString()),
            null,
        )?.use { c ->
            while (c.moveToNext()) minutes += c.getLong(0)
        }
        return mapOf(
            "calendarId" to row["calendarId"],
            "eventId" to id,
            "beginMs" to start,
            "endMs" to end,
            "title" to row["title"],
            "description" to row["description"],
            "location" to row["location"],
            "allDay" to row["allDay"],
            "timeZone" to row["timeZone"],
            "rrule" to row["rrule"],
            "masterStartMs" to start,
            "masterEndMs" to row["dtend"],
            "masterDurationMs" to duration,
            "originalEventId" to row["originalId"],
            "originalBeginMs" to row["originalBegin"],
            "guests" to guests,
            "reminderMinutes" to minutes,
        )
    }

    /**
     * Cancels one occurrence of a recurring event: an exception row with
     * STATUS_CANCELED. The series keeps every other occurrence.
     */
    private fun deleteOccurrence(resolver: ContentResolver, args: Map<*, *>) {
        val id = (args["eventId"] as? Number)?.toLong() ?: error("eventId required")
        val begin = (args["originalBeginMs"] as? Number)?.toLong()
            ?: error("originalBeginMs required")
        val v = ContentValues().apply {
            put(CalendarContract.Events.ORIGINAL_INSTANCE_TIME, begin)
            put(CalendarContract.Events.STATUS, CalendarContract.Events.STATUS_CANCELED)
        }
        resolver.insert(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_EXCEPTION_URI, id),
            v,
        ) ?: error("cancel occurrence failed")
    }

    /**
     * Moves one occurrence of a recurring event as an exception row. The
     * series is not touched. Returns the id of the exception event.
     */
    private fun updateOccurrence(resolver: ContentResolver, args: Map<*, *>): Long {
        val id = (args["eventId"] as? Number)?.toLong() ?: error("eventId required")
        val begin = (args["originalBeginMs"] as? Number)?.toLong()
            ?: error("originalBeginMs required")
        val v = eventValues(args, includeCalendar = false)
        // Android fills these in from the series and throws when an exception
        // names them (ALLOWED_IN_EXCEPTION in CalendarProvider2). The length
        // goes in as DURATION, from which it works out DTEND.
        val start = v.getAsLong(CalendarContract.Events.DTSTART)
        val end = v.getAsLong(CalendarContract.Events.DTEND)
        if (start != null && end != null) {
            val seconds = ((end - start) / 1000).coerceAtLeast(0)
            val allDay = args["allDay"] == true
            v.put(
                CalendarContract.Events.DURATION,
                if (allDay) "P${(seconds / 86400).coerceAtLeast(1)}D" else "P${seconds}S",
            )
        }
        v.remove(CalendarContract.Events.DTEND)
        v.remove(CalendarContract.Events.RRULE)
        v.put(CalendarContract.Events.ORIGINAL_INSTANCE_TIME, begin)
        val uri = resolver.insert(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_EXCEPTION_URI, id),
            v,
        ) ?: error("update occurrence failed")
        return ContentUris.parseId(uri)
    }

    private fun updateEvent(
        resolver: ContentResolver,
        eventId: Long,
        args: Map<*, *>,
    ) {
        val values = eventValues(args, includeCalendar = false)
        resolver.update(
            eventUri(eventId),
            values,
            "${CalendarContract.Events._ID}=?",
            arrayOf(eventId.toString()),
        )
    }

    private fun eventValues(
        args: Map<*, *>,
        includeCalendar: Boolean,
    ): ContentValues {
        val v = ContentValues()
        if (includeCalendar) {
            v.put(
                CalendarContract.Events.CALENDAR_ID,
                (args["calendarId"] as? String)?.toLongOrNull()
                    ?: error("calendarId required"),
            )
        }
        (args["title"] as? String)?.let { v.put(CalendarContract.Events.TITLE, it) }
        (args["location"] as? String)?.let { v.put(CalendarContract.Events.EVENT_LOCATION, it) }
        if (args.containsKey("description")) {
            (args["description"] as? String)?.let {
                v.put(CalendarContract.Events.DESCRIPTION, it)
            }
        }
        (args["allDay"] as? Boolean)?.let {
            v.put(CalendarContract.Events.ALL_DAY, if (it) 1 else 0)
        }
        // The Dart side names exactly the timing columns Android accepts
        // (see EventWrite.toMap in native.dart): dtend for one-off events,
        // duration for recurring ones. A key that is present with null clears
        // its column; an absent key is left alone.
        (args["dtstart"] as? Number)?.let {
            v.put(CalendarContract.Events.DTSTART, it.toLong())
        }
        if (args.containsKey("dtend")) {
            val end = args["dtend"] as? Number
            if (end == null) v.putNull(CalendarContract.Events.DTEND)
            else v.put(CalendarContract.Events.DTEND, end.toLong())
        }
        for (key in listOf("duration", "eventTimezone", "rrule")) {
            if (!args.containsKey(key)) continue
            val column = when (key) {
                "duration" -> CalendarContract.Events.DURATION
                "eventTimezone" -> CalendarContract.Events.EVENT_TIMEZONE
                else -> CalendarContract.Events.RRULE
            }
            val text = args[key] as? String
            if (text == null) v.putNull(column) else v.put(column, text)
        }
        return v
    }

    /** RFC 5545 duration such as `PT1800S` or `P1DT2H`, in milliseconds. */
    private fun parseDurationMs(text: String?): Long? {
        if (text.isNullOrEmpty()) return null
        val m = DURATION_RE.matchEntire(text) ?: return null
        val g = m.groupValues
        val secs = (g[1].toLongOrNull() ?: 0L) * 604800L +
            (g[2].toLongOrNull() ?: 0L) * 86400L +
            (g[3].toLongOrNull() ?: 0L) * 3600L +
            (g[4].toLongOrNull() ?: 0L) * 60L +
            (g[5].toLongOrNull() ?: 0L)
        return secs * 1000L
    }

    companion object {
        const val CHANNEL = "com.skltn.aurora/calendar"
        private val DURATION_RE = Regex(
            """P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?""",
        )
    }
}
