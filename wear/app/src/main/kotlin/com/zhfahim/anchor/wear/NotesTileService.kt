package com.zhfahim.anchor.wear

import android.content.Context
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material.Button
import androidx.wear.protolayout.material.ButtonColors
import androidx.wear.protolayout.material.ChipColors
import androidx.wear.protolayout.material.CompactChip
import androidx.wear.protolayout.material.Text
import androidx.wear.protolayout.material.Typography
import androidx.wear.protolayout.material.layouts.PrimaryLayout
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

private const val RESOURCES_VERSION = "1"
private const val ID_MIC = "ic_mic"
private const val ID_TEXT = "ic_text"

class NotesTileService : TileService() {

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> {
        val layout = buildLayout(this)
        val timeline = TimelineBuilders.Timeline.fromLayoutElement(layout)
        return Futures.immediateFuture(
            TileBuilders.Tile.Builder()
                .setResourcesVersion(RESOURCES_VERSION)
                .setTileTimeline(timeline)
                .build()
        )
    }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> {
        return Futures.immediateFuture(
            ResourceBuilders.Resources.Builder()
                .setVersion(RESOURCES_VERSION)
                .addIdToImageMapping(
                    ID_MIC,
                    ResourceBuilders.ImageResource.Builder()
                        .setAndroidResourceByResId(
                            ResourceBuilders.AndroidImageResourceByResId.Builder()
                                .setResourceId(R.drawable.ic_mic)
                                .build()
                        )
                        .build()
                )
                .addIdToImageMapping(
                    ID_TEXT,
                    ResourceBuilders.ImageResource.Builder()
                        .setAndroidResourceByResId(
                            ResourceBuilders.AndroidImageResourceByResId.Builder()
                                .setResourceId(R.drawable.ic_text)
                                .build()
                        )
                        .build()
                )
                .build()
        )
    }

    private fun launchClickable(action: String?): ModifiersBuilders.Clickable {
        val activity = ActionBuilders.AndroidActivity.Builder()
            .setPackageName(packageName)
            .setClassName(MainActivity::class.java.name)
            .apply {
                if (action != null) {
                    addKeyToExtraMapping(
                        MainActivity.EXTRA_ACTION,
                        ActionBuilders.AndroidStringExtra.Builder()
                            .setValue(action)
                            .build()
                    )
                }
            }
            .build()

        return ModifiersBuilders.Clickable.Builder()
            .setId(action ?: "view")
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(activity)
                    .build()
            )
            .build()
    }

    private fun buildLayout(context: Context): LayoutElementBuilders.LayoutElement {
        val row = LayoutElementBuilders.Row.Builder()
            .addContent(
                Button.Builder(context, launchClickable(MainActivity.ACTION_RECORD))
                    .setIconContent(ID_MIC)
                    .setContentDescription("Record voice note")
                    .setButtonColors(ButtonColors(argb(0xFF1565C0.toInt()), argb(0xFFFFFFFF.toInt())))
                    .build()
            )
            .addContent(
                LayoutElementBuilders.Spacer.Builder().setWidth(dp(12f)).build()
            )
            .addContent(
                Button.Builder(context, launchClickable(MainActivity.ACTION_DICTATE))
                    .setIconContent(ID_TEXT)
                    .setContentDescription("Dictate text note")
                    .setButtonColors(ButtonColors(argb(0xFF2E7D32.toInt()), argb(0xFFFFFFFF.toInt())))
                    .build()
            )
            .build()

        return PrimaryLayout.Builder(requestDeviceParams())
            .setPrimaryLabelTextContent(
                Text.Builder(context, "4Notes")
                    .setTypography(Typography.TYPOGRAPHY_CAPTION1)
                    .setColor(argb(0xFFCCCCCC.toInt()))
                    .build()
            )
            .setContent(row)
            .setPrimaryChipContent(
                CompactChip.Builder(context, "View Notes", launchClickable(null), requestDeviceParams())
                    .setChipColors(ChipColors(argb(0xFF2C2C2E.toInt()), argb(0xFFFFFFFF.toInt())))
                    .build()
            )
            .build()
    }

    private fun requestDeviceParams() =
        androidx.wear.protolayout.DeviceParametersBuilders.DeviceParameters.Builder()
            .setScreenWidthDp(200)
            .setScreenHeightDp(200)
            .build()
}
