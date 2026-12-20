package com.example.lingo_ai

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import java.util.Calendar

class LingoHomeWidgetProvider : AppWidgetProvider() {
    companion object {
        const val PREFS_NAME = "lingo_home_widget"
        const val KEY_STREAK = "streak_days"
        const val KEY_TODAY_XP = "today_xp"
        const val KEY_CHARACTER = "character_code"
        const val KEY_WORD = "word_en"
        const val KEY_MEANING = "word_vi"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, LingoHomeWidgetProvider::class.java)
            )
            if (ids.isEmpty()) return
            for (id in ids) {
                updateSingleWidget(context, manager, id)
            }
        }

        private fun updateSingleWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val streak = prefs.getInt(KEY_STREAK, 0)
            val todayXp = prefs.getInt(KEY_TODAY_XP, 0)
            val charCode = prefs.getString(KEY_CHARACTER, "bunny_gentle") ?: "bunny_gentle"
            val word = prefs.getString(KEY_WORD, "morning") ?: "morning"
            val meaning = prefs.getString(KEY_MEANING, "buổi sáng") ?: "buổi sáng"
            val isRex = charCode == "fox_strict"

            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            val eveningWarning = hour >= 20 && todayXp < 10

            val badgeText = when {
                eveningWarning && isRex -> "LINGO AI · Rex đang lườm 👀"
                eveningWarning -> "LINGO AI · Milo nhắc nhẹ 🐰"
                isRex -> "LINGO AI · Rex"
                else -> "LINGO AI · Milo"
            }

            val statusText = when {
                todayXp >= 10 -> "Đã giữ chuỗi hôm nay ($todayXp XP) ✓"
                eveningWarning && isRex -> "Chuỗi $streak ngày sắp bay màu rồi đấy. Vào học 5 phút đi!"
                eveningWarning -> "Sắp hết ngày rồi, vào ôn 5 phút giữ chuỗi cùng Milo nhé!"
                else -> "Cần thêm ${10 - todayXp} XP hôm nay để giữ chuỗi 🔥"
            }

            val views = RemoteViews(context.packageName, R.layout.lingo_home_widget)
            views.setTextViewText(R.id.widget_character_badge, badgeText)
            views.setTextViewText(R.id.widget_streak_text, "🔥 $streak ngày")
            views.setTextViewText(R.id.widget_word_text, word)
            views.setTextViewText(R.id.widget_meaning_text, meaning)
            views.setTextViewText(R.id.widget_status_text, statusText)
            views.setTextColor(
                R.id.widget_status_text,
                when {
                    todayXp >= 10 -> Color.parseColor("#10B981")
                    eveningWarning -> Color.parseColor("#F59E0B")
                    else -> Color.parseColor("#CBD5E1")
                }
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pending = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.lingo_widget_root, pending)
            manager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateAllWidgets(context)
    }
}
