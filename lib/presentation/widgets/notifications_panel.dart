import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/platform_provider.dart';
import '../../core/theme/adventure_colors.dart';
import '../../domain/models/notification_item.dart';
import '../providers/notification_providers.dart';
import '../providers/service_providers.dart';
import '../providers/dashboard_providers.dart';
import 'adventure_panel.dart';

class NotificationsPanel extends ConsumerStatefulWidget {
  const NotificationsPanel({super.key});

  @override
  ConsumerState<NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends ConsumerState<NotificationsPanel>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationAccessProvider);
      unawaited(ref.read(notificationControllerProvider).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final platform = ref.watch(platformProvider);
    final isAndroid = platform == AppPlatform.android;
    final feed = ref.watch(notificationFeedProvider);
    final access = ref.watch(notificationAccessProvider).asData?.value;
    final controller = ref.read(notificationControllerProvider);
    final safety = ref.watch(notificationSafetyProvider);
    final items = feed.asData?.value ?? const <NotificationItem>[];
    final hasAccess = !isAndroid || access == true;

    Widget content;
    if (isAndroid && access == null) {
      content = const Center(
        child: CircularProgressIndicator(color: AdventureColors.cyan),
      );
    } else if (isAndroid && !hasAccess) {
      content = _NotificationAccessPrompt(
        onTap: () async {
          await controller.openAccessSettings();
          ref.invalidate(notificationAccessProvider);
        },
      );
    } else {
      content = feed.when(
        data: (value) => value.isEmpty
            ? Center(
                child: Text(
                  'SIN NOTIFICACIONES',
                  style: const TextStyle(
                    color: AdventureColors.muted,
                    fontSize: 8,
                    letterSpacing: 1,
                  ),
                ),
              )
            : _NotificationList(
                items: value,
                controller: controller,
                actionsAllowed: safety.actionsAllowed,
              ),
        loading: () => const Center(
          child: CircularProgressIndicator(color: AdventureColors.cyan),
        ),
        error: (error, _) => _NotificationError(
          error: error,
          isAndroid: isAndroid,
          onRetry: () {
            ref.invalidate(notificationAccessProvider);
            unawaited(controller.refresh());
          },
        ),
      );
    }

    return AdventurePanel(
      title: 'NOTIFICACIONES',
      trailing: _NotificationBadge(
        items: items,
        isAndroid: isAndroid,
        hasAccess: hasAccess,
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Expanded(child: content),
          if (isAndroid &&
              hasAccess &&
              items.isNotEmpty &&
              !safety.actionsAllowed)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                safety.reason,
                style: const TextStyle(
                  color: AdventureColors.orange,
                  fontSize: 8,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NotificationBadge extends StatelessWidget {
  const _NotificationBadge({
    required this.items,
    required this.isAndroid,
    required this.hasAccess,
  });

  final List<NotificationItem> items;
  final bool isAndroid;
  final bool hasAccess;

  @override
  Widget build(BuildContext context) {
    final unread = items.where((item) => !item.isRead).length;
    final String label;
    if (!isAndroid) {
      label = 'NO DISPONIBLE';
    } else if (!hasAccess) {
      label = 'SIN ACCESO';
    } else {
      label = unread > 0 ? 'ANDROID · $unread' : 'ANDROID';
    }
    return StatusBadge(label: label);
  }
}

class _NotificationAccessPrompt extends StatelessWidget {
  const _NotificationAccessPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.notifications_off_outlined,
            color: AdventureColors.orange,
            size: 24,
          ),
          const SizedBox(height: 6),
          const Text(
            'ACCESO A NOTIFICACIONES',
            style: TextStyle(
              color: AdventureColors.soft,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AdventureColors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AdventureColors.orange.withValues(alpha: 0.55),
                ),
              ),
              child: const Text(
                'ACTIVAR ACCESO',
                style: TextStyle(
                  color: AdventureColors.orange,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationError extends StatelessWidget {
  const _NotificationError({
    required this.error,
    required this.isAndroid,
    required this.onRetry,
  });

  final Object error;
  final bool isAndroid;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isAndroid
                ? 'No se pudieron leer las notificaciones.'
                : 'Notificaciones no disponibles en esta plataforma.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AdventureColors.orange, fontSize: 9),
          ),
          if (isAndroid) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: onRetry,
              child: const Text(
                'REINTENTAR',
                style: TextStyle(
                  color: AdventureColors.cyan,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationList extends StatelessWidget {
  const _NotificationList({
    required this.items,
    required this.controller,
    required this.actionsAllowed,
  });

  final List<NotificationItem> items;
  final NotificationController controller;
  final bool actionsAllowed;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 5),
      itemBuilder: (context, index) {
        return _NotificationTile(
          item: items[index],
          controller: controller,
          actionsAllowed: actionsAllowed,
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.controller,
    required this.actionsAllowed,
  });

  final NotificationItem item;
  final NotificationController controller;
  final bool actionsAllowed;

  @override
  Widget build(BuildContext context) {
    final color = _appColor(item);
    final unread = !item.isRead;
    final canMarkRead = actionsAllowed && unread && item.canMarkAsRead;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: actionsAllowed && canMarkRead ? () => _markRead(context) : null,
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: unread
                ? AdventureColors.cyan.withValues(alpha: 0.06)
                : AdventureColors.graphite.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: unread
                  ? AdventureColors.cyan.withValues(alpha: 0.28)
                  : AdventureColors.graphiteLight,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Icon(_appIcon(item), size: 14, color: color),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (unread) ...[
                          Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              color: AdventureColors.cyan,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            item.contactName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AdventureColors.white,
                              fontSize: 10,
                              fontWeight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatTime(item.receivedAt),
                          style: const TextStyle(
                            color: AdventureColors.muted,
                            fontSize: 7,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                    if (item.preview != null && item.preview!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.preview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdventureColors.iceBlue,
                          fontSize: 8,
                          height: 1.25,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _sourceLabel(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AdventureColors.muted,
                              fontSize: 6,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        if (canMarkRead)
                          _MiniAction(
                            icon: Icons.mark_email_read_outlined,
                            tooltip: 'Marcar como leída',
                            onTap: () => _markRead(context),
                          ),
                        if (actionsAllowed && item.canReply)
                          _MiniAction(
                            icon: Icons.reply,
                            tooltip: 'Responder',
                            onTap: () => _reply(context),
                          ),
                        if (actionsAllowed && item.canOpen)
                          _MiniAction(
                            icon: Icons.open_in_new,
                            tooltip: 'Abrir app de origen',
                            onTap: () => _openNotification(context),
                          ),
                        if (actionsAllowed)
                          _MiniAction(
                            icon: Icons.close,
                            tooltip: 'Descartar notificación',
                            onTap: () => _dismiss(context),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _blocked(BuildContext context) {
    if (controller.actionsAllowed) return false;
    _showMessage(context, 'Acción bloqueada: ${controller.blockReason}');
    return true;
  }

  Future<void> _markRead(BuildContext context) async {
    if (_blocked(context)) return;
    final marked = await controller.markAsRead(item.id);
    if (!context.mounted || marked) return;
    if (!controller.actionsAllowed) {
      _blocked(context);
      return;
    }
    _showMessage(
      context,
      'Esta notificación no ofrece una acción para marcarse como leída.',
    );
  }

  Future<void> _dismiss(BuildContext context) async {
    if (_blocked(context)) return;
    final dismissed = await controller.dismiss(item.id);
    if (!context.mounted || dismissed) return;
    if (!controller.actionsAllowed) {
      _blocked(context);
      return;
    }
    _showMessage(context, 'No se pudo descartar la notificación.');
  }

  Future<void> _openNotification(BuildContext context) async {
    if (_blocked(context)) return;
    final opened = await controller.openNotification(item.id);
    if (!context.mounted || opened) return;
    if (!controller.actionsAllowed) {
      _blocked(context);
      return;
    }
    _showMessage(context, 'No se pudo abrir la app de origen.');
  }

  Future<void> _reply(BuildContext context) async {
    if (_blocked(context)) return;
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _QuickReplyDialog(appName: item.appName),
    );
    if (text == null || text.trim().isEmpty) return;
    if (!context.mounted) return;
    if (_blocked(context)) return;
    final replied = await controller.reply(item.id, text.trim());
    if (!context.mounted || replied) return;
    if (!controller.actionsAllowed) {
      _blocked(context);
      return;
    }
    _showMessage(
      context,
      'La app de origen no expone una acción de respuesta compatible.',
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontSize: 11)),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

class _QuickReplyDialog extends ConsumerWidget {
  const _QuickReplyDialog({required this.appName});
  final String appName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safety = ref.watch(notificationSafetyProvider);
    if (!safety.actionsAllowed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
    }
    return AlertDialog(
      backgroundColor: AdventureColors.graphiteLight,
      title: Text(
        'Respuesta rápida · $appName',
        style: const TextStyle(color: AdventureColors.white, fontSize: 14),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final text in const [
            'Voy en camino.',
            'Te llamo luego.',
            'Ahora no puedo responder.',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: safety.actionsAllowed
                      ? () => Navigator.pop(context, text)
                      : null,
                  child: Text(text),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
      ],
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 14,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(icon, size: 13, color: AdventureColors.iceBlue),
        ),
      ),
    );
  }
}

String _sourceLabel(NotificationItem item) {
  final parts = <String>[item.appName, ?_categoryLabel(item.category)];
  return parts.join(' · ');
}

String? _categoryLabel(String category) {
  return switch (category) {
    'missed_call' => 'LLAMADA PERDIDA',
    'call' => 'LLAMADA',
    'message' => 'MENSAJE',
    'navigation' => 'NAVEGACIÓN',
    'media' => 'MULTIMEDIA',
    'system' => 'SISTEMA',
    _ => null,
  };
}

IconData _appIcon(NotificationItem item) {
  return switch (item.category) {
    'missed_call' => Icons.phone_missed,
    'call' => Icons.phone_in_talk,
    'message' => Icons.chat_bubble,
    'navigation' => Icons.navigation,
    'media' => Icons.play_circle,
    'system' => Icons.settings,
    _ => switch (item.appId) {
      'whatsapp' => Icons.chat_bubble,
      'sms' => Icons.sms,
      'phone' => Icons.phone_missed,
      'maps' => Icons.map,
      'system' => Icons.settings,
      _ => Icons.notifications,
    },
  };
}

Color _appColor(NotificationItem item) {
  if (item.category == 'missed_call') return AdventureColors.orange;
  return switch (item.appId) {
    'whatsapp' => AdventureColors.cyan,
    'sms' => AdventureColors.iceBlue,
    'phone' => AdventureColors.orange,
    'system' => AdventureColors.muted,
    _ => AdventureColors.cyan,
  };
}

String _formatTime(DateTime time) {
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
