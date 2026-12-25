package com.zhfahim.anchor.widget

import android.content.Context
import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import com.zhfahim.anchor.R

class QuickNoteWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = QuickNoteWidget()
}

class QuickNoteWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val label = context.getString(R.string.widget_new_note)
            SingleActionTile(
                icon = R.drawable.widget_icon_square_pen,
                label = label,
                action = WidgetLinks.newNote(context),
            )
        }
    }
}

class QuickPaperWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = QuickPaperWidget()
}

class QuickPaperWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val label = context.getString(R.string.widget_quick_paper_name)
            SingleActionTile(
                icon = R.drawable.widget_icon_pen_tool,
                label = label,
                action = WidgetLinks.newNote(context, start = "paper"),
            )
        }
    }
}

@Composable
private fun SingleActionTile(
    @DrawableRes icon: Int,
    label: String,
    action: Action,
) {
    Box(
        modifier = GlanceModifier.fillMaxSize().padding(4.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = GlanceModifier.fillMaxSize()
                .tinted(R.drawable.widget_circle, WidgetColors.inverse)
                .clickable(action)
                .semantics { contentDescription = label },
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, 26.dp, WidgetColors.onInverse)
        }
    }
}
