package com.example.my_swift_dart_kotlin_app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.example.my_swift_dart_kotlin_app.MainActivity
import com.example.my_swift_dart_kotlin_app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONException
import org.json.JSONObject

/**
 * The sign the app last hung on the home screen. [images] maps a shape
 * ("square", "wide", "tall") to the storage key of its PNG.
 */
data class DoorSignState(val signId: String, val title: String, val images: Map<String, String>) {
    companion object {
        // Mirrors DoorSignWidgetContract in Dart; change both sides together.
        private const val STATE_KEY = "door_sign_state"
        private const val SCHEMA_VERSION = 1

        /** `null` until the app writes a sign, or when the data has an unknown version. */
        fun read(widgetData: SharedPreferences): DoorSignState? {
            val raw = widgetData.getString(STATE_KEY, null) ?: return null
            return try {
                val json = JSONObject(raw)
                if (json.optInt("version") != SCHEMA_VERSION) return null
                val sign = json.getJSONObject("sign")
                val images = sign.getJSONObject("images").let { o -> o.keys().asSequence().associateWith(o::getString) }
                DoorSignState(sign.getString("id"), sign.getString("title"), images)
            } catch (e: JSONException) {
                null
            }
        }
    }
}

/**
 * Shows the PNG the Flutter app rendered. It never computes anything itself:
 * the app writes new data and calls `HomeWidget.updateWidget`, which lands here.
 */
class DoorSignWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val sign = DoorSignState.read(widgetData)

        appWidgetIds.forEach { appWidgetId ->
            val size = WidgetSize.of(context, appWidgetManager.getAppWidgetOptions(appWidgetId))
            // home_widget stores the absolute path of the PNG under its key.
            val image = sign?.images?.get(size.shape)
                ?.let { widgetData.getString(it, null) }
                ?.let { decode(it, size.maxPixels) }
            val views = RemoteViews(context.packageName, R.layout.door_sign_widget).apply {
                if (sign != null && image != null) {
                    setImageViewBitmap(R.id.door_sign_image, image)
                    setContentDescription(R.id.door_sign_image, sign.title)
                    setViewVisibility(R.id.door_sign_image, View.VISIBLE)
                    setViewVisibility(R.id.door_sign_empty, View.GONE)
                } else {
                    setViewVisibility(R.id.door_sign_image, View.GONE)
                    setViewVisibility(R.id.door_sign_empty, View.VISIBLE)
                }
                setOnClickPendingIntent(android.R.id.background, tapIntent(context, appWidgetId, sign?.signId))
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    // The user resized the widget: redraw it with the picture for its new shape.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }

    /**
     * Decodes the PNG at no more than twice the widget's size. RemoteViews refuse
     * bitmaps over a memory limit tied to the screen size, and a 1800 px picture
     * in a small widget wastes most of it.
     */
    private fun decode(path: String, maxPixels: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxPixels) sample *= 2
        return BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    private fun tapIntent(context: Context, appWidgetId: Int, signId: String?): PendingIntent {
        val uri = Uri.parse("doorsign://sign").buildUpon().apply {
            if (signId != null) appendQueryParameter("id", signId)
        }.build()
        // The home_widget action makes the tap arrive in HomeWidget.widgetClicked in Dart.
        val intent = Intent(context, MainActivity::class.java)
            .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
            .setData(uri)
        // One request code per widget. Android matches PendingIntents by request code and
        // intent, ignoring extras, so with a shared code FLAG_UPDATE_CURRENT would hand
        // every widget the intent of the widget drawn last.
        return PendingIntent.getActivity(
            context,
            appWidgetId,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}

/** The widget's current size: which picture fits it, and its longer side in pixels. */
private data class WidgetSize(val shape: String, val maxPixels: Int) {
    companion object {
        fun of(context: Context, options: Bundle): WidgetSize {
            // In portrait the widget is min width wide and max height tall.
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            // Options are 0 until the launcher reports a size.
            if (width == 0 || height == 0) return WidgetSize("square", Int.MAX_VALUE)
            val shape = when {
                width >= height * 1.5 -> "wide"
                height >= width * 1.5 -> "tall"
                else -> "square"
            }
            val density = context.resources.displayMetrics.density
            return WidgetSize(shape, (maxOf(width, height) * density).toInt())
        }
    }
}
