import 'dart:async';
import 'package:flutter/material.dart';
import '../config/connectivity_service.dart';
import '../theme/app_colors.dart';

/// Wraps [MaterialApp]'s root navigator child to display a floating top banner
/// whenever internet connectivity drops, and a brief confirmation when it
/// recovers.
///
/// Overlaid in a [Stack] rather than wrapping the child in a [Column] so the
/// underlying route layout (including native views like
/// `RouteNavigationScreen`) never resizes or shifts.
class ConnectivityBannerOverlay extends StatefulWidget {
  final Widget child;

  const ConnectivityBannerOverlay({super.key, required this.child});

  @override
  State<ConnectivityBannerOverlay> createState() =>
      _ConnectivityBannerOverlayState();
}

class _ConnectivityBannerOverlayState extends State<ConnectivityBannerOverlay> {
  bool _online = ConnectivityService.isOnline.value;
  bool _showRestored = false;
  bool _dismissedWhileOffline = false;
  Timer? _restoredTimer;

  @override
  void initState() {
    super.initState();
    ConnectivityService.isOnline.addListener(_onConnectivityChanged);
  }

  @override
  void dispose() {
    ConnectivityService.isOnline.removeListener(_onConnectivityChanged);
    _restoredTimer?.cancel();
    super.dispose();
  }

  void _onConnectivityChanged() {
    final nextOnline = ConnectivityService.isOnline.value;
    if (nextOnline == _online) return;
    _restoredTimer?.cancel();

    if (!nextOnline) {
      setState(() {
        _online = false;
        _showRestored = false;
        _dismissedWhileOffline = false;
      });
    } else {
      setState(() {
        _online = true;
        _showRestored = true;
        _dismissedWhileOffline = false;
      });
      // Confirmación de reconexión: se mantiene ~3 s y luego se oculta sola.
      // Sin conexión, el aviso rojo se queda fijo (no usa este temporizador).
      _restoredTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showRestored = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = (!_online && !_dismissedWhileOffline) || _showRestored;
    final topPadding = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        widget.child,
        Positioned(
          top: topPadding + 8,
          left: 14,
          right: 14,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, -1.4),
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: _BannerCard(
                  online: _online,
                  onRetry: ConnectivityService.verificarAhora,
                  onDismiss: _online
                      ? () => setState(() => _showRestored = false)
                      : () => setState(() => _dismissedWhileOffline = true),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  final bool online;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const _BannerCard({
    required this.online,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final accent = online ? AppColors.success : AppColors.error;
    final bg = AppColors.surfaceAlt(context);
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return Material(
      color: bg,
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Icon(
              online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              color: accent,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    online
                        ? 'Conexión a internet restablecida'
                        : 'Sin conexión a internet',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  if (!online)
                    Text(
                      'Algunas acciones no están disponibles',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mutedColor, fontSize: 11.5),
                    ),
                ],
              ),
            ),
            if (!online)
              ValueListenableBuilder<bool>(
                valueListenable: ConnectivityService.checking,
                builder: (_, checking, _) => checking
                    ? const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : TextButton(
                        onPressed: onRetry,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.accentFg(context),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Reintentar',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
              ),
            Semantics(
              button: true,
              label: 'Ocultar aviso',
              child: InkWell(
                onTap: onDismiss,
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Icon(Icons.close, size: 18, color: mutedColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact pill showing whether the app is currently online or offline.
/// Tapping triggers an immediate reachability re-check.
class ConnectivityStatusPill extends StatelessWidget {
  final bool onDarkBackground;

  const ConnectivityStatusPill({super.key, this.onDarkBackground = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectivityService.isOnline,
      builder: (context, online, _) {
        final color = online ? AppColors.success : AppColors.error;
        final bg = onDarkBackground
            ? Colors.black.withValues(alpha: 0.55)
            : color.withValues(alpha: 0.14);
        final textColor = onDarkBackground ? Colors.white : color;

        return Material(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: ConnectivityService.verificarAhora,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                    size: 14,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    online ? 'En línea' : 'Sin conexión',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: ConnectivityService.checking,
                    builder: (_, checking, _) {
                      if (!checking || online) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: color,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Slim top status strip showing live internet state. When online it appears
/// for a few seconds ([_onlineVisibleDuration]) as a confirmation and then
/// hides so it doesn't clutter the UI; while offline it stays pinned so the
/// user always knows why network actions are unavailable.
class ConnectivityStatusBar extends StatefulWidget {
  const ConnectivityStatusBar({super.key});

  @override
  State<ConnectivityStatusBar> createState() => _ConnectivityStatusBarState();
}

class _ConnectivityStatusBarState extends State<ConnectivityStatusBar> {
  /// How long the "connected" confirmation stays visible before auto-hiding.
  static const _onlineVisibleDuration = Duration(seconds: 3);

  bool _online = ConnectivityService.isOnline.value;
  bool _visible = ConnectivityService.isOnline.value;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    ConnectivityService.isOnline.addListener(_onConnectivityChanged);
    // Al abrir la app en línea, la confirmación se muestra solo unos segundos.
    if (_online) _scheduleHide();
  }

  @override
  void dispose() {
    ConnectivityService.isOnline.removeListener(_onConnectivityChanged);
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onConnectivityChanged() {
    final nextOnline = ConnectivityService.isOnline.value;
    if (nextOnline == _online) return;
    _hideTimer?.cancel();
    setState(() {
      _online = nextOnline;
      _visible = true;
    });
    // En línea se oculta sola; sin conexión se queda fija.
    if (_online) _scheduleHide();
  }

  void _scheduleHide() {
    _hideTimer = Timer(_onlineVisibleDuration, () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = _online ? AppColors.success : AppColors.error;
    final textColor = AppColors.text(context);

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: !_visible
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
              child: Material(
                color: color.withValues(alpha: _online ? 0.1 : 0.16),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: ConnectivityService.verificarAhora,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: color.withValues(alpha: _online ? 0.35 : 0.55),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          _online
                              ? Icons.wifi_rounded
                              : Icons.wifi_off_rounded,
                          size: 15,
                          color: color,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _online
                                ? 'Conectado a internet'
                                : 'Sin conexión a internet',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _online ? textColor : color,
                            ),
                          ),
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: ConnectivityService.checking,
                          builder: (_, checking, _) {
                            if (checking) {
                              return SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: color,
                                ),
                              );
                            }
                            return Text(
                              _online ? 'En línea' : 'Reintentar',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
