package ch.bbcag.bbc_student

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

abstract class BaseEtwaWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        EtwaWidgetStore.updateAll(context)
    }
}

class EtwaNextLessonWidgetProvider : BaseEtwaWidgetProvider()
class EtwaSbbCommuteWidgetProvider : BaseEtwaWidgetProvider()
class EtwaWorkHoursWidgetProvider : BaseEtwaWidgetProvider()
class EtwaGradesWidgetProvider : BaseEtwaWidgetProvider()
class EtwaDailyMixWidgetProvider : BaseEtwaWidgetProvider()
class EtwaFullAgendaWidgetProvider : BaseEtwaWidgetProvider()
class EtwaLockInlineWidgetProvider : BaseEtwaWidgetProvider()
class EtwaLockCircularWidgetProvider : BaseEtwaWidgetProvider()
class EtwaLockCompactWidgetProvider : BaseEtwaWidgetProvider()

class EtwaWidgetBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED || action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            EtwaWidgetStore.updateAll(context)
        }
    }
}
