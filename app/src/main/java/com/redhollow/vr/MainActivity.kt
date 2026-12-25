package com.redhollow.vr

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.input.InputManager
import android.opengl.GLSurfaceView
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.Choreographer
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Surface
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import java.io.File
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.abs

class MainActivity : Activity(), SensorEventListener, InputManager.InputDeviceListener {
    private lateinit var view: GameView
    private lateinit var sensors: SensorManager
    private lateinit var inputs: InputManager
    private lateinit var power: PowerManager
    private lateinit var sensorThread: HandlerThread
    private val vibrator by lazy { getSystemService(Vibrator::class.java) }
    private val saveFile by lazy { File(filesDir, "settings.txt") }

    private val poseLock = Any()
    private val pose = floatArrayOf(0f, 0f, 0f, 1f, 0f, 0f, 0f)  // quaternion then angular speed
    private var remoteId = -1
    private val thermal = PowerManager.OnThermalStatusChangedListener { s -> view.queueEvent { Native.thermal(s) } }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.attributes = window.attributes.apply { screenBrightness = 0.8f }
        sensors = getSystemService(SensorManager::class.java)
        inputs = getSystemService(InputManager::class.java)
        power = getSystemService(PowerManager::class.java)
        if (power.isSustainedPerformanceModeSupported) window.setSustainedPerformanceMode(true)
        sensorThread = HandlerThread("sensors").apply { start() }
        Native.create(assets, runCatching { saveFile.readText() }.getOrDefault(""))
        view = GameView(this)
        setContentView(view)
        applyRate()
        hideBars()
    }

    @Volatile private var fps = 60  // asked by the engine: 60 keeps the phone cool, so the picture stays sharp

    /** Highest resolution first, then the refresh rate closest to the one the engine asks for. */
    private fun applyRate() {
        if (Build.VERSION.SDK_INT >= 30) runCatching { view.holder.surface.setFrameRate(fps.toFloat(), Surface.FRAME_RATE_COMPATIBILITY_DEFAULT) }
        val best = screen().supportedModes.maxWithOrNull(compareBy({ it.physicalWidth * it.physicalHeight }, { -abs(it.refreshRate - fps) })) ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    @Suppress("DEPRECATION")
    fun screen(): android.view.Display = windowManager.defaultDisplay

    @Suppress("DEPRECATION")
    private fun hideBars() {
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.apply {
                hide(WindowInsets.Type.systemBars())
                systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_FULLSCREEN or
            View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
    }

    override fun onResume() {
        super.onResume()
        val handler = Handler(sensorThread.looper)
        // The game rotation vector fuses gyroscope and accelerometer without the magnetometer: headset magnets do not disturb it.
        listOf(Sensor.TYPE_GAME_ROTATION_VECTOR, Sensor.TYPE_GYROSCOPE).forEach { type ->
            sensors.getDefaultSensor(type)?.let { sensors.registerListener(this, it, 2500, 0, handler) }
        }
        inputs.registerInputDeviceListener(this, Handler(mainLooper))
        power.addThermalStatusListener(mainExecutor, thermal)
        Native.resume()
        view.onResume()
        Choreographer.getInstance().postFrameCallback(pace)
    }

    override fun onPause() {
        Choreographer.getInstance().removeFrameCallback(pace)
        view.queueEvent { Native.suspend() }
        writeSave()
        view.onPause()
        Native.pause()
        sensors.unregisterListener(this)
        inputs.unregisterInputDeviceListener(this)
        power.removeThermalStatusListener(thermal)
        super.onPause()
    }

    override fun onDestroy() { sensorThread.quitSafely(); super.onDestroy() }

    override fun onWindowFocusChanged(focused: Boolean) {
        super.onWindowFocusChanged(focused)
        if (focused) { hideBars(); view.requestFocus(); view.requestPointerCapture() }
    }

    private fun writeSave() = view.queueEvent { Native.save()?.let(::store) }

    private fun store(text: String) {
        // Written aside then renamed: a crash never leaves half a file.
        runCatching { File(filesDir, "settings.tmp").apply { writeText(text) }.renameTo(saveFile) }
    }

    // --- Head tracking
    override fun onSensorChanged(e: SensorEvent) = synchronized(poseLock) {
        if (e.sensor.type == Sensor.TYPE_GYROSCOPE) for (i in 0..2) pose[4 + i] = e.values[i]
        else for (i in 0..3) pose[i] = e.values[i]
    }
    override fun onAccuracyChanged(s: Sensor?, a: Int) = Unit

    // --- Remote: it may present itself as a gamepad, a mouse, a keyboard or a media remote
    private fun fromRemote(device: InputDevice?): Boolean = device != null && !device.isVirtual && device.isExternal

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (!fromRemote(e.device)) {
            if (e.keyCode == KeyEvent.KEYCODE_BACK) { if (e.action == KeyEvent.ACTION_UP) view.queueEvent { Native.back() }; return true }
            return super.dispatchKeyEvent(e)  // the phone's own volume keys keep working
        }
        remoteId = e.deviceId
        if (e.repeatCount == 0 && e.action != KeyEvent.ACTION_MULTIPLE) {
            val code = e.keyCode; val down = e.action == KeyEvent.ACTION_DOWN
            view.queueEvent { Native.key(1, code, down) }
        }
        return true
    }

    override fun dispatchGenericMotionEvent(e: MotionEvent): Boolean {
        if (e.isFromSource(InputDevice.SOURCE_JOYSTICK) && e.actionMasked == MotionEvent.ACTION_MOVE) {
            remoteId = e.deviceId
            val v = FloatArray(AXES.size) { e.getAxisValue(AXES[it]) }
            view.queueEvent { for (i in v.indices) Native.axis(i, v[i]) }
            return true
        }
        return pointer(e) || super.dispatchGenericMotionEvent(e)
    }

    private var lastX = 0f
    private var lastY = 0f
    private val stopMouse = Runnable { view.queueEvent { Native.axis(10, 0f); Native.axis(11, 0f) } }

    fun pointer(e: MotionEvent): Boolean {
        val relative = e.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE)
        if (!relative && !e.isFromSource(InputDevice.SOURCE_MOUSE)) return false
        remoteId = e.deviceId
        when (e.actionMasked) {
            MotionEvent.ACTION_BUTTON_PRESS, MotionEvent.ACTION_BUTTON_RELEASE -> {
                val b = e.actionButton; val down = e.actionMasked == MotionEvent.ACTION_BUTTON_PRESS
                view.queueEvent { Native.key(2, b, down) }
            }
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_HOVER_MOVE -> {
                val dx = if (relative) e.x else e.x - lastX
                val dy = if (relative) e.y else e.y - lastY
                if (abs(dx) + abs(dy) > 1.5f) {
                    val h = abs(dx) > abs(dy)  // the stick moves the cursor: keep the dominant direction
                    val x = if (h) (if (dx > 0) 1f else -1f) else 0f
                    val y = if (h) 0f else (if (dy > 0) 1f else -1f)
                    view.queueEvent { Native.axis(10, x); Native.axis(11, y) }
                    view.removeCallbacks(stopMouse)
                    view.postDelayed(stopMouse, 140)
                }
            }
        }
        if (!relative) { lastX = e.x; lastY = e.y }
        return true
    }

    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        if (pointer(e)) return true
        if (e.actionMasked == MotionEvent.ACTION_DOWN) { view.requestPointerCapture(); view.queueEvent { Native.touch() } }
        return true
    }

    override fun onInputDeviceAdded(id: Int) { view.requestPointerCapture() }
    override fun onInputDeviceChanged(id: Int) = Unit
    override fun onInputDeviceRemoved(id: Int) { if (id == remoteId) { remoteId = -1; view.queueEvent { Native.controllerLost() } } }

    // --- Rendering
    /** One picture per refresh, or one out of two when the panel stays at 120 Hz: the phone may ignore the mode we ask for. */
    private val pace = object : Choreographer.FrameCallback {
        private var last = 0L
        override fun doFrame(now: Long) {
            Choreographer.getInstance().postFrameCallback(this)
            if (now - last < 1_000_000_000L / fps - 3_000_000L) return
            last = now
            view.requestRender()
        }
    }

    private inner class GameView(c: Context) : GLSurfaceView(c), GLSurfaceView.Renderer {
        private var last = 0L
        private val p = FloatArray(7)
        private var frames = 0
        private var since = 0L

        init {
            setEGLContextClientVersion(3)
            setEGLConfigChooser(8, 8, 8, 0, 0, 0)
            preserveEGLContextOnPause = true
            isFocusable = true
            isFocusableInTouchMode = true
            setRenderer(this)
            renderMode = RENDERMODE_WHEN_DIRTY
        }

        override fun onCapturedPointerEvent(e: MotionEvent) = pointer(e)

        override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) { Native.surfaceCreated(true) }

        override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
            val m = resources.displayMetrics
            // Some phones report fantasy densities; fall back to the S24 Ultra panel (156.8 x 72.4 mm).
            val wm = w / m.xdpi * 0.0254f; val hm = h / m.ydpi * 0.0254f
            val sane = wm in 0.10f..0.19f && hm in 0.05f..0.095f
            Native.surfaceChanged(w, h, if (sane) wm else 0.1568f, if (sane) hm else 0.1568f * h / w)
            runOnUiThread { applyRate() }
            last = 0
        }

        override fun onDrawFrame(gl: GL10?) {
            val now = System.nanoTime()
            val dt = if (last == 0L) 0.008f else (now - last) * 1e-9f
            last = now
            synchronized(poseLock) { pose.copyInto(p) }
            Native.frame(dt, p[0], p[1], p[2], p[3], p[4], p[5], p[6], if (fps > 60) 0.024f else 0.036f, screen().rotation == Surface.ROTATION_270)  // ahead: until the light leaves the panel
            val wanted = Native.fps()
            if (wanted != fps) { fps = wanted; runOnUiThread { applyRate() } }
            val h = Native.haptic()
            if (h != 0) vibrator?.vibrate(VibrationEffect.createOneShot((h shr 16).toLong(), (h and 0xFFFF).coerceIn(1, 255)))
            Native.save()?.let(::store)
            frames++
            if (now - since > 1_000_000_000L) {
                if (since != 0L) Native.info("$frames images/s   ${width}x$height   v${packageManager.getPackageInfo(packageName, 0).versionName}")
                frames = 0; since = now
            }
        }
    }

    private companion object {
        val AXES = intArrayOf(MotionEvent.AXIS_X, MotionEvent.AXIS_Y, MotionEvent.AXIS_Z, MotionEvent.AXIS_RZ, MotionEvent.AXIS_HAT_X, MotionEvent.AXIS_HAT_Y, MotionEvent.AXIS_GAS, MotionEvent.AXIS_BRAKE)
    }
}
