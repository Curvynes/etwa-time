package ch.bbcag.bbc_student

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class NativeCalendarBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "ch.bbcag.student/calendar"
        private const val REQUEST_CODE_CALENDAR = 4101
        private const val PREFS_NAME = "bbc_student_calendar_prefs"
        private const val KEY_PERMISSION_REQUESTED = "calendar_permission_requested"
        private val OUTLOOK_KEYWORDS = listOf(
            "exchange",
            "outlook",
            "microsoft",
            "office",
            "com.microsoft",
        )
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private var pendingAccessResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAuthorizationStatus" -> result.success(getAuthorizationStatus())
            "requestAccess" -> requestAccess(result)
            "getCalendars" -> result.success(getCalendars())
            "getEvents" -> {
                val calendarIds = (call.argument<List<*>>("calendarIds"))?.map { it.toString() }
                val startMs = call.argument<Number>("startMs")?.toLong()
                val endMs = call.argument<Number>("endMs")?.toLong()
                if (startMs == null || endMs == null) {
                    result.error("INVALID_ARGS", "startMs and endMs are required", null)
                    return
                }
                result.success(getEvents(calendarIds, startMs, endMs))
            }
            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_CALENDAR) return false
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        val pending = pendingAccessResult
        pendingAccessResult = null
        pending?.success(granted)
        return true
    }

    private fun hasCalendarPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.READ_CALENDAR,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun getAuthorizationStatus(): String {
        if (hasCalendarPermission()) {
            return "granted"
        }
        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val wasRequested = prefs.getBoolean(KEY_PERMISSION_REQUESTED, false)
        val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(
            activity,
            Manifest.permission.READ_CALENDAR,
        )
        return if (wasRequested || showRationale) "denied" else "notDetermined"
    }

    private fun requestAccess(result: MethodChannel.Result) {
        if (hasCalendarPermission()) {
            result.success(true)
            return
        }
        if (pendingAccessResult != null) {
            result.error("IN_PROGRESS", "Calendar permission request already in progress", null)
            return
        }
        activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_PERMISSION_REQUESTED, true)
            .apply()
        pendingAccessResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.READ_CALENDAR),
            REQUEST_CODE_CALENDAR,
        )
    }

    private fun isOutlookAccount(
        accountType: String?,
        ownerAccount: String?,
        accountName: String?,
        name: String?,
    ): Boolean {
        val combined = listOfNotNull(accountType, ownerAccount, accountName, name)
            .joinToString(" ")
            .lowercase(Locale.ROOT)
        return OUTLOOK_KEYWORDS.any { combined.contains(it) }
    }

    private fun getCalendars(): List<Map<String, Any?>> {
        if (!hasCalendarPermission()) return emptyList()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.ACCOUNT_TYPE,
            CalendarContract.Calendars.OWNER_ACCOUNT,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.NAME,
        )
        val calendars = mutableListOf<Map<String, Any?>>()
        try {
            activity.contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                projection,
                null,
                null,
                "${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC",
            )?.use { cursor ->
                val idxId = cursor.getColumnIndex(CalendarContract.Calendars._ID)
                val idxDisplay = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME)
                val idxAccountName = cursor.getColumnIndex(CalendarContract.Calendars.ACCOUNT_NAME)
                val idxAccountType = cursor.getColumnIndex(CalendarContract.Calendars.ACCOUNT_TYPE)
                val idxOwner = cursor.getColumnIndex(CalendarContract.Calendars.OWNER_ACCOUNT)
                val idxColor = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_COLOR)
                val idxName = cursor.getColumnIndex(CalendarContract.Calendars.NAME)

                while (cursor.moveToNext()) {
                    val id = if (idxId >= 0) cursor.getLong(idxId).toString() else continue
                    val displayName = if (idxDisplay >= 0) cursor.getString(idxDisplay) else null
                    val name = if (idxName >= 0) cursor.getString(idxName) else null
                    val accountName = if (idxAccountName >= 0) cursor.getString(idxAccountName) else null
                    val accountType = if (idxAccountType >= 0) cursor.getString(idxAccountType) else null
                    val ownerAccount = if (idxOwner >= 0) cursor.getString(idxOwner) else null
                    val colorHex = if (idxColor >= 0 && !cursor.isNull(idxColor)) {
                        String.format(Locale.US, "#%06X", 0xFFFFFF and cursor.getInt(idxColor))
                    } else {
                        null
                    }
                    val sourceTitle = accountName?.takeIf { it.isNotBlank() }
                        ?: ownerAccount?.takeIf { it.isNotBlank() }
                        ?: accountType
                        ?: ""
                    val title = displayName?.takeIf { it.isNotBlank() } ?: name ?: ""

                    calendars.add(
                        mapOf(
                            "id" to id,
                            "title" to title,
                            "sourceTitle" to sourceTitle,
                            "colorHex" to colorHex,
                            "isOutlookSource" to isOutlookAccount(
                                accountType = accountType,
                                ownerAccount = ownerAccount,
                                accountName = accountName,
                                name = name,
                            ),
                        ),
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return calendars
    }

    private fun getEvents(
        calendarIds: List<String>?,
        startMs: Long,
        endMs: Long,
    ): List<Map<String, Any?>> {
        if (!hasCalendarPermission()) return emptyList()
        if (calendarIds != null && calendarIds.isEmpty()) return emptyList()

        val outlookCalendarIds = getCalendars()
            .filter { it["isOutlookSource"] == true }
            .mapNotNull { it["id"] as? String }
            .toSet()

        val uriBuilder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uriBuilder, startMs)
        ContentUris.appendId(uriBuilder, endMs)

        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.DESCRIPTION,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.OWNER_ACCOUNT,
            CalendarContract.Instances.CUSTOM_APP_URI,
        )

        var selection: String? = null
        var selectionArgs: Array<String>? = null
        if (calendarIds != null) {
            val placeholders = calendarIds.joinToString(",") { "?" }
            selection = "${CalendarContract.Instances.CALENDAR_ID} IN ($placeholders)"
            selectionArgs = calendarIds.toTypedArray()
        }

        val events = mutableListOf<Map<String, Any?>>()
        try {
            activity.contentResolver.query(
                uriBuilder.build(),
                projection,
                selection,
                selectionArgs,
                "${CalendarContract.Instances.BEGIN} ASC",
            )?.use { cursor ->
                val idxEventId = cursor.getColumnIndex(CalendarContract.Instances.EVENT_ID)
                val idxCalId = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_ID)
                val idxCalTitle = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_DISPLAY_NAME)
                val idxTitle = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
                val idxLocation = cursor.getColumnIndex(CalendarContract.Instances.EVENT_LOCATION)
                val idxDescription = cursor.getColumnIndex(CalendarContract.Instances.DESCRIPTION)
                val idxBegin = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
                val idxEnd = cursor.getColumnIndex(CalendarContract.Instances.END)
                val idxAllDay = cursor.getColumnIndex(CalendarContract.Instances.ALL_DAY)
                val idxOwner = cursor.getColumnIndex(CalendarContract.Instances.OWNER_ACCOUNT)
                val idxCustomUri = cursor.getColumnIndex(CalendarContract.Instances.CUSTOM_APP_URI)

                while (cursor.moveToNext()) {
                    val eventId = if (idxEventId >= 0) cursor.getLong(idxEventId) else continue
                    val beginMs = if (idxBegin >= 0) cursor.getLong(idxBegin) else continue
                    val endValMs = if (idxEnd >= 0) cursor.getLong(idxEnd) else beginMs
                    val calendarId = if (idxCalId >= 0) cursor.getLong(idxCalId).toString() else ""
                    val calendarTitle = if (idxCalTitle >= 0) cursor.getString(idxCalTitle) ?: "" else ""
                    val title = if (idxTitle >= 0) cursor.getString(idxTitle) ?: "" else ""
                    val location = if (idxLocation >= 0) cursor.getString(idxLocation) else null
                    val notes = if (idxDescription >= 0) cursor.getString(idxDescription) else null
                    val isAllDay = idxAllDay >= 0 && cursor.getInt(idxAllDay) != 0
                    val ownerAccount = if (idxOwner >= 0) cursor.getString(idxOwner) else null
                    val customUri = if (idxCustomUri >= 0) cursor.getString(idxCustomUri) else null
                    val isOutlook = outlookCalendarIds.contains(calendarId) || isOutlookAccount(
                        accountType = null,
                        ownerAccount = ownerAccount,
                        accountName = null,
                        name = calendarTitle,
                    )

                    events.add(
                        mapOf(
                            "id" to "${eventId}_$beginMs",
                            "calendarId" to calendarId,
                            "calendarTitle" to calendarTitle,
                            "title" to title,
                            "location" to location,
                            "notes" to notes,
                            "startMs" to beginMs,
                            "endMs" to endValMs,
                            "isAllDay" to isAllDay,
                            "isOutlookSource" to isOutlook,
                            "url" to customUri?.takeIf { it.isNotBlank() },
                        ),
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return events
    }
}
