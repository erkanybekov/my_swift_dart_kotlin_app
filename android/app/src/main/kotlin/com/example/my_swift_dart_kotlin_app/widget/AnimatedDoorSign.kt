// Remote Compose's writer API is still marked library-internal (RestrictTo LIBRARY_GROUP)
// in 1.0.0-alpha14: Google only lets Glance use it so far. Fine for a demo, not for production.
@file:SuppressLint("RestrictedApi")

package com.example.my_swift_dart_kotlin_app.widget

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.graphics.Bitmap
import android.os.Build
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import androidx.compose.remote.core.RemoteContext
import androidx.compose.remote.core.operations.utilities.AnimatedFloatExpression.MOD
import androidx.compose.remote.core.operations.utilities.AnimatedFloatExpression.MUL
import androidx.compose.remote.core.operations.utilities.AnimatedFloatExpression.SIN
import androidx.compose.remote.creation.CreationDisplayInfo
import androidx.compose.remote.creation.RemoteComposeContext
import androidx.compose.remote.creation.actions.HostAction
import androidx.compose.remote.creation.modifiers.RoundedRectShape
import androidx.compose.remote.creation.profile.RcPlatformProfiles
import kotlin.math.PI
import kotlin.math.ceil

/**
 * The animated door sign for Android 16+.
 *
 * Instead of a layout, the widget gets a Remote Compose document: a small program
 * of drawing operations that the launcher plays by itself, with no app process
 * running. Dart drew every pixel of the three layers; this only stacks them and
 * moves two of them with expressions of the clock.
 */
@RequiresApi(Build.VERSION_CODES.BAKLAVA)
object AnimatedDoorSign {
    private const val TAP_ID = 1

    /** How far the board sways either way, in degrees, and how long one sway takes. */
    private const val SWAY_DEGREES = 5f
    private const val SWAY_SECONDS = 3f

    /** How long the snow takes to fall one tile. */
    private const val SNOW_SECONDS = 12f

    /** The nail the board hangs on, in Dart's 300 x 300 design square. */
    private const val NAIL_X = 150f / 300f
    private const val NAIL_Y = 66f / 300f

    fun views(
        width: Int,
        height: Int,
        density: Float,
        cornerRadius: Float,
        scene: Bitmap,
        snow: Bitmap,
        board: Bitmap,
        title: String,
        tap: PendingIntent,
    ): RemoteViews {
        val doc = RemoteComposeContext(
            CreationDisplayInfo(width, height, density.toInt()),
            title,
            RcPlatformProfiles.WIDGETS_V7,
        ) {
            // Images go first in the document, then the layout that draws them.
            val sceneId = writer.addBitmap(scene)
            val snowId = writer.addBitmap(snow)
            val boardId = writer.addBitmap(board)
            val corners = RoundedRectShape(cornerRadius, cornerRadius, cornerRadius, cornerRadius)
            root {
                box(Modifier.fillMaxSize().clip(corners).onClick(HostAction(TAP_ID))) {
                    canvas(Modifier.fillMaxSize()) {
                        draw(width.toFloat(), height.toFloat(), sceneId, snowId, boardId, title)
                    }
                }
            }
        }
        val wire = doc.buffer.buffer
        val bytes = wire.buffer.copyOf(wire.size)
        return RemoteViews(RemoteViews.DrawInstructions.Builder(listOf(bytes)).build()).apply {
            setOnClickPendingIntent(TAP_ID, tap)
        }
    }

    private fun RemoteComposeContext.draw(
        w: Float,
        h: Float,
        sceneId: Int,
        snowId: Int,
        boardId: Int,
        title: String,
    ) = with(writer) {
        // Like the Dart painter: the board's square is the shorter side, centered.
        val side = minOf(w, h)
        val left = (w - side) / 2
        val top = (h - side) / 2
        // Seconds since the start of the hour, with fractions. Both loops below fit a
        // whole number of times into an hour, so they don't jump when it wraps.
        val t = RemoteContext.FLOAT_CONTINUOUS_SEC

        drawBitmap(sceneId, 0f, 0f, w, h, null)

        // Snow: a square tile repeated over the widget, sliding down one tile every
        // SNOW_SECONDS. Odd columns are shifted half a tile so the repeat is less obvious.
        val fall = floatExpression(t, side / SNOW_SECONDS, MUL, side, MOD)
        save()
        translate(0f, fall)
        for (col in 0 until ceil(w / side).toInt()) {
            val x = col * side
            val shift = if (col % 2 == 1) side / 2 else 0f
            for (row in -2..ceil(h / side).toInt()) {
                val y = row * side + shift
                drawBitmap(snowId, x, y, x + side, y + side, null)
            }
        }
        restore()

        // Board: sways around its nail, sin(t) * SWAY_DEGREES.
        val angle = floatExpression(t, (2 * PI / SWAY_SECONDS).toFloat(), MUL, SIN, SWAY_DEGREES, MUL)
        save()
        rotate(angle, left + side * NAIL_X, top + side * NAIL_Y)
        drawBitmap(boardId, left, top, left + side, top + side, title)
        restore()
    }
}
