package com.hiroki.calendar

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class TaskWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.task_widget).apply {
                setTextViewText(R.id.w_label, widgetData.getString("w_label", "DO THIS FIRST") ?: "")
                setTextViewText(R.id.w_title, widgetData.getString("w_title", "All clear") ?: "")

                val dueAt = widgetData.getString("w_due_at", "")?.toLongOrNull()
                setTextViewText(R.id.w_due, if (dueAt == null) "" else dueText(dueAt))

                val count = widgetData.getString("w_count", "0") ?: "0"
                val hint = widgetData.getString("w_hint", "") ?: ""
                setTextViewText(R.id.w_hint, if (hint.isNotEmpty()) hint else "$count open")

                val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                if (launch != null) {
                    val pi = PendingIntent.getActivity(
                        context, 0, launch,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    setOnClickPendingIntent(R.id.w_root, pi)
                }
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun dueText(dueMs: Long): String {
        val diff = dueMs - System.currentTimeMillis()
        val mins = Math.abs(diff) / 60000
        val span = when {
            mins < 60 -> "${mins}m"
            mins < 1440 -> "${mins / 60}h ${mins % 60}m"
            else -> "${mins / 1440}d ${(mins % 1440) / 60}h"
        }
        return if (diff < 0) "Overdue $span" else "in $span"
    }
}
