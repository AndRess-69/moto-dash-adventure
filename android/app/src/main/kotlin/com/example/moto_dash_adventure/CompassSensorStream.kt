package com.example.moto_dash_adventure

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.min

class CompassSensorStream(
    private val activity: FlutterActivity,
    messenger: BinaryMessenger,
) : EventChannel.StreamHandler, SensorEventListener {
    private val channel = EventChannel(messenger, "moto_dash_adventure/compass_events")
    private val sensorManager =
        activity.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private val rotationSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
    private val accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val magnetometer = sensorManager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)

    private var sink: EventChannel.EventSink? = null
    private var listening = false
    private var paused = false
    private var lastEmitElapsed = 0L
    private var lastAccelAccuracy = 0
    private var lastMagAccuracy = 0
    private var hasGravity = false
    private var hasGeomagnetic = false

    private val gravity = FloatArray(3)
    private val geomagnetic = FloatArray(3)
    private val rotationMatrix = FloatArray(9)
    private val remappedMatrix = FloatArray(9)
    private val orientation = FloatArray(3)

    init {
        channel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        listening = true
        paused = false
        startSensors()
        if (rotationSensor == null && (accelerometer == null || magnetometer == null)) {
            events?.success(
                mapOf(
                    "headingDeg" to null,
                    "accuracy" to 0,
                    "supported" to false,
                ),
            )
        }
    }

    override fun onCancel(arguments: Any?) {
        listening = false
        sink = null
        stopSensors()
    }

    fun pause() {
        if (!listening) return
        paused = true
        stopSensors()
    }

    fun resume() {
        if (!listening || !paused) return
        paused = false
        startSensors()
    }

    fun dispose() {
        listening = false
        sink = null
        stopSensors()
        channel.setStreamHandler(null)
    }

    private fun startSensors() {
        val manager = sensorManager ?: return
        if (rotationSensor != null) {
            manager.registerListener(this, rotationSensor, SensorManager.SENSOR_DELAY_GAME)
            return
        }
        val accel = accelerometer ?: return
        val magnet = magnetometer ?: return
        manager.registerListener(this, accel, SensorManager.SENSOR_DELAY_GAME)
        manager.registerListener(this, magnet, SensorManager.SENSOR_DELAY_GAME)
    }

    private fun stopSensors() {
        sensorManager?.unregisterListener(this)
        hasGravity = false
        hasGeomagnetic = false
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (!listening || paused) return
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                SensorManager.getRotationMatrixFromVector(rotationMatrix, event.values)
                emitHeading(event.accuracy)
            }
            Sensor.TYPE_ACCELEROMETER -> {
                lowPass(event.values, gravity, 0.2f)
                hasGravity = true
                lastAccelAccuracy = event.accuracy
                computeFromGravityAndMagnetic()
            }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                lowPass(event.values, geomagnetic, 0.2f)
                hasGeomagnetic = true
                lastMagAccuracy = event.accuracy
                computeFromGravityAndMagnetic()
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        when (sensor?.type) {
            Sensor.TYPE_ACCELEROMETER -> lastAccelAccuracy = accuracy
            Sensor.TYPE_MAGNETIC_FIELD -> lastMagAccuracy = accuracy
        }
    }

    private fun computeFromGravityAndMagnetic() {
        if (!hasGravity || !hasGeomagnetic) return
        if (!SensorManager.getRotationMatrix(rotationMatrix, null, gravity, geomagnetic)) {
            return
        }
        emitHeading(min(lastAccelAccuracy, lastMagAccuracy))
    }

    private fun emitHeading(accuracy: Int) {
        val matrix = remapForDisplay(rotationMatrix)
        SensorManager.getOrientation(matrix, orientation)
        var degrees = Math.toDegrees(orientation[0].toDouble()).toFloat()
        degrees = (degrees + 360f) % 360f
        emit(degrees.toDouble(), accuracy)
    }

    private fun remapForDisplay(matrix: FloatArray): FloatArray {
        val rotation = try {
            activity.display?.rotation ?: Surface.ROTATION_0
        } catch (_: Exception) {
            Surface.ROTATION_0
        }
        val axes = when (rotation) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            else -> return matrix
        }
        return if (SensorManager.remapCoordinateSystem(matrix, axes.first, axes.second, remappedMatrix)) {
            remappedMatrix
        } else {
            matrix
        }
    }

    private fun emit(headingDeg: Double, accuracy: Int) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastEmitElapsed < 60L) return
        lastEmitElapsed = now
        if (headingDeg.isFinite()) {
            sink?.success(
                mapOf(
                    "headingDeg" to ((headingDeg + 360.0) % 360.0),
                    "accuracy" to accuracy,
                    "supported" to true,
                ),
            )
        }
    }

    private fun lowPass(input: FloatArray, output: FloatArray, alpha: Float) {
        for (i in 0..2) {
            output[i] += alpha * (input[i] - output[i])
        }
    }
}
