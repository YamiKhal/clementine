package com.clementine.family.clementine

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Home-screen widget: today's meals, shopping count, quick add / voice. */
class TodayWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) update(context, manager, id)
    }

    companion object {
        const val PREFS = "clementine_widget"
        const val EXTRA_ACTION = "clementine_action"

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidget::class.java))
            for (id in ids) update(context, manager, id)
        }

        private fun open(context: Context, action: String?, code: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (action != null) putExtra(EXTRA_ACTION, action)
            }
            return PendingIntent.getActivity(
                context, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        fun update(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("data", null)
            var title = "Today"
            var meals = "Open Clementine to get started"
            var shop = ""
            try {
                if (raw != null) {
                    val j = JSONObject(raw)
                    val labels = j.optJSONObject("labels")
                    title = labels?.optString("today", title) ?: title
                    val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                    val days = j.optJSONObject("days")
                    meals = days?.optString(today, "")?.takeIf { it.isNotEmpty() }
                        ?: (labels?.optString("nothing", "") ?: "")
                    val n = j.optInt("shop", 0)
                    shop = if (n > 0) "🛒 $n ${labels?.optString("shop", "") ?: ""}" else "🛒"
                    val rtl = j.optBoolean("rtl", false)
                    views.setInt(R.id.widget_root, "setLayoutDirection",
                        if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
                }
            } catch (_: Exception) {
            }
            views.setTextViewText(R.id.widget_title, "🍊 $title")
            views.setTextViewText(R.id.widget_meals, meals)
            views.setTextViewText(R.id.widget_shop, shop)
            views.setOnClickPendingIntent(R.id.widget_root, open(context, "today", 1))
            views.setOnClickPendingIntent(R.id.widget_shop, open(context, "shop", 2))
            views.setOnClickPendingIntent(R.id.widget_add, open(context, "pantry", 3))
            views.setOnClickPendingIntent(R.id.widget_voice, open(context, "voice", 4))
            manager.updateAppWidget(id, views)
        }
    }
}
