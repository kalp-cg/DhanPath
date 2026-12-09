package com.dhanpath.tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/**
 * Shared Khadi-styled Home Screen AppWidget updater reading synced JSON
 * payloads from FlutterSharedPreferences and honoring privacy amount masking.
 */
object DhanPathWidgetUpdater {
    private const val PREFS_NAME = "FlutterSharedPreferences"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun isAmountsHidden(context: Context): Boolean =
        prefs(context).getBoolean("flutter.privacy_hide_amounts", false)

    private fun openAppIntent(context: Context, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun quickAddIntent(context: Context, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = MainActivity.ACTION_ADD_TRANSACTION
            data = Uri.parse("dhanpath://add")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun awaazIntent(context: Context, reqCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = MainActivity.ACTION_SPEAK_EXPENSE
            putExtra("trigger_voice_ai", true)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun maskDigits(text: String, hide: Boolean): String {
        if (!hide) return text
        return text.replace(Regex("₹[0-9,.]+"), "₹••••")
    }

    fun updateQuickAdd(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_add)
            views.setOnClickPendingIntent(R.id.widget_btn_add, quickAddIntent(context, 910))
            views.setOnClickPendingIntent(R.id.widget_btn_speak, awaazIntent(context, 911))
            views.setOnClickPendingIntent(R.id.widget_quick_add_root, quickAddIntent(context, 912))
            mgr.updateAppWidget(id, views)
        }
    }

    fun updateBudget(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val hide = isAmountsHidden(context)
        val raw = prefs(context).getString("flutter.widget_budget_payload", null)
        var title = "CYCLE BUDGET · SAFE-TO-SPEND"
        var headline = "₹0"
        var pct = 0
        var subtitle = "Open DhanPath to set cycle budget"

        if (!raw.isNullOrEmpty()) {
            try {
                val json = JSONObject(raw)
                title = json.optString("title", title)
                headline = json.optString("headline", headline)
                pct = json.optInt("progress", 0).coerceIn(0, 100)
                subtitle = json.optString("subtitle", subtitle)
            } catch (_: Exception) {}
        }

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_budget)
            views.setTextViewText(R.id.widget_budget_title, title)
            views.setTextViewText(
                R.id.widget_budget_amount,
                if (hide) "₹••••" else headline,
            )
            views.setProgressBar(R.id.widget_budget_bar, 100, pct, false)
            views.setTextViewText(
                R.id.widget_budget_sub,
                maskDigits(subtitle, hide),
            )
            views.setOnClickPendingIntent(R.id.widget_budget_root, openAppIntent(context, 920))
            mgr.updateAppWidget(id, views)
        }
    }

    fun updateUpcomingBills(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val hide = isAmountsHidden(context)
        val raw = prefs(context).getString("flutter.widget_bills_payload", null)
        val lines = mutableListOf<String>()
        var dueCount = 0

        if (!raw.isNullOrEmpty()) {
            try {
                val json = JSONObject(raw)
                dueCount = json.optInt("count", 0)
                val arr = json.optJSONArray("lines") ?: JSONArray()
                for (i in 0 until arr.length().coerceAtMost(3)) {
                    lines.add(maskDigits(arr.optString(i), hide))
                }
            } catch (_: Exception) {}
        }

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_upcoming_bills)
            views.setTextViewText(R.id.widget_bills_count, "$dueCount DUE")
            applyThreeLines(
                views,
                R.id.widget_bills_line1,
                R.id.widget_bills_line2,
                R.id.widget_bills_line3,
                lines,
                "No upcoming bills due",
            )
            views.setOnClickPendingIntent(R.id.widget_bills_root, openAppIntent(context, 930))
            mgr.updateAppWidget(id, views)
        }
    }

    fun updateRecentTxns(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        val hide = isAmountsHidden(context)
        val raw = prefs(context).getString("flutter.widget_recent_payload", null)
        val lines = mutableListOf<String>()

        if (!raw.isNullOrEmpty()) {
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length().coerceAtMost(3)) {
                    lines.add(maskDigits(arr.optString(i), hide))
                }
            } catch (_: Exception) {}
        }

        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_recent_txns)
            applyThreeLines(
                views,
                R.id.widget_recent_line1,
                R.id.widget_recent_line2,
                R.id.widget_recent_line3,
                lines,
                "Tap + to log an expense",
            )
            views.setOnClickPendingIntent(R.id.widget_recent_add, quickAddIntent(context, 940))
            views.setOnClickPendingIntent(R.id.widget_recent_root, openAppIntent(context, 941))
            mgr.updateAppWidget(id, views)
        }
    }

    private fun applyThreeLines(
        views: RemoteViews,
        id1: Int,
        id2: Int,
        id3: Int,
        lines: List<String>,
        emptyText: String,
    ) {
        if (lines.isEmpty()) {
            views.setTextViewText(id1, emptyText)
            views.setViewVisibility(id1, View.VISIBLE)
            views.setViewVisibility(id2, View.GONE)
            views.setViewVisibility(id3, View.GONE)
            return
        }
        views.setTextViewText(id1, lines[0])
        views.setViewVisibility(id1, View.VISIBLE)

        if (lines.size > 1) {
            views.setTextViewText(id2, lines[1])
            views.setViewVisibility(id2, View.VISIBLE)
        } else {
            views.setViewVisibility(id2, View.GONE)
        }

        if (lines.size > 2) {
            views.setTextViewText(id3, lines[2])
            views.setViewVisibility(id3, View.VISIBLE)
        } else {
            views.setViewVisibility(id3, View.GONE)
        }
    }

    fun updateAll(context: Context) {
        val mgr = AppWidgetManager.getInstance(context) ?: return
        val qIds = mgr.getAppWidgetIds(ComponentName(context, QuickAddWidgetProvider::class.java))
        if (qIds.isNotEmpty()) updateQuickAdd(context, mgr, qIds)

        val bIds = mgr.getAppWidgetIds(ComponentName(context, BudgetWidgetProvider::class.java))
        if (bIds.isNotEmpty()) updateBudget(context, mgr, bIds)

        val uIds = mgr.getAppWidgetIds(ComponentName(context, UpcomingBillsWidgetProvider::class.java))
        if (uIds.isNotEmpty()) updateUpcomingBills(context, mgr, uIds)

        val rIds = mgr.getAppWidgetIds(ComponentName(context, RecentTransactionsWidgetProvider::class.java))
        if (rIds.isNotEmpty()) updateRecentTxns(context, mgr, rIds)
    }
}

class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        DhanPathWidgetUpdater.updateQuickAdd(context, mgr, ids)
    }
}

class BudgetWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        DhanPathWidgetUpdater.updateBudget(context, mgr, ids)
    }
}

class UpcomingBillsWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        DhanPathWidgetUpdater.updateUpcomingBills(context, mgr, ids)
    }
}

class RecentTransactionsWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        DhanPathWidgetUpdater.updateRecentTxns(context, mgr, ids)
    }
}
