package com.prinotes.app.money

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import com.prinotes.app.MainActivity
import com.prinotes.app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray
import org.json.JSONObject

/**
 * The Money widget's data. Flutter writes `money_blocks` (name, balance, which note); each placed widget keeps
 * which block it shows and whether the balance is hidden. The native side never touches the database.
 */
object MoneyWidgetData {
    private fun prefs(c: Context): SharedPreferences = c.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)

    fun blocks(c: Context): List<JSONObject> {
        val a = try { JSONArray(prefs(c).getString("money_blocks", "[]")) } catch (e: Exception) { JSONArray() }
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }
    }

    fun config(c: Context, widgetId: Int): JSONObject? =
        try { prefs(c).getString("money_widget_$widgetId", null)?.let { JSONObject(it) } } catch (e: Exception) { null }

    fun saveConfig(c: Context, widgetId: Int, config: JSONObject) {
        prefs(c).edit().putString("money_widget_$widgetId", config.toString()).apply()
    }

    fun deleteConfig(c: Context, widgetId: Int) {
        prefs(c).edit().remove("money_widget_$widgetId").apply()
    }
}

/** A one-row widget: block name and balance, a mic and a plus. */
class MoneyWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        for (id in ids) MoneyWidgetData.deleteConfig(context, id)
    }

    companion object {
        fun refresh(context: Context, widgetId: Int) {
            AppWidgetManager.getInstance(context).updateAppWidget(widgetId, build(context, widgetId))
        }

        private fun build(context: Context, id: Int): RemoteViews {
            val rv = RemoteViews(context.packageName, R.layout.money_widget)
            val config = MoneyWidgetData.config(context, id)
            val block = config?.let { cfg ->
                MoneyWidgetData.blocks(context).firstOrNull {
                    it.optInt("noteId") == cfg.optInt("noteId") && it.optString("blockId") == cfg.optString("blockId")
                }
            }
            if (block == null) {
                rv.setTextViewText(R.id.money_name, "Money")
                rv.setTextViewText(R.id.money_balance, "Tap to choose")
                rv.setTextColor(R.id.money_balance, 0xFF94A3B8.toInt())
                val choose = android.app.PendingIntent.getActivity(
                    context, id,
                    Intent(context, MoneyWidgetConfigActivity::class.java)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                        .setData(Uri.parse("money://choose?widget=$id")),
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
                )
                for (view in listOf(R.id.money_text, R.id.money_mic, R.id.money_add)) rv.setOnClickPendingIntent(view, choose)
                return rv
            }
            val hidden = config.optBoolean("hide")
            rv.setTextViewText(R.id.money_name, block.optString("name"))
            rv.setTextViewText(R.id.money_balance, if (hidden) "••••" else block.optString("balance"))
            rv.setTextColor(
                R.id.money_balance,
                if (!hidden && block.optBoolean("negative")) 0xFFF87171.toInt() else 0xFFF8FAFC.toInt(),
            )
            fun link(kind: String) = HomeWidgetLaunchIntent.getActivity(
                context, MainActivity::class.java,
                Uri.parse("money://$kind?note=${block.optInt("noteId")}&block=${block.optString("blockId")}"),
            )
            rv.setOnClickPendingIntent(R.id.money_text, link("open"))
            // The mic and + open a small window over the home screen, without opening PriNotes itself.
            fun window(kind: String, offset: Int) = android.app.PendingIntent.getActivity(
                context, id * 10 + offset,
                Intent(context, MoneyOverlayActivity::class.java)
                    .setData(Uri.parse("money-window://$kind/$id"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                    .putExtra("kind", kind)
                    .putExtra("note", block.optInt("noteId"))
                    .putExtra("block", block.optString("blockId")),
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
            )
            rv.setOnClickPendingIntent(R.id.money_mic, window("speak", 1))
            rv.setOnClickPendingIntent(R.id.money_add, window("add", 2))
            return rv
        }
    }
}
