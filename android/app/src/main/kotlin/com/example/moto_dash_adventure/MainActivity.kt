package com.example.moto_dash_adventure

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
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
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val deviceChannelName = "moto_dash_adventure/device"
    private val mediaMethodChannelName = "moto_dash_adventure/media"
    private val mediaEventChannelName = "moto_dash_adventure/media_events"
    private val notificationMethodChannelName = "moto_dash_adventure/notifications"
    private val notificationEventChannelName = "moto_dash_adventure/notifications_events"
    private val bluetoothMethodChannelName = "moto_dash_adventure/bluetooth"
    private val bluetoothEventChannelName = "moto_dash_adventure/bluetooth_events"
    private val bluetoothPermissionRequestCode = 4107

    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaEventSink: EventChannel.EventSink? = null
    private var notificationEventSink: EventChannel.EventSink? = null
    private var bluetoothEventSink: EventChannel.EventSink? = null
    private var pendingBluetoothPermissionResult: MethodChannel.Result? = null
    private var mediaSessionManager: MediaSessionManager? = null
    private var activeController: MediaController? = null
    private var activeSessionsListener: MediaSessionManager.OnActiveSessionsChangedListener? = null
    private var lastPlaybackPlaying = false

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
        refreshSessionBinding()
        emitCurrentMediaState()
        emitNotifications()
        emitBluetoothStatus()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(positionTicker)
        mainHandler.removeCallbacks(bluetoothTicker)
        detachMediaListeners()
        notificationEventSink = null
        bluetoothEventSink = null
        pendingBluetoothPermissionResult = null
        MotoMediaNotificationListener.onNotificationSignal = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                        startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                        result.success(null)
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
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        startActivity(intent)
                        result.success(null)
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
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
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
                    startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(null)
                }
                "openAppSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName"),
                    )
                    startActivity(intent)
                    result.success(null)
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

    private fun isNotificationAccessGranted(): Boolean {
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val component = ComponentName(applicationContext, MotoMediaNotificationListener::class.java)
        return enabledListeners.contains(component.flattenToString()) ||
            enabledListeners.contains(component.flattenToShortString())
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
            host == "carto.com" ||
            host.endsWith(".carto.com")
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
