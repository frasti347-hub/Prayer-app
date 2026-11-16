package com.example.prayer_app.alarm

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.UserManager
import org.json.JSONArray
import org.json.JSONObject

/** SQLite owns prayer state. A minimal device-protected projection supports Direct Boot.
 * Before-unlock responses are journaled there and applied before the next SQLite read.
 * Account IDs, credentials and location are never copied into the projection. */
object AlarmStore {
    private val fields = listOf("status", "next_alarm_at", "fire_count", "delay_count", "first_fired_at",
        "confirmed_at", "response_bucket", "follow_up_at", "effective_time", "history_upload_failed")
    fun storage(context: Context): Context = if (Build.VERSION.SDK_INT >= 24)
        context.createDeviceProtectedStorageContext() else context
    fun prefs(context: Context) = storage(context).getSharedPreferences("prayer_alarms", Context.MODE_PRIVATE)
    fun unlocked(context: Context) = Build.VERSION.SDK_INT < 24 ||
        context.getSystemService(UserManager::class.java).isUserUnlocked

    private fun open(context: Context): SQLiteDatabase? {
        if (!unlocked(context)) return null
        val file = context.getDatabasePath("prayer_app.db")
        if (!file.exists()) return null
        val database = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE)
        // Dart owns upgrades. Journal responses until the upgraded schema is open.
        // Version 6 is the first whose CHECK accepts the alarm_off outcome.
        if (database.version < 6) { database.close(); return null }
        return database.also {
            it.rawQuery("PRAGMA busy_timeout=5000", null).use { cursor -> cursor.moveToFirst() }
            it.execSQL("PRAGMA foreign_keys=ON")
        }
    }

    @Synchronized
    fun <T> change(context: Context, action: (MutableList<JSONObject>) -> T): T {
        val preferences = prefs(context)
        val mirror = JSONArray(preferences.getString("rows", "[]"))
        val db = open(context)
        val rows = mutableListOf<JSONObject>()
        if (db == null) {
            for (i in 0 until mirror.length()) rows.add(mirror.getJSONObject(i))
        } else {
            db.beginTransaction()
            try {
                if (preferences.getBoolean("dirty", false)) {
                    for (i in 0 until mirror.length()) {
                        val row = mirror.getJSONObject(i)
                        if (!row.optBoolean("dirty", false)) continue
                        update(db, row)
                    }
                }
                val owner = context.getSharedPreferences("prayer_alarm_account", Context.MODE_PRIVATE).getString("user", null)
                val ownership = ContentValues().apply { if (owner == null) putNull("history_user_id") else put("history_user_id", owner) }
                db.update("prayer_instances", ownership, "status='pending' AND fire_count=0", null)
                // Look up the next prayer by its calendar sequence, including
                // terminal rows omitted from this active alarm working set.
                db.rawQuery("""SELECT i.*, n.effective_time AS cutoff, s.sunrise_time AS alarm_end_at FROM prayer_instances i
                    JOIN prayer_schedule s ON s.date=i.date AND s.prayer_name=i.prayer_name
                    LEFT JOIN prayer_schedule n ON n.date = CASE WHEN i.prayer_name='Isha'
                        THEN date(i.date, '+1 day') ELSE i.date END
                    AND n.prayer_name = CASE i.prayer_name WHEN 'Fajr' THEN 'Dhuhr'
                        WHEN 'Dhuhr' THEN 'Asr' WHEN 'Asr' THEN 'Maghrib'
                        WHEN 'Maghrib' THEN 'Isha' WHEN 'Isha' THEN 'Fajr' END
                    WHERE i.status NOT IN ('confirmed','missed') OR i.follow_up_at IS NOT NULL OR i.effective_time>=?
                    ORDER BY i.date, CASE i.prayer_name WHEN 'Fajr' THEN 0 WHEN 'Dhuhr' THEN 1
                        WHEN 'Asr' THEN 2 WHEN 'Maghrib' THEN 3 ELSE 4 END""",
                    arrayOf((System.currentTimeMillis() - 2 * 86_400_000L).toString())).use { cursor ->
                    while (cursor.moveToNext()) {
                        val row = JSONObject()
                        for (i in 0 until cursor.columnCount) {
                            val value: Any = if (cursor.isNull(i)) JSONObject.NULL else when (cursor.getType(i)) {
                                android.database.Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(i)
                                else -> cursor.getString(i)
                            }
                            row.put(cursor.getColumnName(i), value)
                        }
                        rows.add(row)
                    }
                }
                rows.forEach { if (!it.has("delay_count")) it.put("delay_count", delays(it)) }
                val result = action(rows)
                rows.forEach { update(db, it) }
                db.setTransactionSuccessful()
                // Do not clear the journal until SQLite has committed.
                db.endTransaction()
                // Consume the committed SQLite status, including writes while Flutter is stopped.
                com.example.prayer_app.social.SocialBlockerRuntime.reconcile(context)
                writeMirror(context, rows, false)
                return result
            } finally {
                if (db.inTransaction()) db.endTransaction()
                db.close()
            }
        }
        rows.forEach { if (!it.has("delay_count")) it.put("delay_count", delays(it)) }
        val result = action(rows)
        rows.forEach { it.put("dirty", true) }
        writeMirror(context, rows, true)
        return result
    }

    private fun update(db: SQLiteDatabase, row: JSONObject) {
        if (!row.has("delay_count")) row.put("delay_count", delays(row))
        val values = ContentValues()
        for (field in fields) {
            if (row.isNull(field)) values.putNull(field)
            else if (field == "status" || field == "response_bucket") values.put(field, row.getString(field))
            else values.put(field, row.getLong(field))
        }
        db.update("prayer_instances", values, "id=?", arrayOf(row.getLong("id").toString()))
    }

    fun delays(row: JSONObject): Int = row.optInt("delay_count",
        if (row.optString("status") == "pending") row.optInt("fire_count")
        else maxOf(0, row.optInt("fire_count") - 1))

    private fun writeMirror(context: Context, rows: List<JSONObject>, dirty: Boolean) {
        val projection = JSONArray()
        rows.forEachIndexed { index, source ->
            val next = if (source.has("cutoff")) source.longOrNull("cutoff") else rows.getOrNull(index + 1)?.optLong("effective_time")
            source.put("cutoff", next ?: JSONObject.NULL)
            if (!AlarmRules.terminal(source.getString("status")) || !source.isNull("follow_up_at") || source.optBoolean("dirty")) {
                val row = JSONObject()
                (fields + listOf("id", "date", "prayer_name", "cutoff", "alarm_end_at", "dirty")).forEach {
                    if (source.has(it)) row.put(it, source.get(it))
                }
                projection.put(row)
            }
        }
        check(prefs(context).edit().putString("rows", projection.toString())
            .putBoolean("dirty", dirty).commit()) { "Could not persist alarm recovery data" }
    }

    fun cutoff(rows: List<JSONObject>, index: Int): Long? =
        if (rows[index].has("cutoff")) rows[index].longOrNull("cutoff") else rows.getOrNull(index + 1)?.optLong("effective_time")

    fun writeTest(context: Context, date: String, prayer: String, bucket: String?) {
        check(AlarmRuntime.isDebug(context))
        require(prayer in AlarmRules.prayers)
        require(bucket == null || bucket in listOf("bright_green", "green_yellow", "yellow_green", "yellow", "red"))
        val db = open(context) ?: error("Open the app once before testing")
        db.use {
            if (bucket == null) it.delete("prayer_test_records", "date=? AND prayer_name=?", arrayOf(date, prayer))
            else it.insertWithOnConflict("prayer_test_records", null, ContentValues().apply {
                put("date", date); put("prayer_name", prayer); put("response_bucket", bucket)
                if (bucket == "red") putNull("confirmed_at") else put("confirmed_at", System.currentTimeMillis())
            }, SQLiteDatabase.CONFLICT_REPLACE)
        }
    }
}

fun JSONObject.longOrNull(key: String): Long? = if (isNull(key)) null else getLong(key)
