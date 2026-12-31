package app.praymate.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.format.DateFormat
import app.praymate.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.atan2
import kotlin.math.min
import kotlin.math.sqrt

enum class WidgetSize(val width: Float, val height: Float, val ground: Float, val artHalf: Float, val artAbove: Float) {
    SMALL(160f, 190f, 174f, 126f, 200f),
    WIDE(340f, 190f, 129f, 304f, 186f),
}

/**
 * Draws a widget as one picture. RemoteViews cannot place the time and the
 * prayer arc between the sky and the Kaaba, or use bundled fonts everywhere.
 *
 * Everything is laid out on [WidgetSize]'s dp grid, scaled to fit, centred, and
 * held to the bottom edge, so a taller widget only gains sky.
 */
class PrayerWidgetArt(private val context: Context) {
    private class Look(val small: Int, val wide: Int, val front: Int,
                       val ground: Int, val text: Int, val secondary: Int, val prayed: Int, val missed: Int)

    private val looks = mapOf(
        Sky.DAWN to Look(R.drawable.widget_small_dawn, R.drawable.widget_wide_dawn, R.drawable.widget_wide_dawn_front,
            0xFFCFA5A1.toInt(), 0xFF25222F.toInt(), 0xFF4A3F50.toInt(), 0xFF17553A.toInt(), 0xFF7B1520.toInt()),
        Sky.DAY to Look(R.drawable.widget_small_day, R.drawable.widget_wide_day, R.drawable.widget_wide_day_front,
            0xFFEDC589.toInt(), 0xFF262A3D.toInt(), 0xFF524A52.toInt(), 0xFF17553A.toInt(), 0xFF7B1520.toInt()),
        Sky.EVENING to Look(R.drawable.widget_small_evening, R.drawable.widget_wide_evening, R.drawable.widget_wide_evening_front,
            0xFFDA9766.toInt(), 0xFF221E29.toInt(), 0xFF3F2F33.toInt(), 0xFF17553A.toInt(), 0xFF7B1520.toInt()),
        Sky.NIGHT to Look(R.drawable.widget_small_night, R.drawable.widget_wide_night, R.drawable.widget_wide_night_front,
            0xFF375773.toInt(), CREAM, 0xFFD6D0DC.toInt(), 0xFF7ED9A4.toInt(), 0xFFFFB0A8.toInt()),
    )
    private val regular by lazy { font("Outfit-Regular") }
    private val medium by lazy { font("Outfit-Medium") }
    private val semiBold by lazy { font("Outfit-SemiBold") }
    private val digits by lazy { font("ElMessiri-Digits") }

    // FlutterLoader resolves this path only once Flutter has started, and a
    // widget is often drawn in a process that never starts it.
    private fun font(name: String): Typeface =
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$name.ttf")

    fun draw(state: WidgetState, size: WidgetSize, widthPx: Int, heightPx: Int, cornerPx: Float): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val scale = min(widthPx / size.width, heightPx / size.height)
        // The visible area on the grid. Negative edges are the space around it.
        val view = RectF(-(widthPx / scale - size.width) / 2, size.height - heightPx / scale,
            (widthPx / scale + size.width) / 2, size.height)
        canvas.save()
        canvas.scale(scale, scale)
        canvas.translate(-view.left, -view.top)
        when (state) {
            is WidgetState.NoTimes -> drawMessage(canvas, state, size, view)
            is WidgetState.Times -> if (size == WidgetSize.WIDE) drawWide(canvas, state, view) else drawSmall(canvas, state, view)
        }
        canvas.restore()
        roundCorners(canvas, widthPx, heightPx, cornerPx)
        return bitmap
    }

    private fun drawSmall(canvas: Canvas, state: WidgetState.Times, view: RectF) {
        val look = looks.getValue(state.sky)
        canvas.drawColor(look.ground)
        drawArt(canvas, look.small, WidgetSize.SMALL, view)
        shade(canvas, view, 118f, .45f, 0x1F)
        text(canvas, state.next.name, 80f, 36.5f, 19f, medium, CREAM)
        drawTime(canvas, state.next.time, 80f, 93f, 60f, 150f)
    }

    private fun drawWide(canvas: Canvas, state: WidgetState.Times, view: RectF) {
        val look = looks.getValue(state.sky)
        canvas.drawColor(look.ground)
        drawArt(canvas, look.wide, WidgetSize.WIDE, view)
        shade(canvas, view, 96f, .5f, 0x26)
        drawArc(canvas, state)
        drawTime(canvas, state.next.time, 170f, 86f, 65f, 180f)
        drawArt(canvas, look.front, WidgetSize.WIDE, view)
        // The artwork's rocks fade into plain ground above the prayer row.
        val clear = look.ground and 0x00FFFFFF
        canvas.drawRect(view.left, 127f, view.right, view.bottom, Paint().apply {
            shader = LinearGradient(0f, 127f, 0f, 134f, clear, look.ground, Shader.TileMode.CLAMP)
        })
        state.today.forEachIndexed { index, prayer ->
            val x = COLUMNS[index]
            val isNext = index == state.nextIndex
            text(canvas, prayer.name, x, 147f, 13f, if (isNext) semiBold else regular, if (isNext) look.text else look.secondary, 62f)
            text(canvas, prayer.time?.let(::clock) ?: "--", x, 163f, 14f, if (isNext) semiBold else medium, look.text, 62f)
            prayer.mark?.let { drawMark(canvas, it, x, 176f, look) }
        }
    }

    /** A circle through five points, each above its prayer's column. */
    private fun drawArc(canvas: Canvas, state: WidgetState.Times) {
        val next = state.nextIndex
        val x = COLUMNS[next]
        val y = arcY(x)
        val oval = RectF(ARC_X - ARC_RADIUS, ARC_Y - ARC_RADIUS, ARC_X + ARC_RADIUS, ARC_Y + ARC_RADIUS)
        fun angle(at: Float) = Math.toDegrees(atan2((arcY(at) - ARC_Y).toDouble(), (at - ARC_X).toDouble())).toFloat() + 360
        val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 2f; color = CREAM }
        // Both ends stay behind the mountains.
        val start = angle(ARC_X - 149f)
        val end = angle(ARC_X + 149f)
        canvas.drawArc(oval, start, end - start, false, line.apply { alpha = 0x61 })
        if (next > 0) canvas.drawArc(oval, start, angle(x) - start, false, line.apply { alpha = 0xF2 })
        val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = CREAM }
        COLUMNS.forEachIndexed { index, column ->
            if (index != next) canvas.drawCircle(column, arcY(column), 3.5f, dot.apply { alpha = if (index < next) 0xFF else 0xB3 })
        }
        canvas.drawCircle(x, y, 20f, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(x, y, 20f, 0xBFFFE0A0.toInt(), 0x00FFD27F, Shader.TileMode.CLAMP)
        })
        if (state.sky == Sky.NIGHT) drawMoon(canvas, x, y)
        else canvas.drawCircle(x, y, 7.5f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFE3A6.toInt() })
    }

    private fun drawMoon(canvas: Canvas, x: Float, y: Float) {
        // Covers the line, so the crescent's dark side is not crossed by it.
        canvas.drawCircle(x, y, 9f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF10294A.toInt() })
        val moon = Path().apply { addCircle(x, y, 8.5f, Path.Direction.CW) }
        moon.op(Path().apply { addCircle(x + 5f, y - 3.5f, 7.5f, Path.Direction.CW) }, Path.Op.DIFFERENCE)
        canvas.drawPath(moon, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFBE9BF.toInt() })
    }

    private fun arcY(x: Float) = ARC_Y - sqrt(ARC_RADIUS * ARC_RADIUS - (x - ARC_X) * (x - ARC_X))

    /** Shapes differ as well as colours, so the marks do not rely on colour. */
    private fun drawMark(canvas: Canvas, mark: Mark, x: Float, y: Float, look: Look) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = 1.8f
            strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
        }
        when (mark) {
            Mark.PRAYED -> canvas.drawPath(Path().apply {
                moveTo(x - 4f, y + .4f); lineTo(x - 1.3f, y + 3f); lineTo(x + 4f, y - 3f)
            }, paint.apply { this.color = look.prayed })
            Mark.MISSED -> paint.apply { this.color = look.missed }.let {
                canvas.drawLine(x - 3f, y - 3f, x + 3f, y + 3f, it)
                canvas.drawLine(x + 3f, y - 3f, x - 3f, y + 3f, it)
            }
            Mark.UNANSWERED -> canvas.drawCircle(x, y, 3.4f, paint.apply { this.color = look.secondary })
            Mark.UPCOMING -> canvas.drawCircle(x, y, 1.7f, paint.apply {
                style = Paint.Style.FILL; this.color = look.secondary; alpha = 0x80
            })
        }
    }

    private fun drawTime(canvas: Canvas, time: Long, x: Float, baseline: Float, size: Float, maxWidth: Float) =
        text(canvas, clock(time), x, baseline, size, digits, CREAM, maxWidth) {
            letterSpacing = -.01f
            setShadowLayer(10f, 0f, 1f, 0x2E0B142B)
        }

    private fun text(canvas: Canvas, value: String, x: Float, baseline: Float, size: Float, font: Typeface, color: Int,
                     maxWidth: Float = Float.MAX_VALUE, style: Paint.() -> Unit = {}) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = font; textSize = size; this.color = color
            textAlign = Paint.Align.CENTER; fontFeatureSettings = "tnum"
            style()
        }
        val width = paint.measureText(value)
        if (width > maxWidth) paint.textSize = size * maxWidth / width
        canvas.drawText(value, x, baseline, paint)
    }

    private fun drawMessage(canvas: Canvas, state: WidgetState.NoTimes, size: WidgetSize, view: RectF) {
        canvas.drawColor(0xFF353B56.toInt())
        val x = size.width / 2
        canvas.translate(0f, view.top / 2)
        val width = size.width - 24f
        text(canvas, context.getString(if (state.expired) R.string.prayer_widget_out_of_date else R.string.prayer_widget_no_times), x, 78f, 18f, semiBold, CREAM, width)
        val lines = context.getString(if (state.expired) R.string.prayer_widget_expired else R.string.prayer_widget_no_location).split('\n')
        lines.forEachIndexed { index, line -> text(canvas, line, x, 108f + index * 18f, 14f, regular, 0xFFCFC8D6.toInt(), width) }
    }

    /** A soft dark wash that keeps the time readable on a bright sky. */
    private fun shade(canvas: Canvas, view: RectF, bottom: Float, middle: Float, middleAlpha: Int) {
        val dark = 0x0B142B
        canvas.drawRect(view.left, view.top, view.right, bottom, Paint().apply {
            shader = LinearGradient(0f, view.top, 0f, bottom,
                intArrayOf(dark or (0x59 shl 24), dark or (middleAlpha shl 24), dark),
                floatArrayOf(0f, middle, 1f), Shader.TileMode.CLAMP)
        })
    }

    /** Places artwork by its centre and ground line. The sky's top row continues upward. */
    private fun drawArt(canvas: Canvas, id: Int, size: WidgetSize, view: RectF) {
        val picture = BitmapFactory.decodeResource(context.resources, id, BitmapFactory.Options().apply { inScaled = false })
            ?: error("Could not read the widget artwork")
        val left = size.width / 2 - size.artHalf
        val top = size.ground - size.artAbove
        val bottom = top + picture.height / ART_PX_PER_DP
        val paint = Paint(Paint.FILTER_BITMAP_FLAG).apply {
            shader = BitmapShader(picture, Shader.TileMode.MIRROR, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(Matrix().apply { setScale(1 / ART_PX_PER_DP, 1 / ART_PX_PER_DP); postTranslate(left, top) })
            }
        }
        canvas.drawRect(view.left, view.top, view.right, min(bottom, view.bottom), paint)
        picture.recycle()
    }

    private fun roundCorners(canvas: Canvas, width: Int, height: Int, radius: Float) {
        if (radius <= 0) return
        val mask = Path().apply {
            fillType = Path.FillType.INVERSE_WINDING
            addRoundRect(RectF(0f, 0f, width.toFloat(), height.toFloat()), radius, radius, Path.Direction.CW)
        }
        canvas.drawPath(mask, Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR) })
    }

    /** The prayer's name says morning or evening, so 12-hour times drop AM and PM. */
    private fun clock(time: Long): String =
        SimpleDateFormat(if (DateFormat.is24HourFormat(context)) "HH:mm" else "h:mm", Locale.US).format(Date(time))

    private companion object {
        const val CREAM = 0xFFFFF9EF.toInt()
        const val ART_PX_PER_DP = 3f
        const val ARC_X = 170f
        const val ARC_Y = 175f
        const val ARC_RADIUS = 160f
        val COLUMNS = floatArrayOf(42f, 106f, 170f, 234f, 298f)
    }
}
