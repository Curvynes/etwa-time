package ch.bbcag.bbc_student

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import ch.bbcag.student.R
import org.json.JSONArray
import org.json.JSONObject

object EtwaWidgetStore {
    private const val PREFS_NAME = "etwa_widget_store"
    private const val KEY_SNAPSHOT_JSON = "snapshot_json_v1"

    private data class Palette(
        val isDark: Boolean,
        val bgRes: Int,
        val subtleRes: Int,
        val alertRes: Int,
        val ink: Int,
        val ink2: Int,
        val ink3: Int,
        val hairline: Int,
        val accent: Int,
        val pos: Int,
        val warn: Int,
        val crit: Int,
        val blue: Int,
        val green: Int,
        val mag: Int,
    )

    private fun palette(context: Context, root: JSONObject): Palette {
        val pref = root.optString("theme", "system")
        val systemDark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val isDark = when (pref) {
            "dark" -> true
            "light" -> false
            else -> systemDark
        }
        return if (isDark) {
            Palette(
                isDark = true,
                bgRes = R.drawable.widget_bg_dark,
                subtleRes = R.drawable.widget_subtle_dark,
                alertRes = R.drawable.widget_alert_dark,
                ink = 0xFFF2F2F2.toInt(),
                ink2 = 0xFFA3A3A3.toInt(),
                ink3 = 0xFF737373.toInt(),
                hairline = 0x17FFFFFF,
                accent = 0xFF7E78C9.toInt(),
                pos = 0xFF4CD980.toInt(),
                warn = 0xFFF2A93B.toInt(),
                crit = 0xFFF26B63.toInt(),
                blue = 0xFF5FAEE8.toInt(),
                green = 0xFF3BAE82.toInt(),
                mag = 0xFFE673BF.toInt(),
            )
        } else {
            Palette(
                isDark = false,
                bgRes = R.drawable.widget_bg_light,
                subtleRes = R.drawable.widget_subtle_light,
                alertRes = R.drawable.widget_alert_light,
                ink = 0xFF14181F.toInt(),
                ink2 = 0xFF525B66.toInt(),
                ink3 = 0xFF7C8591.toInt(),
                hairline = 0x1814181F,
                accent = 0xFF302683.toInt(),
                pos = 0xFF009640.toInt(),
                warn = 0xFFB25E09.toInt(),
                crit = 0xFFE8393B.toInt(),
                blue = 0xFF2C67AE.toInt(),
                green = 0xFF006B47.toInt(),
                mag = 0xFFAF1280.toInt(),
            )
        }
    }

    fun saveAndRefresh(context: Context, snapshotJson: String): Boolean {
        return try {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_SNAPSHOT_JSON, snapshotJson)
                .apply()
            updateAll(context)
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun loadJson(context: Context): JSONObject {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SNAPSHOT_JSON, null)
        if (raw.isNullOrBlank()) return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Throwable) {
            JSONObject()
        }
    }

    private val providers: List<Pair<Class<*>, (Context, JSONObject) -> RemoteViews>> = listOf(
        EtwaNextLessonWidgetProvider::class.java to ::buildW1,
        EtwaSbbCommuteWidgetProvider::class.java to ::buildW2,
        EtwaWorkHoursWidgetProvider::class.java to ::buildW3,
        EtwaGradesWidgetProvider::class.java to ::buildW4,
        EtwaDailyMixWidgetProvider::class.java to ::buildW5,
        EtwaFullAgendaWidgetProvider::class.java to ::buildW6,
        EtwaLockInlineWidgetProvider::class.java to ::buildL1,
        EtwaLockCircularWidgetProvider::class.java to ::buildL2,
        EtwaLockCompactWidgetProvider::class.java to ::buildL3,
    )

    fun syncLiveCard(context: Context) {
        try {
            val root = loadJson(context)
            EtwaLockLiveCardManager.sync(context, root)
        } catch (_: Throwable) {
        }
    }

    fun updateProvider(
        context: Context,
        manager: AppWidgetManager,
        providerClass: Class<*>,
        appWidgetIds: IntArray,
    ) {
        if (appWidgetIds.isEmpty()) return
        val builder = providers.firstOrNull { it.first == providerClass }?.second ?: return
        try {
            val root = loadJson(context)
            val rv = builder(context, root)
            for (id in appWidgetIds) {
                try {
                    manager.updateAppWidget(id, rv)
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
        }
    }

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val root = loadJson(context)
        try {
            EtwaLockLiveCardManager.sync(context, root)
        } catch (_: Throwable) {
        }

        for ((cls, builder) in providers) {
            try {
                val ids = manager.getAppWidgetIds(ComponentName(context, cls))
                if (ids != null && ids.isNotEmpty()) {
                    val rv = builder(context, root)
                    for (id in ids) {
                        try {
                            manager.updateAppWidget(id, rv)
                        } catch (_: Throwable) {
                        }
                    }
                }
            } catch (_: Throwable) {
            }
        }
    }

    private fun tabIntent(context: Context, tab: String, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("bbcstudent://tab/$tab")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun sbbBg(category: String): Int {
        return when (category) {
            "longDistance" -> R.drawable.widget_sbb_red
            "sBahn" -> R.drawable.widget_sbb_dark
            else -> R.drawable.widget_sbb_regional
        }
    }

    private fun toneColor(p: Palette, tone: String): Int {
        return when (tone) {
            "critical" -> p.crit
            "warning" -> p.warn
            "positive" -> p.pos
            else -> p.ink3
        }
    }

    private fun sourceColor(p: Palette, sourceKey: String): Int {
        return when (sourceKey) {
            "extranet" -> p.accent
            "tam" -> p.blue
            "outlook" -> p.green
            "moodle" -> p.mag
            else -> p.ink2
        }
    }

    fun buildW1(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w1_next_lesson)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setInt(R.id.w1_tilde, "setColorFilter", p.ink)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "calendar", 101))

        val ev = root.optJSONObject("nextEvent") ?: JSONObject()
        val isCancelled = ev.optBoolean("isCancelled", false)
        rv.setTextViewText(R.id.w1_kicker, ev.optString("kicker", "HEUTE"))
        rv.setTextColor(R.id.w1_kicker, if (isCancelled) p.crit else p.accent)
        rv.setTextViewText(R.id.w1_time, ev.optString("timeRange", ""))
        rv.setTextColor(R.id.w1_time, p.ink2)
        rv.setTextViewText(R.id.w1_title, ev.optString("title", "Keine Termine"))
        rv.setTextColor(R.id.w1_title, p.ink)
        rv.setTextViewText(R.id.w1_subtitle, ev.optString("subtitle", "Kalender aktuell"))
        rv.setTextColor(R.id.w1_subtitle, p.ink3)
        rv.setTextViewText(R.id.w1_footer, ev.optString("footer", "Freie Zeit"))
        rv.setTextColor(R.id.w1_footer, p.ink3)

        val pct = ev.optInt("progressPercent", 0).coerceIn(0, 100)
        if (p.isDark) {
            rv.setViewVisibility(R.id.w1_progress_dark, View.VISIBLE)
            rv.setViewVisibility(R.id.w1_progress_light, View.GONE)
            rv.setProgressBar(R.id.w1_progress_dark, 100, pct, false)
        } else {
            rv.setViewVisibility(R.id.w1_progress_dark, View.GONE)
            rv.setViewVisibility(R.id.w1_progress_light, View.VISIBLE)
            rv.setProgressBar(R.id.w1_progress_light, 100, pct, false)
        }
        return rv
    }

    fun buildW2(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w2_sbb_commute)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 102))

        val c = root.optJSONObject("commute") ?: JSONObject()
        rv.setTextViewText(R.id.w2_route, c.optString("route", "SBB Pendelweg"))
        rv.setTextColor(R.id.w2_route, p.ink)
        rv.setTextViewText(R.id.w2_weather, root.optString("weatherTemp", ""))
        rv.setTextColor(R.id.w2_weather, p.ink2)

        val r1 = c.optJSONObject("row1")
        if (r1 != null) {
            rv.setInt(R.id.w2_row1, "setBackgroundResource", if (r1.optBoolean("isCancelled")) p.alertRes else p.subtleRes)
            rv.setInt(R.id.w2_line1, "setBackgroundResource", sbbBg(r1.optString("category", "")))
            rv.setTextViewText(R.id.w2_line1, r1.optString("line", "SBB"))
            rv.setTextViewText(R.id.w2_dep1, r1.optString("departure", "--:--"))
            rv.setTextColor(R.id.w2_dep1, p.ink)
            rv.setTextViewText(R.id.w2_status1, r1.optString("status", ""))
            rv.setTextColor(R.id.w2_status1, toneColor(p, r1.optString("statusTone", "positive")))
            rv.setTextViewText(R.id.w2_plat1, r1.optString("platform", ""))
            rv.setTextColor(R.id.w2_plat1, p.ink2)
        } else {
            rv.setInt(R.id.w2_row1, "setBackgroundResource", p.subtleRes)
            rv.setInt(R.id.w2_line1, "setBackgroundResource", R.drawable.widget_sbb_red)
            rv.setTextViewText(R.id.w2_line1, "SBB")
            rv.setTextViewText(R.id.w2_dep1, "--:--")
            rv.setTextColor(R.id.w2_dep1, p.ink)
            rv.setTextViewText(R.id.w2_status1, "Keine Verbindungen")
            rv.setTextColor(R.id.w2_status1, p.ink3)
            rv.setTextViewText(R.id.w2_plat1, "")
        }

        val r2 = c.optJSONObject("row2")
        if (r2 != null) {
            rv.setViewVisibility(R.id.w2_row2, View.VISIBLE)
            rv.setInt(R.id.w2_row2, "setBackgroundResource", if (r2.optBoolean("isCancelled")) p.alertRes else p.subtleRes)
            rv.setInt(R.id.w2_line2, "setBackgroundResource", sbbBg(r2.optString("category", "")))
            rv.setTextViewText(R.id.w2_line2, r2.optString("line", "SBB"))
            rv.setTextViewText(R.id.w2_dep2, r2.optString("departure", "--:--"))
            rv.setTextColor(R.id.w2_dep2, p.ink)
            rv.setTextViewText(R.id.w2_status2, r2.optString("status", ""))
            rv.setTextColor(R.id.w2_status2, toneColor(p, r2.optString("statusTone", "neutral")))
            rv.setTextViewText(R.id.w2_plat2, r2.optString("platform", ""))
            rv.setTextColor(R.id.w2_plat2, p.ink2)
        } else {
            rv.setInt(R.id.w2_row2, "setBackgroundResource", p.subtleRes)
            rv.setTextViewText(R.id.w2_dep2, "--:--")
            rv.setTextColor(R.id.w2_dep2, p.ink2)
            rv.setTextViewText(R.id.w2_status2, "")
            rv.setTextViewText(R.id.w2_plat2, "")
        }
        return rv
    }

    fun buildW3(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w3_work_hours)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setInt(R.id.w3_divider, "setBackgroundColor", p.hairline)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "hours", 103))

        val w = root.optJSONObject("workHours") ?: JSONObject()
        val flexPos = w.optBoolean("flextimePositive", true)

        rv.setTextColor(R.id.w3_label, p.ink2)
        rv.setTextViewText(R.id.w3_badge, w.optString("badge", "Extranet"))
        rv.setTextColor(R.id.w3_badge, p.accent)
        rv.setTextViewText(R.id.w3_hours, w.optString("todayFormatted", "--:--"))
        rv.setTextColor(R.id.w3_hours, p.ink)
        rv.setTextViewText(R.id.w3_target, w.optString("targetFormatted", "/ 8.2h"))
        rv.setTextColor(R.id.w3_target, p.ink3)

        rv.setTextColor(R.id.w3_flex_label, p.ink3)
        rv.setTextViewText(R.id.w3_flex, w.optString("flextime", "--"))
        rv.setTextColor(R.id.w3_flex, if (flexPos) p.pos else p.crit)

        rv.setTextColor(R.id.w3_vac_label, p.ink3)
        rv.setTextViewText(R.id.w3_vac, w.optString("vacation", "--"))
        rv.setTextColor(R.id.w3_vac, p.ink)

        val pct = w.optInt("progressPercent", 0).coerceIn(0, 100)
        if (p.isDark) {
            rv.setViewVisibility(R.id.w3_progress_dark, View.VISIBLE)
            rv.setViewVisibility(R.id.w3_progress_light, View.GONE)
            rv.setProgressBar(R.id.w3_progress_dark, 100, pct, false)
        } else {
            rv.setViewVisibility(R.id.w3_progress_dark, View.GONE)
            rv.setViewVisibility(R.id.w3_progress_light, View.VISIBLE)
            rv.setProgressBar(R.id.w3_progress_light, 100, pct, false)
        }
        return rv
    }

    fun buildW4(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w4_grades)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setInt(R.id.w4_divider, "setBackgroundColor", p.hairline)
        rv.setInt(R.id.w4_status, "setBackgroundResource", p.subtleRes)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "grades", 104))

        val g = root.optJSONObject("grades") ?: JSONObject()
        val statusPos = g.optBoolean("statusPositive", true)

        rv.setTextColor(R.id.w4_label, p.ink2)
        rv.setTextViewText(R.id.w4_status, g.optString("statusLabel", "Keine Noten"))
        rv.setTextColor(R.id.w4_status, if (statusPos) p.pos else p.crit)
        rv.setTextViewText(R.id.w4_avg, g.optString("average", "--"))
        rv.setTextColor(R.id.w4_avg, p.ink)
        rv.setTextColor(R.id.w4_avg_sub, p.ink3)

        val recent = g.optJSONArray("recent") ?: JSONArray()
        if (recent.length() > 0) {
            val r1 = recent.getJSONObject(0)
            rv.setViewVisibility(R.id.w4_g1_row, View.VISIBLE)
            rv.setTextViewText(R.id.w4_g1_name, r1.optString("subject", ""))
            rv.setTextColor(R.id.w4_g1_name, p.ink2)
            rv.setTextViewText(R.id.w4_g1_val, r1.optString("grade", ""))
            rv.setTextColor(R.id.w4_g1_val, if (r1.optBoolean("isPassing", true)) p.pos else p.crit)
        } else {
            rv.setTextViewText(R.id.w4_g1_name, "Noch keine Noten")
            rv.setTextColor(R.id.w4_g1_name, p.ink3)
            rv.setTextViewText(R.id.w4_g1_val, "")
        }

        if (recent.length() > 1) {
            val r2 = recent.getJSONObject(1)
            rv.setViewVisibility(R.id.w4_g2_row, View.VISIBLE)
            rv.setTextViewText(R.id.w4_g2_name, r2.optString("subject", ""))
            rv.setTextColor(R.id.w4_g2_name, p.ink2)
            rv.setTextViewText(R.id.w4_g2_val, r2.optString("grade", ""))
            rv.setTextColor(R.id.w4_g2_val, if (r2.optBoolean("isPassing", true)) p.pos else p.crit)
        } else {
            rv.setViewVisibility(R.id.w4_g2_row, View.GONE)
        }
        return rv
    }

    fun buildW5(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w5_daily_mix)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setInt(R.id.w5_divider, "setBackgroundColor", p.hairline)
        rv.setInt(R.id.w5_right_div, "setBackgroundColor", p.hairline)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 105))
        rv.setOnClickPendingIntent(R.id.w5_left_panel, tabIntent(context, "calendar", 1051))
        rv.setOnClickPendingIntent(R.id.w5_right_panel, tabIntent(context, "hours", 1052))

        rv.setTextViewText(R.id.w5_kicker, root.optString("dateHeader", "HEUTE"))
        rv.setTextColor(R.id.w5_kicker, p.accent)

        val events = root.optJSONArray("agendaEvents") ?: JSONArray()
        if (events.length() > 0) {
            val e1 = events.getJSONObject(0)
            rv.setViewVisibility(R.id.w5_e1_wrap, View.VISIBLE)
            rv.setInt(R.id.w5_e1_bar, "setBackgroundColor", sourceColor(p, e1.optString("sourceKey", "tam")))
            rv.setTextViewText(R.id.w5_e1_title, e1.optString("title", ""))
            rv.setTextColor(R.id.w5_e1_title, p.ink)
            rv.setTextViewText(R.id.w5_e1_sub, "${e1.optString("time", "")} · ${e1.optString("subtitle", "")}")
            rv.setTextColor(R.id.w5_e1_sub, p.ink3)
        } else {
            rv.setInt(R.id.w5_e1_bar, "setBackgroundColor", p.accent)
            rv.setTextViewText(R.id.w5_e1_title, "Keine Termine")
            rv.setTextColor(R.id.w5_e1_title, p.ink2)
            rv.setTextViewText(R.id.w5_e1_sub, "Freie Zeit")
            rv.setTextColor(R.id.w5_e1_sub, p.ink3)
        }

        if (events.length() > 1) {
            val e2 = events.getJSONObject(1)
            rv.setViewVisibility(R.id.w5_e2_wrap, View.VISIBLE)
            rv.setInt(R.id.w5_e2_bar, "setBackgroundColor", sourceColor(p, e2.optString("sourceKey", "moodle")))
            rv.setTextViewText(R.id.w5_e2_title, e2.optString("title", ""))
            rv.setTextColor(R.id.w5_e2_title, p.ink)
            rv.setTextViewText(R.id.w5_e2_sub, "${e2.optString("time", "")} · ${e2.optString("subtitle", "")}")
            rv.setTextColor(R.id.w5_e2_sub, p.ink3)
        } else {
            rv.setViewVisibility(R.id.w5_e2_wrap, View.GONE)
        }

        val c = root.optJSONObject("commute") ?: JSONObject()
        val r1 = c.optJSONObject("row1")
        if (r1 != null) {
            rv.setInt(R.id.w5_train, "setBackgroundResource", sbbBg(r1.optString("category", "")))
            rv.setTextViewText(R.id.w5_train, r1.optString("line", "SBB"))
            rv.setTextViewText(R.id.w5_plat, r1.optString("platform", ""))
            rv.setTextColor(R.id.w5_plat, p.ink2)
            rv.setTextViewText(R.id.w5_dep, r1.optString("departure", "--:--"))
            rv.setTextColor(R.id.w5_dep, if (r1.optBoolean("isCancelled")) p.crit else p.ink)
        } else {
            rv.setInt(R.id.w5_train, "setBackgroundResource", R.drawable.widget_sbb_red)
            rv.setTextViewText(R.id.w5_train, "SBB")
            rv.setTextViewText(R.id.w5_plat, "")
            rv.setTextViewText(R.id.w5_dep, "--:--")
            rv.setTextColor(R.id.w5_dep, p.ink2)
        }

        val w = root.optJSONObject("workHours") ?: JSONObject()
        val temp = root.optString("weatherTemp", "")
        val flex = w.optString("flextime", "--")
        rv.setTextColor(R.id.w5_flex_label, p.ink3)
        rv.setTextViewText(R.id.w5_flex, if (temp.isNotEmpty()) "$flex · $temp" else flex)
        rv.setTextColor(R.id.w5_flex, if (w.optBoolean("flextimePositive", true)) p.pos else p.crit)
        return rv
    }

    fun buildW6(context: Context, root: JSONObject): RemoteViews {
        val p = palette(context, root)
        val rv = RemoteViews(context.packageName, R.layout.widget_w6_full_agenda)
        rv.setInt(R.id.widget_root, "setBackgroundResource", p.bgRes)
        rv.setInt(R.id.w6_footer_div, "setBackgroundColor", p.hairline)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 106))

        rv.setTextViewText(R.id.w6_date, root.optString("dateHeader", "HEUTE"))
        rv.setTextColor(R.id.w6_date, p.accent)
        rv.setTextColor(R.id.w6_heading, p.ink)
        rv.setTextViewText(R.id.w6_temp, root.optString("weatherHighLow", root.optString("weatherTemp", "")))
        rv.setTextColor(R.id.w6_temp, p.ink)
        rv.setTextViewText(R.id.w6_place, root.optString("weatherPlace", ""))
        rv.setTextColor(R.id.w6_place, p.ink3)

        val c = root.optJSONObject("commute") ?: JSONObject()
        val r1 = c.optJSONObject("row1")
        if (r1 != null) {
            rv.setInt(R.id.w6_sbb_card, "setBackgroundResource", if (r1.optBoolean("isCancelled")) p.alertRes else p.subtleRes)
            rv.setInt(R.id.w6_sbb_line, "setBackgroundResource", sbbBg(r1.optString("category", "")))
            rv.setTextViewText(R.id.w6_sbb_line, r1.optString("line", "SBB"))
            rv.setTextViewText(R.id.w6_sbb_route, "${r1.optString("departure", "")} · ${c.optString("route", "")}")
            rv.setTextColor(R.id.w6_sbb_route, p.ink)
            rv.setTextViewText(R.id.w6_sbb_plat, r1.optString("platform", r1.optString("status", "")))
            rv.setTextColor(R.id.w6_sbb_plat, toneColor(p, r1.optString("statusTone", "neutral")))
        } else {
            rv.setInt(R.id.w6_sbb_card, "setBackgroundResource", p.subtleRes)
            rv.setInt(R.id.w6_sbb_line, "setBackgroundResource", R.drawable.widget_sbb_red)
            rv.setTextViewText(R.id.w6_sbb_line, "SBB")
            rv.setTextViewText(R.id.w6_sbb_route, c.optString("route", "SBB Pendelweg"))
            rv.setTextColor(R.id.w6_sbb_route, p.ink2)
            rv.setTextViewText(R.id.w6_sbb_plat, "")
        }

        val rows = listOf(
            intArrayOf(R.id.w6_row1, R.id.w6_bar1, R.id.w6_title1, R.id.w6_sub1, R.id.w6_time1),
            intArrayOf(R.id.w6_row2, R.id.w6_bar2, R.id.w6_title2, R.id.w6_sub2, R.id.w6_time2),
            intArrayOf(R.id.w6_row3, R.id.w6_bar3, R.id.w6_title3, R.id.w6_sub3, R.id.w6_time3),
            intArrayOf(R.id.w6_row4, R.id.w6_bar4, R.id.w6_title4, R.id.w6_sub4, R.id.w6_time4),
        )
        val events = root.optJSONArray("agendaEvents") ?: JSONArray()
        if (events.length() == 0) {
            rv.setViewVisibility(R.id.w6_empty, View.VISIBLE)
            rv.setTextColor(R.id.w6_empty, p.ink3)
        } else {
            rv.setViewVisibility(R.id.w6_empty, View.GONE)
        }

        for (i in rows.indices) {
            val ids = rows[i]
            if (i < events.length()) {
                val ev = events.getJSONObject(i)
                rv.setViewVisibility(ids[0], View.VISIBLE)
                rv.setInt(ids[1], "setBackgroundColor", sourceColor(p, ev.optString("sourceKey", "tam")))
                rv.setTextViewText(ids[2], ev.optString("title", ""))
                rv.setTextColor(ids[2], p.ink)
                rv.setTextViewText(ids[3], ev.optString("subtitle", ""))
                rv.setTextColor(ids[3], p.ink3)
                rv.setTextViewText(ids[4], ev.optString("time", ""))
                rv.setTextColor(ids[4], p.ink2)
            } else {
                rv.setViewVisibility(ids[0], View.GONE)
            }
        }

        val w = root.optJSONObject("workHours") ?: JSONObject()
        val today = w.optString("todayFormatted", "--:--")
        val target = w.optString("targetFormatted", "/ 8.2h")
        val flex = w.optString("flextime", "--")
        rv.setTextViewText(R.id.w6_foot_left, "Arbeitszeit: $today $target")
        rv.setTextColor(R.id.w6_foot_left, p.ink2)
        rv.setTextViewText(R.id.w6_foot_right, "Gleitzeit $flex")
        rv.setTextColor(R.id.w6_foot_right, if (w.optBoolean("flextimePositive", true)) p.pos else p.crit)
        return rv
    }

    fun buildL1(context: Context, root: JSONObject): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_l1_lock_inline)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 201))
        val lock = root.optJSONObject("lockScreen") ?: JSONObject()
        rv.setTextViewText(R.id.l1_text, lock.optString("inlineText", "Etwa Time bereit"))
        return rv
    }

    fun buildL2(context: Context, root: JSONObject): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_l2_lock_circular)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 202))

        val w = root.optJSONObject("workHours") ?: JSONObject()
        val c = root.optJSONObject("commute") ?: JSONObject()
        val g = root.optJSONObject("grades") ?: JSONObject()

        val workPct = w.optInt("progressPercent", 0)
        val trainMins = c.optInt("countdownMinutes", 0)
        val trainPct = if (c.optBoolean("hasData", false)) (100 - (trainMins.coerceIn(0, 60) * 100 / 60)) else 0
        val gradePct = g.optInt("progressPercent", 0)

        rv.setImageViewBitmap(
            R.id.l2_img_work,
            drawCircularGauge(
                value = w.optString("shortHours", "--"),
                label = "Zeit",
                percent = workPct,
                ringColor = 0xFF4CD980.toInt(),
            ),
        )
        rv.setImageViewBitmap(
            R.id.l2_img_train,
            drawCircularGauge(
                value = c.optString("countdownLabel", "--"),
                label = c.optString("countdownSub", "SBB"),
                percent = trainPct,
                ringColor = 0xFF7E78C9.toInt(),
            ),
        )
        rv.setImageViewBitmap(
            R.id.l2_img_grades,
            drawCircularGauge(
                value = g.optString("average", "--"),
                label = "Schnitt",
                percent = gradePct,
                ringColor = if (g.optBoolean("statusPositive", true)) 0xFFF2F2F2.toInt() else 0xFFF26B63.toInt(),
            ),
        )
        return rv
    }

    fun buildL3(context: Context, root: JSONObject): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_l3_lock_compact)
        rv.setOnClickPendingIntent(R.id.widget_root, tabIntent(context, "dashboard", 203))
        val c = root.optJSONObject("commute") ?: JSONObject()
        val r1 = c.optJSONObject("row1")
        val ev = root.optJSONObject("nextEvent") ?: JSONObject()

        if (r1 != null && c.optBoolean("hasData", false)) {
            val cancelled = r1.optBoolean("isCancelled", false)
            rv.setTextViewText(R.id.l3_tag, if (cancelled) "STÖRUNG" else r1.optString("line", "SBB"))
            rv.setTextColor(R.id.l3_tag, if (cancelled) 0xFFF26B63.toInt() else 0xFF7E78C9.toInt())
            rv.setTextViewText(R.id.l3_right, r1.optString("platform", ""))
            rv.setTextViewText(R.id.l3_title, "${r1.optString("departure", "--:--")} · ${c.optString("route", "")}")
            rv.setTextViewText(R.id.l3_subtitle, "${r1.optString("status", "")} · ${ev.optString("title", "")}")
        } else {
            rv.setTextViewText(R.id.l3_tag, ev.optString("kicker", "ETWA TIME"))
            rv.setTextColor(R.id.l3_tag, 0xFF7E78C9.toInt())
            rv.setTextViewText(R.id.l3_right, ev.optString("timeRange", ""))
            rv.setTextViewText(R.id.l3_title, ev.optString("title", "Keine Termine"))
            rv.setTextViewText(R.id.l3_subtitle, ev.optString("subtitle", "App öffnen für Sync"))
        }
        return rv
    }

    private fun drawCircularGauge(
        value: String,
        label: String,
        percent: Int,
        ringColor: Int,
    ): Bitmap {
        val size = 144
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val stroke = 10f
        val pad = stroke + 6f
        val rect = RectF(pad, pad, size - pad, size - pad)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            color = 0x24FFFFFF
        }
        canvas.drawOval(rect, trackPaint)

        val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = ringColor
        }
        val sweep = (percent.coerceIn(0, 100) / 100f) * 360f
        if (sweep > 0f) {
            canvas.drawArc(rect, -90f, sweep, false, arcPaint)
        }

        val safeValue = value.trim().ifEmpty { "--" }.let { if (it.length > 6) it.take(6) else it }
        val safeLabel = label.trim().ifEmpty { "·" }.let { if (it.length > 8) it.take(8) else it }

        val valuePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFFF2F2F2.toInt()
            textAlign = Paint.Align.CENTER
            textSize = 28f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(safeValue, size / 2f, size / 2f + 3f, valuePaint)

        val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFFA3A3A3.toInt()
            textAlign = Paint.Align.CENTER
            textSize = 18f
        }
        canvas.drawText(safeLabel, size / 2f, size / 2f + 26f, labelPaint)
        return bmp
    }
}
