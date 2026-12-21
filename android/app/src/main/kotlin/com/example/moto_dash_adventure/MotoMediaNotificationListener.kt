package com.example.moto_dash_adventure

import android.app.Notification
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Servicio requerido por Android para que MediaSessionManager pueda consultar
 * sesiones activas de Spotify, YouTube Music u otros reproductores externos,
 * y respaldar metadatos desde notificaciones multimedia activas.
 *
 * También mantiene una instantánea de las notificaciones visibles para el panel
 * del dashboard y ejecuta únicamente acciones que la app de origen expone.
 */
class MotoMediaNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        refreshSnapshot()
        scanActiveNotifications()
        notifyNotificationsChanged()
        onSessionSignal?.invoke()
    }

    override fun onListenerDisconnected() {
        if (instance === this) {
            instance = null
            cachedNotifications = emptyList()
            whatsappPending = emptyList()
            notifyNotificationsChanged()
        }
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
            cachedNotifications = emptyList()
            whatsappPending = emptyList()
            notifyNotificationsChanged()
        }
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        refreshSnapshot()
        notifyNotificationsChanged()
        extractMediaFromSbn(sbn)
        extractWhatsappFromSbn(sbn)
        onSessionSignal?.invoke()
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        if (sbn != null && sbn.packageName == lastMediaPackage &&
            !hasActiveMediaNotification(sbn.packageName)
        ) {
            clearLastMedia()
        }
        removeWhatsappFromSbn(sbn)
        refreshSnapshot()
        notifyNotificationsChanged()
        onSessionSignal?.invoke()
    }

    private fun refreshSnapshot() {
        cachedNotifications = try {
            activeNotifications
                ?.mapNotNull { buildNotificationMap(it) }
                ?.sortedByDescending { (it["postTime"] as? Number)?.toLong() ?: 0L }
                ?.take(MAX_NOTIFICATIONS)
                ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun buildNotificationMap(sbn: StatusBarNotification): Map<String, Any?>? {
        val notification = sbn.notification ?: return null
        if (sbn.packageName == packageName) return null
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return null

        val category = mapCategory(notification)
        if (category == "media") return null

        val extras = notification.extras ?: Bundle.EMPTY
        val title = firstNonBlank(
            extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString(),
            extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString(),
            extras.getCharSequence(Notification.EXTRA_SUMMARY_TEXT)?.toString(),
        )
        val text = firstNonBlank(
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
            extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                ?.joinToString(" · ") { it.toString() },
        )

        if (title == null && text == null) return null

        val actions = notification.actions?.toList().orEmpty()
        val canReply = actions.any { it.remoteInputs?.isNotEmpty() == true }
        val canMarkAsRead = actions.any { isMarkReadAction(it) }

        return mapOf(
            "id" to sbn.key,
            "packageName" to sbn.packageName,
            "appName" to resolveLabel(sbn.packageName),
            "title" to title,
            "text" to text,
            "postTime" to sbn.postTime,
            "isRead" to false,
            "canReply" to canReply,
            "canMarkAsRead" to canMarkAsRead,
            "canOpen" to (notification.contentIntent != null),
            "category" to category,
        )
    }

    private fun mapCategory(notification: Notification): String {
        return when (notification.category) {
            Notification.CATEGORY_MISSED_CALL -> "missed_call"
            Notification.CATEGORY_CALL -> "call"
            Notification.CATEGORY_MESSAGE,
            Notification.CATEGORY_EMAIL,
            Notification.CATEGORY_SOCIAL,
            Notification.CATEGORY_EVENT,
            -> "message"
            Notification.CATEGORY_NAVIGATION -> "navigation"
            Notification.CATEGORY_TRANSPORT -> "media"
            Notification.CATEGORY_SYSTEM,
            Notification.CATEGORY_SERVICE,
            Notification.CATEGORY_PROGRESS,
            -> "system"
            else -> when {
                notification.category == Notification.CATEGORY_ALARM -> "system"
                else -> "system"
            }
        }
    }

    private fun isMarkReadAction(action: Notification.Action): Boolean {
        val title = action.title?.toString()?.trim()?.lowercase() ?: return false
        if (title.isEmpty()) return false
        val mark = title.contains("marcar") || title.contains("mark")
        val read = title.contains("leíd") || title.contains("leid") ||
            title.contains("read") || title == "leer"
        return mark && read
    }

    private fun notifyNotificationsChanged() {
        onNotificationSignal?.invoke()
    }

    private fun findActiveNotification(key: String): StatusBarNotification? {
        return try {
            activeNotifications?.firstOrNull { it.key == key }
        } catch (_: Exception) {
            null
        }
    }

    private fun scanActiveNotifications() {
        try {
            val active = activeNotifications ?: return
            for (sbn in active) {
                if (extractMediaFromSbn(sbn)) return
            }
        } catch (_: Exception) {
        }
    }

    private fun hasActiveMediaNotification(packageName: String): Boolean {
        return try {
            activeNotifications?.any { sbn ->
                sbn.packageName == packageName && isMediaNotification(sbn.notification)
            } == true
        } catch (_: Exception) {
            false
        }
    }

    private fun isMediaNotification(notification: Notification?): Boolean {
        val extras = notification?.extras ?: return false
        return extras.containsKey(Notification.EXTRA_MEDIA_SESSION) ||
            notification.category == Notification.CATEGORY_TRANSPORT
    }

    private fun clearLastMedia() {
        lastMediaTitle = null
        lastMediaArtist = null
        lastMediaPackage = null
        lastMediaAppLabel = null
    }

    private fun extractMediaFromSbn(sbn: StatusBarNotification?): Boolean {
        val notification = sbn?.notification ?: return false
        if (!isMediaNotification(notification)) return false
        val extras = notification.extras ?: return false

        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim()
        val artist = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()
            ?: extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim()

        if (!title.isNullOrEmpty()) {
            lastMediaTitle = title
            lastMediaArtist = artist
            lastMediaPackage = sbn.packageName
            lastMediaAppLabel = resolveLabel(sbn.packageName)
            return true
        }
        return false
    }

    private fun extractWhatsappFromSbn(sbn: StatusBarNotification?) {
        if (!whatsappIntegrationEnabled) return
        val notification = sbn?.notification ?: return
        if (sbn.packageName != WHATSAPP_PACKAGE) return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = notification.extras ?: Bundle.EMPTY
        val sender = firstNonBlankValue(
            extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString(),
            extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString(),
            extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
        )
        val content = firstNonBlankValue(
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                ?.joinToString(" · ") { it.toString() },
        )
        if (sender.isNullOrBlank() && content.isNullOrBlank()) return
        val message = mapOf(
            "id" to sbn.key,
            "sender" to (sender ?: "WhatsApp"),
            "content" to content,
            "contentAvailable" to (content != null),
            "postTime" to sbn.postTime,
        )
        whatsappPending = (
            listOf(message) + whatsappPending.filterNot { it["id"] == sbn.key }
        ).take(MAX_WHATSAPP_MESSAGES)
    }

    private fun removeWhatsappFromSbn(sbn: StatusBarNotification?) {
        val key = sbn?.key ?: return
        whatsappPending = whatsappPending.filterNot { it["id"] == key }
    }

    private fun scanWhatsappActiveNotifications() {
        try {
            val active = activeNotifications ?: return
            for (sbn in active) {
                extractWhatsappFromSbn(sbn)
            }
        } catch (_: Exception) {
        }
    }

    private fun resolveLabel(pkg: String): String {
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            pkg
        }
    }

    private fun firstNonBlank(vararg values: String?): String? {
        return values.firstOrNull { !it.isNullOrBlank() }?.trim()
    }

    companion object {
        private const val MAX_NOTIFICATIONS = 30
        private const val WHATSAPP_PACKAGE = "com.whatsapp"
        private const val MAX_WHATSAPP_MESSAGES = 8

        @Volatile
        private var instance: MotoMediaNotificationListener? = null

        @Volatile
        private var cachedNotifications: List<Map<String, Any?>> = emptyList()

        @Volatile
        private var whatsappIntegrationEnabled = false

        @Volatile
        private var whatsappPending: List<Map<String, Any?>> = emptyList()

        @Volatile
        var onSessionSignal: (() -> Unit)? = null

        @Volatile
        var onNotificationSignal: (() -> Unit)? = null

        @Volatile
        var lastMediaTitle: String? = null

        @Volatile
        var lastMediaArtist: String? = null

        @Volatile
        var lastMediaPackage: String? = null

        @Volatile
        var lastMediaAppLabel: String? = null

        fun setWhatsappIntegration(enabled: Boolean) {
            whatsappIntegrationEnabled = enabled
            if (enabled) {
                instance?.scanWhatsappActiveNotifications()
            } else {
                whatsappPending = emptyList()
            }
        }

        fun getWhatsappMessages(): List<Map<String, Any?>> {
            if (!whatsappIntegrationEnabled) return emptyList()
            instance?.scanWhatsappActiveNotifications()
            return whatsappPending
        }

        fun removeWhatsappMessage(id: String): Boolean {
            val before = whatsappPending.size
            whatsappPending = whatsappPending.filterNot { it["id"] == id }
            return whatsappPending.size != before
        }

        fun clearWhatsappMessages() {
            whatsappPending = emptyList()
        }

        private fun firstNonBlankValue(vararg values: String?): String? {
            return values.firstOrNull { !it.isNullOrBlank() }?.trim()
        }

        fun currentSnapshot(): List<Map<String, Any?>> {
            instance?.refreshSnapshot()
            return cachedNotifications
        }

        fun dismiss(context: Context, key: String): Boolean {
            val service = instance ?: return false
            return try {
                service.cancelNotification(key)
                service.refreshSnapshot()
                service.notifyNotificationsChanged()
                true
            } catch (_: Exception) {
                false
            }
        }

        fun markAsRead(context: Context, key: String): Boolean {
            val service = instance ?: return false
            val notification = service.findActiveNotification(key)?.notification ?: return false
            val action = notification.actions
                ?.firstOrNull { service.isMarkReadAction(it) }
                ?: return false
            return try {
                action.actionIntent.send()
                service.refreshSnapshot()
                service.notifyNotificationsChanged()
                true
            } catch (_: PendingIntent.CanceledException) {
                false
            } catch (_: Exception) {
                false
            }
        }

        fun open(context: Context, key: String): Boolean {
            val service = instance ?: return false
            val notification = service.findActiveNotification(key)?.notification ?: return false
            val intent = notification.contentIntent ?: return false
            return try {
                intent.send()
                true
            } catch (_: PendingIntent.CanceledException) {
                false
            } catch (_: Exception) {
                false
            }
        }

        fun reply(context: Context, key: String, message: String): Boolean {
            val service = instance ?: return false
            val notification = service.findActiveNotification(key)?.notification ?: return false
            val actions = notification.actions ?: return false
            for (action in actions) {
                val remoteInputs = action.remoteInputs ?: continue
                if (remoteInputs.isEmpty()) continue
                val results = Bundle()
                for (input in remoteInputs) {
                    results.putCharSequence(input.resultKey, message)
                }
                val intent = Intent()
                RemoteInput.addResultsToIntent(remoteInputs, intent, results)
                return try {
                    action.actionIntent.send(context, 0, intent)
                    true
                } catch (_: PendingIntent.CanceledException) {
                    false
                } catch (_: Exception) {
                    false
                }
            }
            return false
        }
    }
}
