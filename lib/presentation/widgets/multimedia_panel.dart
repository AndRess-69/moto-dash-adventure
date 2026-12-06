import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../providers/media_player_provider.dart';
import 'adventure_panel.dart';

class MultimediaPanel extends ConsumerWidget {
  const MultimediaPanel({
    super.key,
    this.expanded = false,
    this.dashboard = false,
    this.onOpenExpanded,
    this.onClose,
  });

  final bool expanded;
  final bool dashboard;
  final VoidCallback? onOpenExpanded;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(mediaPlayerProvider);
    final controller = ref.read(mediaPlayerProvider.notifier);

    if (dashboard) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AdventureColors.graphiteLight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AdventureColors.cyan.withValues(alpha: 0.14),
          ),
        ),
        child: _DashboardMediaLayout(
          player: player,
          controller: controller,
          onOpenExpanded: onOpenExpanded,
          onClose: onClose,
        ),
      );
    }

    final title = expanded ? 'MULTIMEDIA' : 'MÚSICA';

    return AdventurePanel(
      title: title,
      trailing: player.isExternalControl
          ? const SizedBox.shrink()
          : const SizedBox.shrink(),
      padding: EdgeInsets.all(expanded ? 12 : 8),
      child: expanded
          ? _ExpandedLayout(player: player, controller: controller)
          : _CompactLayout(player: player, controller: controller),
    );
  }
}

/// Tarjeta compacta de música para DASH cuando hay audio activo.
class _DashboardMediaLayout extends StatelessWidget {
  const _DashboardMediaLayout({
    required this.player,
    required this.controller,
    this.onOpenExpanded,
    this.onClose,
  });

  final MediaPlayerState player;
  final MediaPlayerController controller;
  final VoidCallback? onOpenExpanded;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final width = constraints.maxWidth;
        final scale = (height / 185).clamp(0.42, 1.0);
        final compact = height < 140 || width < 280;
        final artSize = math.min(height * 0.56, 76 * scale).clamp(34.0, 76.0);
        final padding = (compact ? 8.0 : 14.0) * scale.clamp(0.6, 1.0);
        final titleSize = (21 * scale).clamp(12.0, 21.0);
        final artistSize = (13 * scale).clamp(9.0, 13.0);
        final controlSize = (42 * scale).clamp(28.0, 42.0);
        final playSize = (50 * scale).clamp(32.0, 50.0);
        final controlGap = (10 * scale).clamp(5.0, 10.0);
        final needsAccessPrompt =
            player.isExternalControl && !player.hasNotificationAccess;

        return Padding(
          padding: EdgeInsets.all(padding),
          child: Row(
            children: [
              GestureDetector(
                onTap: onOpenExpanded,
                child: SizedBox(
                  width: artSize,
                  height: artSize,
                  child: const _AlbumArt(),
                ),
              ),
              SizedBox(width: (compact ? 8 : 14) * scale.clamp(0.6, 1.0)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          player.playing
                              ? Icons.graphic_eq
                              : Icons.pause_circle_outline,
                          size: (14 * scale).clamp(9.0, 14.0),
                          color: AdventureColors.cyan,
                        ),
                        SizedBox(width: 5 * scale),
                        Expanded(
                          child: Text(
                            player.playing
                                ? (player.sourceApp?.isNotEmpty == true
                                      ? player.sourceApp!.toUpperCase()
                                      : 'REPRODUCIENDO')
                                : (player.connected
                                      ? 'EN PAUSA'
                                      : 'SIN REPRODUCCIÓN'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AdventureColors.cyan,
                              fontFamily: 'BarlowCondensed',
                              fontSize: (12 * scale).clamp(7.0, 12.0),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        if (needsAccessPrompt)
                          Semantics(
                            button: true,
                            label: 'Activar acceso a notificaciones',
                            child: InkWell(
                              onTap: controller.openNotificationAccessSettings,
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  Icons.notifications_active_outlined,
                                  size: (16 * scale).clamp(11.0, 16.0),
                                  color: AdventureColors.orange,
                                ),
                              ),
                            ),
                          ),
                        if (onClose != null)
                          Semantics(
                            button: true,
                            label: 'Ocultar tarjeta de música',
                            child: InkWell(
                              onTap: onClose,
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  Icons.close,
                                  size: (16 * scale).clamp(11.0, 16.0),
                                  color: AdventureColors.muted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 2 * scale),
                    Text(
                      player.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AdventureColors.white,
                        fontFamily: 'BarlowCondensed',
                        fontSize: titleSize,
                        height: 1.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      player.track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AdventureColors.soft,
                        fontFamily: 'Barlow',
                        fontSize: artistSize,
                      ),
                    ),
                    if (needsAccessPrompt && height > 125) ...[
                      SizedBox(height: 3 * scale),
                      InkWell(
                        onTap: controller.openNotificationAccessSettings,
                        borderRadius: BorderRadius.circular(6),
                        child: Text(
                          'Toca para activar título de canción',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AdventureColors.orange,
                            fontSize: (10 * scale).clamp(8.0, 10.0),
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: (compact ? 4 : 8) * scale.clamp(0.6, 1.0)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ControlButton(
                            icon: Icons.skip_previous,
                            onPressed: player.connected
                                ? () => unawaited(controller.previous())
                                : null,
                            size: controlSize,
                            tooltip: 'Canción anterior',
                          ),
                          SizedBox(width: controlGap),
                          _PlayButton(
                            playing: player.playing,
                            onPressed: player.connected
                                ? () => unawaited(controller.togglePlay())
                                : null,
                            size: playSize,
                          ),
                          SizedBox(width: controlGap),
                          _ControlButton(
                            icon: Icons.skip_next,
                            onPressed: player.connected
                                ? () => unawaited(controller.next())
                                : null,
                            size: controlSize,
                            tooltip: 'Canción siguiente',
                          ),
                          if (width > 240 && onOpenExpanded != null) ...[
                            SizedBox(width: controlGap),
                            _ControlButton(
                              icon: Icons.keyboard_arrow_up,
                              onPressed: onOpenExpanded!,
                              size: (controlSize * 0.85).clamp(28.0, 38.0),
                              tooltip: 'Abrir controles multimedia',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CompactLayout extends StatelessWidget {
  const _CompactLayout({required this.player, required this.controller});

  final MediaPlayerState player;
  final MediaPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mini = constraints.maxHeight < 190;
        if (mini) {
          return _MiniLayout(player: player, controller: controller);
        }
        return _CompactVertical(
          player: player,
          controller: controller,
          tight: constraints.maxHeight < 270 || constraints.maxWidth < 190,
        );
      },
    );
  }
}

/// Música compacta para el lateral derecho de DASH.
class _CompactVertical extends StatelessWidget {
  const _CompactVertical({
    required this.player,
    required this.controller,
    required this.tight,
  });

  final MediaPlayerState player;
  final MediaPlayerController controller;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final artSize = (constraints.maxWidth * 0.32).clamp(34.0, 78.0);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: artSize,
                  height: artSize,
                  child: const _AlbumArt(),
                ),
                SizedBox(width: tight ? 7 : 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.music_note,
                            size: tight ? 10 : 12,
                            color: AdventureColors.cyan,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              player.track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AdventureColors.white,
                                fontSize: tight ? 11 : 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        player.track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AdventureColors.muted,
                          fontSize: tight ? 8 : 9,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: tight ? 7 : 10),
            _Progress(player: player, compact: tight),
            SizedBox(height: tight ? 7 : 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: _Controls(
                player: player,
                controller: controller,
                compact: true,
              ),
            ),
            SizedBox(height: tight ? 5 : 8),
            _ConnectionStatus(connected: player.connected, compact: true),
          ],
        );
      },
    );
  }
}

/// Reproductor mínimo horizontal para paneles con poca altura.
class _MiniLayout extends StatelessWidget {
  const _MiniLayout({required this.player, required this.controller});

  final MediaPlayerState player;
  final MediaPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 4, child: Center(child: const _AlbumArt())),
        const SizedBox(width: 8),
        Expanded(
          flex: 7,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.music_note,
                    size: 10,
                    color: AdventureColors.cyan,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      player.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdventureColors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                player.track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AdventureColors.muted,
                  fontSize: 8,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 5),
              _Progress(player: player, compact: true),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: _Controls(
                  player: player,
                  controller: controller,
                  compact: true,
                ),
              ),
              const SizedBox(height: 4),
              _ConnectionStatus(connected: player.connected, compact: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// Panel completo de MEDIA: carátula, metadatos, progreso y controles grandes.
class _ExpandedLayout extends StatelessWidget {
  const _ExpandedLayout({required this.player, required this.controller});

  final MediaPlayerState player;
  final MediaPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dense = constraints.maxHeight < 330 || constraints.maxWidth < 330;
        final artLimit = math
            .min(constraints.maxWidth * 0.72, constraints.maxHeight * 0.38)
            .clamp(52.0, 220.0);
        return Column(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: artLimit,
                    maxHeight: artLimit,
                  ),
                  child: const _AlbumArt(),
                ),
              ),
            ),
            SizedBox(height: dense ? 6 : 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.music_note,
                  size: 14,
                  color: AdventureColors.cyan,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    player.track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AdventureColors.white,
                      fontSize: dense ? 16 : 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              player.track.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AdventureColors.iceBlue,
                fontSize: dense ? 10 : 12,
                letterSpacing: 0.6,
              ),
            ),
            SizedBox(height: dense ? 8 : 16),
            _Progress(player: player, compact: dense),
            SizedBox(height: dense ? 8 : 16),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: _Controls(
                player: player,
                controller: controller,
                large: !dense,
              ),
            ),
            SizedBox(height: dense ? 6 : 12),
            _ConnectionStatus(
              connected: player.connected,
              compact: dense,
              isExternalControl: player.isExternalControl,
              hasNotificationAccess: player.hasNotificationAccess,
              sourceApp: player.sourceApp,
            ),
            if (!dense &&
                player.isExternalControl &&
                !player.hasNotificationAccess) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: controller.openNotificationAccessSettings,
                icon: const Icon(
                  Icons.notifications_active_outlined,
                  size: 14,
                  color: AdventureColors.cyan,
                ),
                label: const Text(
                  'Activar lectura de Spotify / YouTube Music',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AdventureColors.cyan,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  backgroundColor: AdventureColors.greenDark.withValues(
                    alpha: 0.7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ] else if (!dense && !player.isExternalControl) ...[
              const SizedBox(height: 8),
              const Text(
                'Sin reproducción activa',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AdventureColors.muted, fontSize: 8),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _AlbumArt extends StatelessWidget {
  const _AlbumArt();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AdventureColors.cyan.withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: const Center(
          child: Icon(Icons.music_note, color: AdventureColors.muted, size: 42),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.player, this.compact = false});

  final MediaPlayerState player;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: compact ? 3 : 5,
            child: LinearProgressIndicator(
              value: player.progress,
              backgroundColor: AdventureColors.graphite,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AdventureColors.cyan,
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 3 : 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _formatDuration(player.position),
              style: TextStyle(
                color: AdventureColors.muted,
                fontSize: compact ? 7 : 8,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              _formatDuration(player.track.duration),
              style: TextStyle(
                color: AdventureColors.muted,
                fontSize: compact ? 7 : 8,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.player,
    required this.controller,
    this.large = false,
    this.compact = false,
  });

  final MediaPlayerState player;
  final MediaPlayerController controller;
  final bool large;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 30.0 : (large ? 48.0 : 40.0);
    final playSize = compact ? 40.0 : (large ? 62.0 : 52.0);
    final gap = compact ? 5.0 : (large ? 18.0 : 14.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _ControlButton(
          icon: Icons.skip_previous,
          onPressed: player.connected
              ? () => unawaited(controller.previous())
              : null,
          size: size,
          tooltip: 'Canción anterior',
        ),
        SizedBox(width: gap),
        _PlayButton(
          playing: player.playing,
          onPressed: player.connected
              ? () => unawaited(controller.togglePlay())
              : null,
          size: playSize,
        ),
        SizedBox(width: gap),
        _ControlButton(
          icon: Icons.skip_next,
          onPressed: player.connected
              ? () => unawaited(controller.next())
              : null,
          size: size,
          tooltip: 'Canción siguiente',
        ),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.onPressed,
    required this.size,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: size * 0.5),
        color: AdventureColors.iceBlue,
        style: IconButton.styleFrom(
          backgroundColor: AdventureColors.graphite,
          side: BorderSide(
            color: AdventureColors.iceBlue.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.playing,
    required this.onPressed,
    required this.size,
  });

  final bool playing;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [AdventureColors.cyan, AdventureColors.iceBlue],
          ),
          boxShadow: [
            BoxShadow(
              color: AdventureColors.cyan.withValues(alpha: 0.35),
              blurRadius: 16,
            ),
          ],
        ),
        child: IconButton(
          onPressed: onPressed,
          tooltip: playing ? 'Pausar' : 'Reproducir',
          icon: Icon(
            playing ? Icons.pause : Icons.play_arrow,
            size: size * 0.5,
            color: AdventureColors.graphite,
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({
    required this.connected,
    this.compact = false,
    this.isExternalControl = false,
    this.hasNotificationAccess = false,
    this.sourceApp,
  });

  final bool connected;
  final bool compact;
  final bool isExternalControl;
  final bool hasNotificationAccess;
  final String? sourceApp;

  @override
  Widget build(BuildContext context) {
    final color = connected ? AdventureColors.cyan : AdventureColors.orange;
    final dotSize = compact ? 6.0 : 7.0;
    final label = isExternalControl
        ? (hasNotificationAccess
              ? (sourceApp != null && sourceApp!.isNotEmpty
                    ? 'CONECTADO · $sourceApp'
                    : 'SESIÓN ANDROID ACTIVA')
              : 'CONTROL DIRECTO ANDROID')
        : (compact
              ? (connected ? 'CONECTADO' : 'SIN AUDIO REAL')
              : (connected ? 'CONECTADO' : 'SIN AUDIO ACTIVO'));
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: dotSize,
          height: dotSize,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
            ],
          ),
        ),
        SizedBox(width: compact ? 4 : 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: compact ? 7 : 8,
              fontWeight: FontWeight.w700,
              letterSpacing: compact ? 0.4 : 1,
            ),
          ),
        ),
      ],
    );
  }
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
