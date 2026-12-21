package com.etuza.ai.sms

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

data class StoredSms(
    val id: Long,
    val address: String,
    val body: String,
    val timestamp: Long,
    val incoming: Boolean,
    val status: String
)

class SmsMessageStore(context: Context) : SQLiteOpenHelper(context, "etuza_sms.db", null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE sms_messages (
                _id INTEGER PRIMARY KEY AUTOINCREMENT,
                address TEXT NOT NULL,
                body TEXT NOT NULL,
                timestamp INTEGER NOT NULL,
                incoming INTEGER NOT NULL,
                status TEXT NOT NULL,
                dedupe_key TEXT NOT NULL UNIQUE
            )"""
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Keep local messages; future schema changes must use explicit migrations.
    }

    @Synchronized
    fun insert(address: String, body: String, timestamp: Long, incoming: Boolean, status: String = "received"): Long {
        if (address.isBlank() || body.isBlank()) return -1L
        val dedupeKey = "$address|$timestamp|$incoming|${body.hashCode()}"
        val values = ContentValues().apply {
            put("address", address)
            put("body", body)
            put("timestamp", timestamp)
            put("incoming", if (incoming) 1 else 0)
            put("status", status)
            put("dedupe_key", dedupeKey)
        }
        return writableDatabase.insertWithOnConflict("sms_messages", null, values, SQLiteDatabase.CONFLICT_IGNORE)
    }

    @Synchronized
    fun recent(limit: Int = 500): List<StoredSms> {
        val result = mutableListOf<StoredSms>()
        readableDatabase.query(
            "sms_messages",
            arrayOf("_id", "address", "body", "timestamp", "incoming", "status"),
            null, null, null, null, "timestamp DESC", limit.coerceIn(1, 1000).toString()
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += StoredSms(
                    cursor.getLong(0), cursor.getString(1), cursor.getString(2),
                    cursor.getLong(3), cursor.getInt(4) == 1, cursor.getString(5)
                )
            }
        }
        return result
    }
}
