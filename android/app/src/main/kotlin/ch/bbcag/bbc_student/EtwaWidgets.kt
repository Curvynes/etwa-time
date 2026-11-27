package ch.bbcag.bbc_student

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle

abstract class BaseEtwaWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        EtwaWidgetStore.updateProvider(context, appWidgetManager, this::class.java, appWidgetIds)
        EtwaWidgetStore.syncLiveCard(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        EtwaWidgetStore.updateProvider(
            context,
            appWidgetManager,
            this::class.java,
            intArrayOf(appWidgetId),
        )
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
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
