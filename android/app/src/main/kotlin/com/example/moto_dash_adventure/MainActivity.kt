package com.example.moto_dash_adventure

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.SigningInfo
import android.content.pm.Signature
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.ArrayList
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val deviceChannelName = "moto_dash_adventure/device"
    private val mediaMethodChannelName = "moto_dash_adventure/media"
    private val mediaEventChannelName = "moto_dash_adventure/media_events"
    private val notificationMethodChannelName = "moto_dash_adventure/notifications"
    private val notificationEventChannelName = "moto_dash_adventure/notifications_events"
    private val bluetoothMethodChannelName = "moto_dash_adventure/bluetooth"
    private val bluetoothEventChannelName = "moto_dash_adventure/bluetooth_events"
    private val ttsChannelName = "moto_dash_adventure/tts"
    private val ttsEventChannelName = "moto_dash_adventure/tts_events"
    private val updaterChannelName = "moto_dash_adventure/updater"
    private val sttMethodChannelName = "moto_dash_adventure/stt"
    private val sttEventChannelName = "moto_dash_adventure/stt_events"
    private val bluetoothPermissionRequestCode = 4107
    private val recordAudioPermissionRequestCode = 4108
    private val sttTimeoutMs = 7500L

    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaEventSink: EventChannel.EventSink? = null
    private var notificationEventSink: EventChannel.EventSink? = null
    private var bluetoothEventSink: EventChannel.EventSink? = null
    private var sttEventSink: EventChannel.EventSink? = null
    private var ttsEventSink: EventChannel.EventSink? = null
    private var pendingBluetoothPermissionResult: MethodChannel.Result? = null
    private var pendingRecordAudioResult: MethodChannel.Result? = null
    private var speechRecognizer: SpeechRecognizer? = null
    private var sttListening = false
    private var sttStarting = false
    private var mediaSessionManager: MediaSessionManager? = null
    private var activeController: MediaController? = null
    private var activeSessionsListener: MediaSessionManager.OnActiveSessionsChangedListener? = null
    private var lastPlaybackPlaying = false
    private var compassStream: CompassSensorStream? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    private val bluetoothTicker = object : Runnable {
        override fun run() {
            if (bluetoothEventSink != null) {
                emitBluetoothStatus()
                mainHandler.postDelayed(this, 2000L)
            }
        }
    }

    private val positionTicker = object : Runnable {
        override fun run() {
            if (mediaEventSink != null) {
                refreshSessionBinding()
                emitCurrentMediaState()
                mainHandler.postDelayed(this, 1000L)
            }
        }
    }

    private val sttTimeoutRunnable = Runnable {
        if (sttListening) {
            emitStt("error", code = "timeout", message = "No se detectó voz.")
            releaseStt()
        }
    }

    private val controllerCallback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) {
            emitCurrentMediaState()
        }

        override fun onPlaybackStateChanged(state: PlaybackState?) {
            emitCurrentMediaState()
        }

        override fun onSessionDestroyed() {
            refreshSessionBinding()
            emitCurrentMediaState()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onResume() {
        super.onResume()
        compassStream?.resume()
        if (!isNotificationAccessGranted()) {
            MotoMediaNotificationListener.setWhatsappIntegration(false)
        }
        refreshSessionBinding()
        emitCurrentMediaState()
        emitNotifications()
        emitBluetoothStatus()
    }

    override fun onPause() {
        cancelStt("background")
        compassStream?.pause()
        super.onPause()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(positionTicker)
        mainHandler.removeCallbacks(bluetoothTicker)
        mainHandler.removeCallbacks(sttTimeoutRunnable)
        releaseStt()
        sttEventSink = null
        ttsEventSink = null
        pendingRecordAudioResult = null
        detachMediaListeners()
        compassStream?.dispose()
        compassStream = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
        notificationEventSink = null
        bluetoothEventSink = null
        pendingBluetoothPermissionResult = null
        MotoMediaNotificationListener.onNotificationSignal = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        compassStream?.dispose()
        compassStream = CompassSensorStream(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )

        tts?.shutdown()
        ttsReady = false
        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) {
                tts?.language = Locale.getDefault()
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) = Unit

                    override fun onDone(utteranceId: String?) {
                        mainHandler.post { emitTts("done", utteranceId) }
                    }

                    override fun onError(utteranceId: String?) {
                        mainHandler.post { emitTts("error", utteranceId) }
                    }

                    override fun onStop(utteranceId: String?, interrupted: Boolean) {
                        mainHandler.post { emitTts("stopped", utteranceId) }
                    }
                })
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(ttsReady)
                    "speak" -> {
                        val text = call.argument<String>("text")?.trim()
                        if (!ttsReady || text.isNullOrEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val rate = (call.argument<Double>("rate") ?: 0.95)
                            .toFloat()
                            .coerceIn(0.5f, 1.5f)
                        val pitch = (call.argument<Double>("pitch") ?: 1.0)
                            .toFloat()
                            .coerceIn(0.5f, 1.5f)
                        val utteranceId =
                            call.argument<String>("utteranceId")?.trim()?.takeIf {
                                it.isNotEmpty()
                            }
                                ?: "moto-nav-${SystemClock.uptimeMillis()}"
                        tts?.setSpeechRate(rate)
                        tts?.setPitch(pitch)
                        requestTransientAudioFocus()
                        val spoken =
                            tts?.speak(
                                text,
                                TextToSpeech.QUEUE_FLUSH,
                                null,
                                utteranceId,
                            ) ?: TextToSpeech.ERROR
                        if (spoken == TextToSpeech.ERROR) {
                            emitTts("error", utteranceId)
                            result.success(false)
                        } else {
                            result.success(true)
                        }
                    }
                    "stop" -> {
                        tts?.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ttsEventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    ttsEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    ttsEventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledInfo" -> {
                        try {
                            val info =
                                packageManager.getPackageInfo(packageName, updaterFlags())
                            result.success(packageInfoMap(info))
                        } catch (_: PackageManager.NameNotFoundException) {
                            result.error("installed_info", "App instalada no encontrada", null)
                        }
                    }
                    "inspectApk" -> {
                        val file = updaterApkFile(call.argument<String>("path"))
                        if (file == null) {
                            result.error("apk_invalid", "APK no válido", null)
                        } else {
                            val info = packageManager.getPackageArchiveInfo(
                                file.absolutePath,
                                updaterFlags(),
                            )
                            if (info == null) {
                                result.error("apk_invalid", "No se pudo inspeccionar el APK", null)
                            } else {
                                result.success(packageInfoMap(info))
                            }
                        }
                    }
                    "canInstallUnknownApps" -> {
                        val allowed =
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                packageManager.canRequestPackageInstalls()
                            } else {
                                true
                            }
                        result.success(allowed)
                    }
                    "openInstallSettings" -> {
                        val action =
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES
                            } else {
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS
                            }
                        try {
                            startActivity(Intent(action, Uri.parse("package:$packageName")))
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("install_settings", "No se pudo abrir Ajustes", null)
                        }
                    }
                    "installApk" -> {
                        val file = updaterApkFile(call.argument<String>("path"))
                        if (file == null) {
                            result.error("apk_invalid", "APK no válido", null)
                        } else {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file,
                            )
                            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            try {
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Exception) {
                                result.error("installer", "No se pudo abrir el instalador", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, sttMethodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(
                        hasRecordAudioPermission() &&
                            SpeechRecognizer.isRecognitionAvailable(this),
                    )
                    "hasPermission" -> result.success(hasRecordAudioPermission())
                    "requestPermission" -> requestRecordAudioPermission(result)
                    "start" -> startStt(result)
                    "stop" -> {
                        mainHandler.post {
                            val wasListening = sttListening
                            if (sttListening) {
                                mainHandler.removeCallbacks(sttTimeoutRunnable)
                                emitStt("processing")
                                try {
                                    speechRecognizer?.stopListening()
                                } catch (_: Exception) {
                                    Unit
                                }
                                sttListening = false
                            }
                            result.success(wasListening)
                        }
                    }
                    "cancel" -> {
                        mainHandler.post { cancelStt("cancelled") }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, sttEventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sttEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    sttEventSink = null
                    releaseStt()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(null)
                    }
                    "getBatteryLevel" -> {
                        val batteryManager =
                            getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
                        val level =
                            batteryManager?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                        result.success(level ?: -1)
                    }
                    "openLocationSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                            result.success(null)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url")
                        if (!isAllowedExternalUrl(url)) {
                            result.success(false)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "openWazeNavigation" -> {
                        val latitude = call.argument<Double>("latitude")
                        val longitude = call.argument<Double>("longitude")
                        if (latitude == null || longitude == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        result.success(openWazeNavigation(latitude, longitude))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaMethodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getMediaState" -> {
                        refreshSessionBinding()
                        result.success(buildMediaStateMap())
                    }
                    "isNotificationAccessGranted" -> {
                        result.success(isNotificationAccessGranted())
                    }
                    "openNotificationListenerSettings" -> {
                        result.success(openNotificationListenerSettings())
                    }
                    "play" -> {
                        dispatchTransportOrMediaKey(
                            transportAction = { it.transportControls.play() },
                            keyCode = KeyEvent.KEYCODE_MEDIA_PLAY,
                            nextPlaying = true,
                        )
                        result.success(null)
                    }
                    "pause" -> {
                        dispatchTransportOrMediaKey(
                            transportAction = { it.transportControls.pause() },
                            keyCode = KeyEvent.KEYCODE_MEDIA_PAUSE,
                            nextPlaying = false,
                        )
                        result.success(null)
                    }
                    "next" -> {
                        dispatchTransportOrMediaKey(
                            transportAction = { it.transportControls.skipToNext() },
                            keyCode = KeyEvent.KEYCODE_MEDIA_NEXT,
                            nextPlaying = lastPlaybackPlaying,
                        )
                        result.success(null)
                    }
                    "previous" -> {
                        dispatchTransportOrMediaKey(
                            transportAction = { it.transportControls.skipToPrevious() },
                            keyCode = KeyEvent.KEYCODE_MEDIA_PREVIOUS,
                            nextPlaying = lastPlaybackPlaying,
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, mediaEventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    mediaEventSink = events
                    MotoMediaNotificationListener.onSessionSignal = {
                        mainHandler.post {
                            refreshSessionBinding()
                            emitCurrentMediaState()
                        }
                    }
                    attachSessionListener()
                    refreshSessionBinding()
                    emitCurrentMediaState()
                    mainHandler.removeCallbacks(positionTicker)
                    mainHandler.postDelayed(positionTicker, 1000L)
                }

                override fun onCancel(arguments: Any?) {
                    mediaEventSink = null
                    MotoMediaNotificationListener.onSessionSignal = null
                    mainHandler.removeCallbacks(positionTicker)
                    detachMediaListeners()
                }
            })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            notificationMethodChannelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getNotifications" -> {
                    result.success(buildNotificationsPayload())
                }
                "isNotificationAccessGranted" -> {
                    result.success(isNotificationAccessGranted())
                }
                "openNotificationListenerSettings" -> {
                    result.success(openNotificationListenerSettings())
                }
                "markAsRead" -> {
                    val id = call.argument<String>("id")
                    if (id == null) {
                        result.success(false)
                    } else {
                        val marked = MotoMediaNotificationListener.markAsRead(this, id)
                        emitNotifications()
                        result.success(marked)
                    }
                }
                "dismiss" -> {
                    val id = call.argument<String>("id")
                    if (id == null) {
                        result.success(false)
                    } else {
                        val dismissed = MotoMediaNotificationListener.dismiss(this, id)
                        emitNotifications()
                        result.success(dismissed)
                    }
                }
                "openNotification" -> {
                    val id = call.argument<String>("id")
                    if (id == null) {
                        result.success(false)
                    } else {
                        val opened = MotoMediaNotificationListener.open(this, id)
                        emitNotifications()
                        result.success(opened)
                    }
                }
                "reply" -> {
                    val id = call.argument<String>("id")
                    val message = call.argument<String>("message")
                    if (id == null || message == null) {
                        result.success(false)
                    } else {
                        val replied = MotoMediaNotificationListener.reply(this, id, message)
                        emitNotifications()
                        result.success(replied)
                    }
                }
                "openApp" -> {
                    val packageName = call.argument<String>("packageName")
                    result.success(
                        packageName != null && openExternalApp(packageName),
                    )
                }
                "setWhatsappIntegration" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val accepted = !enabled || isNotificationAccessGranted()
                    MotoMediaNotificationListener.setWhatsappIntegration(enabled && accepted)
                    emitNotifications()
                    result.success(accepted)
                }
                "getWhatsappMessages" -> {
                    val messages = if (isNotificationAccessGranted()) {
                        MotoMediaNotificationListener.getWhatsappMessages()
                    } else {
                        emptyList()
                    }
                    result.success(messages)
                }
                "removeWhatsappMessage" -> {
                    val id = call.argument<String>("id")
                    result.success(
                        id != null && isNotificationAccessGranted() &&
                            MotoMediaNotificationListener.removeWhatsappMessage(id),
                    )
                }
                "clearWhatsappMessages" -> {
                    MotoMediaNotificationListener.clearWhatsappMessages()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            notificationEventChannelName,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                notificationEventSink = events
                MotoMediaNotificationListener.onNotificationSignal = {
                    mainHandler.post { emitNotifications() }
                }
                emitNotifications()
            }

            override fun onCancel(arguments: Any?) {
                notificationEventSink = null
                MotoMediaNotificationListener.onNotificationSignal = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            bluetoothMethodChannelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBluetoothStatus" -> {
                    result.success(buildBluetoothStatus())
                }
                "requestBluetoothPermission" -> {
                    requestBluetoothPermission(result)
                }
                "openBluetoothSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(null)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "openAppSettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        )
                        startActivity(intent)
                        result.success(null)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            bluetoothEventChannelName,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                bluetoothEventSink = events
                emitBluetoothStatus()
                mainHandler.removeCallbacks(bluetoothTicker)
                mainHandler.postDelayed(bluetoothTicker, 2000L)
            }

            override fun onCancel(arguments: Any?) {
                bluetoothEventSink = null
                mainHandler.removeCallbacks(bluetoothTicker)
            }
        })
    }

    private fun emitBluetoothStatus() {
        bluetoothEventSink?.success(buildBluetoothStatus())
    }

    private fun buildBluetoothStatus(): Map<String, Any?> {
        val manager =
            getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        val adapter = manager?.adapter
        val supported = adapter != null &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH)

        if (!supported || adapter == null) {
            return mapOf(
                "supported" to false,
                "enabled" to false,
                "permissionGranted" to false,
                "canRequestPermission" to false,
                "devices" to emptyList<Map<String, Any?>>(),
                "message" to "Bluetooth no disponible en este dispositivo.",
            )
        }

        val permissionGranted = hasBluetoothConnectPermission()
        if (!permissionGranted) {
            return mapOf(
                "supported" to true,
                "enabled" to false,
                "permissionGranted" to false,
                "canRequestPermission" to requiresBluetoothPermission(),
                "devices" to emptyList<Map<String, Any?>>(),
                "message" to "Permiso Bluetooth no concedido.",
            )
        }

        val enabled = try {
            adapter.isEnabled
        } catch (_: SecurityException) {
            false
        }
        if (!enabled) {
            return mapOf(
                "supported" to true,
                "enabled" to false,
                "permissionGranted" to true,
                "canRequestPermission" to false,
                "devices" to emptyList<Map<String, Any?>>(),
                "message" to "Bluetooth apagado. Ábrelo en Ajustes.",
            )
        }

        val a2dpDevices = profileDevices(manager, BluetoothProfile.A2DP)
        val headsetDevices = profileDevices(manager, BluetoothProfile.HEADSET)
        val leAudioDevices = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            profileDevices(manager, BluetoothProfile.LE_AUDIO)
        } else {
            emptyList()
        }

        val a2dpAddresses = a2dpDevices.mapNotNull { it.address }.toSet()
        val headsetAddresses = headsetDevices.mapNotNull { it.address }.toSet()
        val leAudioAddresses = leAudioDevices.mapNotNull { it.address }.toSet()

        val knownDevices = linkedMapOf<String, android.bluetooth.BluetoothDevice>()
        try {
            adapter.bondedDevices?.forEach { device ->
                device.address?.let { knownDevices[it] = device }
            }
        } catch (_: SecurityException) {
        }
        (a2dpDevices + headsetDevices + leAudioDevices).forEach { device ->
            device.address?.let { knownDevices.putIfAbsent(it, device) }
        }

        val devices = knownDevices.map { (address, device) ->
            val a2dp = address in a2dpAddresses
            val headset = address in headsetAddresses
            val leAudio = address in leAudioAddresses
            val profiles = listOf(
                mapOf("id" to "a2dp", "name" to "A2DP", "connected" to a2dp),
                mapOf("id" to "hfp", "name" to "HFP", "connected" to headset),
            ) + if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                listOf(
                    mapOf(
                        "id" to "le_audio",
                        "name" to "LE AUDIO",
                        "connected" to leAudio,
                    ),
                )
            } else {
                emptyList()
            }
            mapOf(
                "id" to address,
                "name" to (device.name?.trim()?.takeIf { it.isNotEmpty() } ?: address),
                "isBonded" to (device.bondState == android.bluetooth.BluetoothDevice.BOND_BONDED),
                "audioConnected" to (a2dp || headset || leAudio),
                "profiles" to profiles,
            )
        }.sortedWith(
            compareByDescending<Map<String, Any?>> { it["audioConnected"] == true }
                .thenBy { it["name"] as? String ?: "" },
        )

        val connectedCount = devices.count { it["audioConnected"] == true }
        return mapOf(
            "supported" to true,
            "enabled" to true,
            "permissionGranted" to true,
            "canRequestPermission" to false,
            "devices" to devices,
            "message" to if (connectedCount > 0) {
                "$connectedCount dispositivo(s) de audio conectado(s)."
            } else {
                "Sin audio Bluetooth conectado."
            },
        )
    }

    private fun profileDevices(
        manager: BluetoothManager,
        profile: Int,
    ): List<android.bluetooth.BluetoothDevice> {
        return try {
            manager.getConnectedDevices(profile) ?: emptyList()
        } catch (_: SecurityException) {
            emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun requiresBluetoothPermission(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    }

    private fun hasBluetoothConnectPermission(): Boolean {
        if (!requiresBluetoothPermission()) return true
        return checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun hasRecordAudioPermission(): Boolean {
        return checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestRecordAudioPermission(result: MethodChannel.Result) {
        if (hasRecordAudioPermission()) {
            result.success(true)
            return
        }
        if (pendingRecordAudioResult != null) {
            result.error("PERMISSION_BUSY", "Solicitud de permiso en curso.", null)
            return
        }
        pendingRecordAudioResult = result
        requestPermissions(
            arrayOf(Manifest.permission.RECORD_AUDIO),
            recordAudioPermissionRequestCode,
        )
    }

    private fun emitStt(
        type: String,
        text: String? = null,
        code: String? = null,
        message: String? = null,
    ) {
        val payload = mutableMapOf<String, Any?>("type" to type)
        if (text != null) payload["text"] = text
        if (code != null) payload["code"] = code
        if (message != null) payload["message"] = message
        sttEventSink?.success(payload)
    }

    private fun emitTts(type: String, utteranceId: String?) {
        val payload = mutableMapOf<String, Any?>("type" to type)
        if (utteranceId != null) payload["id"] = utteranceId
        ttsEventSink?.success(payload)
    }

    private fun releaseStt() {
        sttListening = false
        sttStarting = false
        mainHandler.removeCallbacks(sttTimeoutRunnable)
        val recognizer = speechRecognizer
        speechRecognizer = null
        if (recognizer != null) {
            try {
                recognizer.setRecognitionListener(null)
                recognizer.destroy()
            } catch (_: Exception) {
                Unit
            }
        }
    }

    private fun resetSttSession() {
        sttListening = false
        sttStarting = false
        mainHandler.removeCallbacks(sttTimeoutRunnable)
    }

    private fun cancelStt(code: String? = null) {
        if (sttListening) {
            emitStt("cancelled", code = code)
        }
        try {
            speechRecognizer?.cancel()
        } catch (_: Exception) {
            Unit
        }
        resetSttSession()
    }

    private fun ensureSttRecognizer(): SpeechRecognizer? {
        speechRecognizer?.let { return it }
        val recognizer = SpeechRecognizer.createSpeechRecognizer(this) ?: return null
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                mainHandler.post { emitStt("listening") }
            }

            override fun onBeginningOfSpeech() = Unit

            override fun onRmsChanged(rmsdB: Float) = Unit

            override fun onBufferReceived(buffer: ByteArray?) = Unit

            override fun onEndOfSpeech() {
                mainHandler.post {
                    mainHandler.removeCallbacks(sttTimeoutRunnable)
                    emitStt("processing")
                }
            }

            override fun onError(error: Int) {
                mainHandler.post {
                    emitStt(
                        "error",
                        code = sttErrorCode(error),
                        message = sttErrorMessage(error),
                    )
                    resetSttSession()
                }
            }

            override fun onResults(results: Bundle?) {
                val text = results
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()
                    ?.trim()
                mainHandler.post {
                    if (text.isNullOrEmpty()) {
                        emitStt(
                            "error",
                            code = "empty_result",
                            message = "No se entendió el comando.",
                        )
                    } else {
                        emitStt("final", text = text)
                    }
                    resetSttSession()
                }
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val text = partialResults
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()
                    ?.trim()
                if (!text.isNullOrEmpty()) {
                    mainHandler.post { emitStt("partial", text = text) }
                }
            }

            override fun onEvent(eventType: Int, params: Bundle?) = Unit
        })
        speechRecognizer = recognizer
        return recognizer
    }

    private fun sttErrorCode(error: Int): String {
        return when (error) {
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission_denied"
            SpeechRecognizer.ERROR_NO_MATCH -> "no_speech"
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "timeout"
            SpeechRecognizer.ERROR_AUDIO -> "audio"
            SpeechRecognizer.ERROR_NETWORK -> "network"
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network_timeout"
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY,
            SpeechRecognizer.ERROR_TOO_MANY_REQUESTS,
            -> "busy"
            else -> "unknown"
        }
    }

    private fun sttErrorMessage(error: Int): String {
        return when (sttErrorCode(error)) {
            "permission_denied" -> "Permiso de micrófono denegado."
            "no_speech" -> "No se detectó voz."
            "audio" -> "Error de audio."
            "network" -> "Sin red para reconocimiento de voz."
            "network_timeout" -> "Tiempo de espera de red agotado."
            "timeout" -> "Tiempo de espera agotado."
            "busy" -> "El reconocedor está ocupado."
            else -> "No se pudo reconocer la voz."
        }
    }

    private fun startStt(result: MethodChannel.Result) {
        mainHandler.post {
            if (!hasRecordAudioPermission()) {
                result.error("PERMISSION_REQUIRED", "Falta permiso de micrófono.", null)
                return@post
            }
            if (sttListening || sttStarting) {
                result.error("SESSION_BUSY", "Ya hay una escucha activa.", null)
                return@post
            }
            if (!SpeechRecognizer.isRecognitionAvailable(this)) {
                result.error(
                    "RECOGNIZER_UNAVAILABLE",
                    "No hay servicio de reconocimiento disponible.",
                    null,
                )
                return@post
            }
            val recognizer = ensureSttRecognizer()
            if (recognizer == null) {
                result.error(
                    "RECOGNIZER_UNAVAILABLE",
                    "No se pudo crear el reconocedor.",
                    null,
                )
                return@post
            }
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                )
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault().toLanguageTag())
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                putExtra(RecognizerIntent.EXTRA_PROMPT, "Di tu comando para NOVA")
            }
            sttStarting = true
            sttListening = true
            mainHandler.removeCallbacks(sttTimeoutRunnable)
            mainHandler.postDelayed(sttTimeoutRunnable, sttTimeoutMs)
            emitStt("listening")
            try {
                recognizer.startListening(intent)
                result.success(true)
            } catch (exception: Exception) {
                val code = if (exception is android.os.RemoteException) {
                    "busy"
                } else {
                    "start_failed"
                }
                emitStt(
                    "error",
                    code = code,
                    message = exception.message ?: "No se pudo iniciar la escucha.",
                )
                releaseStt()
                result.error(
                    code,
                    exception.message ?: "No se pudo iniciar la escucha.",
                    null,
                )
            } finally {
                sttStarting = false
            }
        }
    }

    private fun requestBluetoothPermission(result: MethodChannel.Result) {
        if (!requiresBluetoothPermission() || hasBluetoothConnectPermission()) {
            result.success(hasBluetoothConnectPermission())
            return
        }
        if (pendingBluetoothPermissionResult != null) {
            result.error("PERMISSION_BUSY", "Solicitud de permiso en curso.", null)
            return
        }
        pendingBluetoothPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.BLUETOOTH_CONNECT),
            bluetoothPermissionRequestCode,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == recordAudioPermissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val result = pendingRecordAudioResult
            pendingRecordAudioResult = null
            result?.success(granted)
            return
        }
        if (requestCode != bluetoothPermissionRequestCode) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val result = pendingBluetoothPermissionResult
        pendingBluetoothPermissionResult = null
        emitBluetoothStatus()
        result?.success(granted)
    }

    private fun buildNotificationsPayload(): Map<String, Any?> {
        return mapOf(
            "hasAccess" to isNotificationAccessGranted(),
            "notifications" to MotoMediaNotificationListener.currentSnapshot(),
        )
    }

    private fun emitNotifications() {
        notificationEventSink?.success(buildNotificationsPayload())
    }

    private fun openExternalApp(packageName: String): Boolean {
        val intent = packageManager.getLaunchIntentForPackage(packageName) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openNotificationListenerSettings(): Boolean {
        val intents = listOf(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            },
        )
        for (intent in intents) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                startActivity(intent)
                return true
            } catch (_: Exception) {
                continue
            }
        }
        return false
    }

    private fun isNotificationAccessGranted(): Boolean {
        if (NotificationManagerCompat.getEnabledListenerPackages(this).contains(packageName)) {
            return true
        }
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val component = ComponentName(applicationContext, MotoMediaNotificationListener::class.java)
        return enabledListeners
            .split(':')
            .any { entry ->
                entry == component.flattenToString() || entry == component.flattenToShortString()
            }
    }

    private fun attachSessionListener() {
        if (!isNotificationAccessGranted()) return
        val manager =
            getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager ?: return
        mediaSessionManager = manager
        if (activeSessionsListener != null) return

        val component = ComponentName(applicationContext, MotoMediaNotificationListener::class.java)
        val listener = MediaSessionManager.OnActiveSessionsChangedListener { controllers ->
            bindBestController(controllers)
            emitCurrentMediaState()
        }
        try {
            manager.addOnActiveSessionsChangedListener(listener, component)
            activeSessionsListener = listener
        } catch (_: SecurityException) {
            activeSessionsListener = null
        }
    }

    private fun refreshSessionBinding() {
        if (!isNotificationAccessGranted()) {
            bindBestController(null)
            return
        }
        val manager =
            mediaSessionManager
                ?: (getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager)
        mediaSessionManager = manager ?: return
        if (activeSessionsListener == null) {
            attachSessionListener()
        }
        val component = ComponentName(applicationContext, MotoMediaNotificationListener::class.java)
        try {
            val controllers = manager.getActiveSessions(component)
            bindBestController(controllers)
        } catch (_: SecurityException) {
            bindBestController(null)
        }
    }

    private fun bindBestController(controllers: List<MediaController>?) {
        val preferred = controllers?.firstOrNull {
            it.playbackState?.state == PlaybackState.STATE_PLAYING
        } ?: controllers?.firstOrNull()
        if (preferred?.sessionToken == activeController?.sessionToken) {
            return
        }
        activeController?.unregisterCallback(controllerCallback)
        activeController = preferred
        preferred?.registerCallback(controllerCallback, mainHandler)
    }

    private fun detachMediaListeners() {
        activeController?.unregisterCallback(controllerCallback)
        activeController = null
        activeSessionsListener?.let { listener ->
            try {
                mediaSessionManager?.removeOnActiveSessionsChangedListener(listener)
            } catch (_: Exception) {
            }
        }
        activeSessionsListener = null
    }

    private fun dispatchTransportOrMediaKey(
        transportAction: (MediaController) -> Unit,
        keyCode: Int,
        nextPlaying: Boolean,
    ) {
        refreshSessionBinding()
        val controller = activeController
        if (controller != null) {
            transportAction(controller)
            lastPlaybackPlaying = nextPlaying
            mainHandler.postDelayed({
                refreshSessionBinding()
                emitCurrentMediaState()
            }, 220L)
            return
        }

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audioManager != null) {
            val now = SystemClock.uptimeMillis()
            audioManager.dispatchMediaKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0))
            audioManager.dispatchMediaKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0))
            lastPlaybackPlaying = nextPlaying
            mainHandler.postDelayed({
                refreshSessionBinding()
                emitCurrentMediaState()
            }, 250L)
        }
    }

    private fun emitCurrentMediaState() {
        mediaEventSink?.success(buildMediaStateMap())
    }

    private fun buildMediaStateMap(): Map<String, Any?> {
        val hasAccess = isNotificationAccessGranted()
        val controller = activeController
        val metadata = controller?.metadata
        val playbackState = controller?.playbackState
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val systemMusicActive = audioManager?.isMusicActive == true

        val isPlaying = if (controller != null) {
            playbackState?.state == PlaybackState.STATE_PLAYING
        } else {
            systemMusicActive || lastPlaybackPlaying
        }
        if (controller != null) {
            lastPlaybackPlaying = isPlaying
        }

        val lastPackage = MotoMediaNotificationListener.lastMediaPackage
        val allowNotificationFallback =
            controller == null || controller.packageName == lastPackage
        val cachedTitle = MotoMediaNotificationListener.lastMediaTitle
            .takeIf { allowNotificationFallback }
        val cachedArtist = MotoMediaNotificationListener.lastMediaArtist
            .takeIf { allowNotificationFallback }

        val metaTitle = metadata?.getString(MediaMetadata.METADATA_KEY_TITLE)?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: metadata?.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)?.trim()
                ?.takeIf { it.isNotEmpty() }
            ?: cachedTitle

        val metaArtist = metadata?.getString(MediaMetadata.METADATA_KEY_ARTIST)?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: metadata?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)?.trim()
                ?.takeIf { it.isNotEmpty() }
            ?: metadata?.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)?.trim()
                ?.takeIf { it.isNotEmpty() }
            ?: metadata?.getString(MediaMetadata.METADATA_KEY_ALBUM)?.trim()
                ?.takeIf { it.isNotEmpty() }
            ?: cachedArtist

        val durationMs = metadata?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L
        val positionMs = computePositionMs(playbackState, durationMs)
        val sourcePackage = controller?.packageName ?: lastPackage
        val sourceApp = sourcePackage?.let { resolveAppLabel(it) }
            ?: MotoMediaNotificationListener.lastMediaAppLabel

        return mapOf(
            "hasNotificationAccess" to hasAccess,
            "hasActiveSession" to (controller != null || cachedTitle != null),
            "playing" to isPlaying,
            "title" to metaTitle,
            "artist" to metaArtist,
            "durationMs" to durationMs,
            "positionMs" to positionMs,
            "sourceApp" to sourceApp,
        )
    }

    private fun computePositionMs(state: PlaybackState?, durationMs: Long): Long {
        if (state == null) return 0L
        var pos = state.position
        if (state.state == PlaybackState.STATE_PLAYING && state.lastPositionUpdateTime > 0) {
            val delta = SystemClock.elapsedRealtime() - state.lastPositionUpdateTime
            pos += (delta * state.playbackSpeed).toLong()
        }
        return if (durationMs > 0) pos.coerceIn(0L, durationMs) else pos.coerceAtLeast(0L)
    }

    private fun requestTransientAudioFocus() {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return
        try {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                null,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
            )
        } catch (_: Exception) {
        }
    }

    private fun updaterFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }

    private fun updaterApkFile(path: String?): File? {
        if (path.isNullOrBlank()) return null
        val root = File(cacheDir, "updates").canonicalFile
        val file = File(path).canonicalFile
        if (!file.exists() || !file.isFile || !file.name.endsWith(".apk", true)) return null
        if (!file.path.startsWith(root.path + File.separator)) return null
        return file
    }

    private fun signatureDigests(info: PackageInfo): List<String> {
        val signatures: Array<out Signature> =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signingInfo: SigningInfo? = info.signingInfo
                when {
                    signingInfo == null -> emptyArray<Signature>()
                    signingInfo.hasMultipleSigners() -> signingInfo.apkContentsSigners
                    else -> signingInfo.signingCertificateHistory
                }
            } else {
                @Suppress("DEPRECATION")
                info.signatures ?: emptyArray<Signature>()
            }
        return signatures.map { signature ->
            MessageDigest.getInstance("SHA-256")
                .digest(signature.toByteArray())
                .joinToString("") { "%02x".format(it.toInt() and 0xff) }
        }.distinct()
    }

    private fun packageInfoMap(info: PackageInfo): Map<String, Any> {
        val versionCode =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        return mapOf(
            "packageName" to info.packageName,
            "versionName" to (info.versionName ?: "").toString(),
            "versionCode" to versionCode,
            "signatureSha256" to signatureDigests(info),
        )
    }

    private fun openWazeNavigation(latitude: Double, longitude: Double): Boolean {
        if (!latitude.isFinite() || !longitude.isFinite()) return false
        if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
            return false
        }
        val uri = Uri.parse(
            "https://waze.com/ul?ll=$latitude,$longitude&navigate=yes",
        )
        val wazeIntent = Intent(Intent.ACTION_VIEW, uri).setPackage("com.waze")
        return try {
            startActivity(wazeIntent)
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri))
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun isAllowedExternalUrl(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        val uri = try {
            Uri.parse(url)
        } catch (_: Exception) {
            return false
        }
        if (uri.scheme?.lowercase() != "https" ||
            uri.host.isNullOrBlank() ||
            uri.userInfo != null
        ) {
            return false
        }
        val host = uri.host!!.lowercase()
        return host == "openstreetmap.org" ||
            host.endsWith(".openstreetmap.org") ||
            host == "openfreemap.org" ||
            host.endsWith(".openfreemap.org")
    }

    private fun resolveAppLabel(packageName: String): String {
        return try {
            val info = packageManager.getApplicationInfo(packageName, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            packageName
        }
    }
}
