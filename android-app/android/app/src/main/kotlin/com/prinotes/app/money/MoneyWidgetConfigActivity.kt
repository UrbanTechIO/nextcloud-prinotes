package com.prinotes.app.money

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView
import android.view.View
import org.json.JSONObject

/** Chooses which Money block a widget shows, and whether its balance is hidden. */
class MoneyWidgetConfigActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return }

        val dp = resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(px(20), px(32), px(20), px(20))
            setBackgroundColor(0xFF0F172A.toInt())
        }
        fun label(text: String, big: Boolean) = TextView(this).apply {
            this.text = text
            setTextColor(if (big) Color.WHITE else 0xFF94A3B8.toInt())
            textSize = if (big) 18f else 13f
            setPadding(0, 0, 0, px(12))
        }
        root.addView(label("Choose a money block", true))

        val blocks = MoneyWidgetData.blocks(this)
        val old = MoneyWidgetData.config(this, widgetId)
        val group = RadioGroup(this)
        val ids = mutableListOf<Int>()
        for (b in blocks) {
            val button = RadioButton(this).apply {
                id = View.generateViewId()
                text = "${b.optString("name")}  (${b.optString("note")})"
                setTextColor(Color.WHITE)
                textSize = 15f
                setPadding(px(8), px(10), 0, px(10))
            }
            ids += button.id
            group.addView(button)
            if (old != null && old.optInt("noteId") == b.optInt("noteId") && old.optString("blockId") == b.optString("blockId")) {
                group.check(button.id)
            }
        }
        if (blocks.isNotEmpty() && group.checkedRadioButtonId == -1) group.check(ids.first())

        val hide = CheckBox(this).apply {
            text = "Hide the balance on the home screen"
            setTextColor(Color.WHITE)
            isChecked = old?.optBoolean("hide") == true
            setPadding(px(8), px(14), 0, px(14))
        }
        if (blocks.isEmpty()) {
            root.addView(label("No money block yet. Open PriNotes, add one to a note (+, then Money), then add this widget again. Blocks in locked or hidden notes are not listed.", false))
        } else {
            root.addView(ScrollView(this).apply { addView(group) }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))
            root.addView(hide)
        }
        root.addView(Button(this).apply {
            text = if (blocks.isEmpty()) "Close" else "Save"
            setOnClickListener {
                val chosen = ids.indexOf(group.checkedRadioButtonId)
                if (chosen >= 0) {
                    val b = blocks[chosen]
                    MoneyWidgetData.saveConfig(
                        this@MoneyWidgetConfigActivity, widgetId,
                        JSONObject().put("noteId", b.optInt("noteId")).put("blockId", b.optString("blockId")).put("hide", hide.isChecked),
                    )
                    MoneyWidget.refresh(this@MoneyWidgetConfigActivity, widgetId)
                    setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
                }
                finish()
            }
        })
        setContentView(root)
    }
}
