import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/tun_service.dart';
import '../../theme/app_theme.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.onOpenServers,
    required this.onOpenAccounts,
    this.onOpenSettings,
  });

  final VpnController controller;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenAccounts;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final status = controller.status;
    final isConnected = status.isConnected;
    final isConnecting = status.isConnecting;

    final statusText = isConnected
        ? l10n.statusConnected
        : isConnecting
            ? l10n.statusConnecting
            : status.connectFailure.isNotEmpty
                ? l10n.statusError
                : l10n.statusDisconnected;

    final serverLabel = status.proxy?.countryName.isNotEmpty == true
        ? '${status.proxy!.countryName}${status.proxy!.cityName.isNotEmpty ? ' · ${status.proxy!.cityName}' : ''}'
        : status.selectionName.isNotEmpty
            ? status.selectionName
            : status.selection == 'fastest'
                ? l10n.autoBestServer
                : l10n.recommendedServer;

    final activeAccount = status.activeAccount;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: <Widget>[
              if (controller.availableUpdate != null &&
                  !controller.updateDismissed)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.system_update_alt_rounded,
                        color: AppTheme.emeraldLight,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.updateAvailableTitle(
                            controller.availableUpdate!.version,
                          ),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: controller.openAvailableUpdate,
                        child: Text(l10n.downloadUpdateAction),
                      ),
                      IconButton(
                        onPressed: controller.dismissUpdateBanner,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              if (!controller.coreReachable)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.cloud_off_rounded,
                        color: AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.coreOfflineBanner,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              if (controller.coreReachable &&
                  status.requiresFirefoxAccount &&
                  status.accountCount == 0 &&
                  activeAccount == null)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.person_add_alt_1_rounded,
                          color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.noAccountWarning,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: onOpenAccounts,
                        child: Text(l10n.signInAction),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Center(
                child: _PowerButton(
                  isConnected: isConnected,
                  isConnecting: isConnecting || controller.busy,
                  label:
                      isConnected ? l10n.disconnectAction : l10n.connectAction,
                  onPressed: controller.busy ? null : controller.togglePower,
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Column(
                  children: <Widget>[
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: Text(
                        statusText,
                        key: ValueKey<String>(statusText),
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: isConnected
                                  ? (isDark
                                      ? AppTheme.emeraldLight
                                      : AppTheme.emeraldDark)
                                  : isConnecting
                                      ? AppTheme.cyanNeon
                                      : status.connectFailure.isNotEmpty
                                          ? scheme.error
                                          : scheme.onSurface,
                              shadows: (isConnected || isConnecting) && isDark
                                  ? <Shadow>[
                                      Shadow(
                                        color: (isConnected
                                                ? AppTheme.emeraldLight
                                                : AppTheme.cyanNeon)
                                            .withAlpha(150),
                                        blurRadius: 18,
                                      ),
                                    ]
                                  : null,
                            ),
                      ),
                    ),
                    if (status.connectFailure.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        status.connectFailure,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _BackendModeCard(
                controller: controller,
                status: status,
                onOpenSettings: onOpenSettings,
              ),
              const SizedBox(height: 16),
              _ActiveServerCard(
                controller: controller,
                status: status,
                serverLabel: serverLabel,
                onOpenServers: onOpenServers,
              ),
              if (controller.bridge.isDesktop ||
                  status.systemProxySupported ||
                  status.tunSupported) ...<Widget>[
                const SizedBox(height: 16),
                _DesktopConnectionModeCard(
                  controller: controller,
                  status: status,
                ),
              ],
              if (status.requiresFirefoxAccount ||
                  activeAccount != null) ...<Widget>[
                const SizedBox(height: 16),
                _AccountQuotaCard(activeAccount: activeAccount),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PowerButton extends StatefulWidget {
  const _PowerButton({
    required this.isConnected,
    required this.isConnecting,
    required this.label,
    required this.onPressed,
  });

  final bool isConnected;
  final bool isConnecting;
  final String label;
  final VoidCallback? onPressed;

  @override
  State<_PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<_PowerButton>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _pulseController;
  late final AnimationController _burstController;
  late final AnimationController _breathController;

  bool get _allowInfiniteLoop =>
      !WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _syncAnimations(justConnected: false);
  }

  @override
  void didUpdateWidget(covariant _PowerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final justConnected = !oldWidget.isConnected && widget.isConnected;
    if (oldWidget.isConnected != widget.isConnected ||
        oldWidget.isConnecting != widget.isConnecting) {
      _syncAnimations(justConnected: justConnected);
    }
  }

  void _syncAnimations({required bool justConnected}) {
    if (widget.isConnecting) {
      _breathController.stop();
      if (_allowInfiniteLoop) {
        if (!_spinController.isAnimating) {
          _spinController.repeat();
        }
        if (!_pulseController.isAnimating) {
          _pulseController.repeat();
        }
      } else {
        _spinController.value = 0.35;
        _pulseController.value = 0.45;
      }
      return;
    }

    _spinController.stop();
    _pulseController.stop();

    if (widget.isConnected) {
      if (justConnected) {
        _burstController.forward(from: 0.0);
      }
      if (_allowInfiniteLoop) {
        if (!_breathController.isAnimating) {
          _breathController.repeat(reverse: true);
        }
      } else {
        _breathController.value = 0.65;
      }
    } else {
      _breathController.stop();
      _breathController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    _pulseController.dispose();
    _burstController.dispose();
    _breathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final isConnected = widget.isConnected;
    final isConnecting = widget.isConnecting;

    return Semantics(
      button: true,
      label: widget.label,
      child: SizedBox(
        width: 244,
        height: 244,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[
            _spinController,
            _pulseController,
            _burstController,
            _breathController,
          ]),
          builder: (BuildContext context, Widget? child) {
            final breath = Curves.easeInOutSine.transform(
              _breathController.value,
            );
            final glowBlur = 32.0 + (breath * 18.0);
            final glowSpread = 2.5 + (breath * 5.0);
            final outerAlpha = (85 + (breath * 55)).round().clamp(0, 255);

            return Stack(
              alignment: Alignment.center,
              children: <Widget>[
                // Radar/pulse concentric rings while connecting.
                if (isConnecting)
                  CustomPaint(
                    size: const Size(244, 244),
                    painter: _RadarPulsePainter(
                      progress: _pulseController.value,
                      primaryColor: AppTheme.cyanNeon,
                      secondaryColor: AppTheme.blueNeon,
                    ),
                  ),
                // One-shot shockwave ripple on connection success.
                if (_burstController.isAnimating ||
                    (_burstController.value > 0 && _burstController.value < 1))
                  CustomPaint(
                    size: const Size(244, 244),
                    painter: _ShockwaveBurstPainter(
                      progress: _burstController.value,
                      color: AppTheme.emeraldLight,
                    ),
                  ),
                // Rotating SweepGradient luminous arc while connecting.
                if (isConnecting)
                  CustomPaint(
                    size: const Size(192, 192),
                    painter: _ConnectingArcPainter(
                      rotation: _spinController.value * 2 * math.pi,
                      isDark: isDark,
                    ),
                  ),
                // Main circular power button.
                InkWell(
                  onTap: widget.onPressed,
                  customBorder: const CircleBorder(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 360),
                    curve: Curves.easeOutCubic,
                    width: 170,
                    height: 170,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: isConnected
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                AppTheme.emeraldLight,
                                AppTheme.cyanNeon,
                                Color(0xFF38BDF8),
                              ],
                            )
                          : isConnecting
                              ? const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    AppTheme.blueNeon,
                                    AppTheme.cyanNeon,
                                    Color(0xFF38BDF8),
                                  ],
                                )
                              : LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Colors.white.withAlpha(isDark ? 65 : 180),
                                    scheme.outline.withAlpha(140),
                                  ],
                                ),
                      boxShadow: isConnected
                          ? <BoxShadow>[
                              BoxShadow(
                                color: AppTheme.emeraldLight
                                    .withAlpha(outerAlpha),
                                blurRadius: glowBlur,
                                spreadRadius: glowSpread,
                              ),
                              BoxShadow(
                                color: AppTheme.cyanNeon.withAlpha(
                                  (outerAlpha * 0.85).round().clamp(0, 255),
                                ),
                                blurRadius: glowBlur + 18,
                                spreadRadius: glowSpread + 2,
                              ),
                            ]
                          : isConnecting
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: AppTheme.cyanNeon.withAlpha(110),
                                    blurRadius: 28,
                                    spreadRadius: 2,
                                  ),
                                  BoxShadow(
                                    color: AppTheme.blueNeon.withAlpha(90),
                                    blurRadius: 42,
                                    spreadRadius: 4,
                                  ),
                                ]
                              : <BoxShadow>[
                                  BoxShadow(
                                    color: Colors.black
                                        .withAlpha(isDark ? 95 : 22),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 360),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: isConnected
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  AppTheme.emeraldDark,
                                  Color(0xFF0891B2),
                                  AppTheme.emeraldPrimary,
                                ],
                              )
                            : isConnecting
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: <Color>[
                                      Color(0xFF1D4ED8),
                                      Color(0xFF0E7490),
                                      Color(0xFF0891B2),
                                    ],
                                  )
                                : LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: isDark
                                        ? const <Color>[
                                            Color(0xFF152542),
                                            Color(0xFF0D182C),
                                          ]
                                        : const <Color>[
                                            Color(0xFFFFFFFF),
                                            Color(0xFFE7F5EF),
                                          ],
                                  ),
                      ),
                      child: child,
                    ),
                  ),
                ),
              ],
            );
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (Widget child, Animation<double> anim) {
                  return ScaleTransition(
                    scale: anim,
                    child: FadeTransition(opacity: anim, child: child),
                  );
                },
                child: isConnecting
                    ? const Icon(
                        Icons.sync_rounded,
                        key: ValueKey<String>('connecting'),
                        size: 44,
                        color: Colors.white,
                      )
                    : Icon(
                        isConnected
                            ? Icons.verified_user_rounded
                            : Icons.power_settings_new_rounded,
                        key: ValueKey<String>(
                          isConnected ? 'connected' : 'idle',
                        ),
                        size: 46,
                        color: isConnected
                            ? Colors.white
                            : (isDark
                                ? AppTheme.cyanNeon
                                : AppTheme.emeraldDark),
                      ),
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: Text(
                  widget.label,
                  key: ValueKey<String>(widget.label),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: (isConnected || isConnecting)
                            ? Colors.white
                            : scheme.onSurface,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadarPulsePainter extends CustomPainter {
  const _RadarPulsePainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
  });

  final double progress;
  final Color primaryColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = size.width / 2;
    const minRadius = 84.0;

    for (var i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final eased = Curves.easeOut.transform(t);
      final radius = minRadius + (maxRadius - minRadius) * eased;
      final alpha = ((1.0 - eased) * 120).round().clamp(0, 255);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 - (eased * 1.2)
        ..color = (i == 0 ? primaryColor : secondaryColor).withAlpha(alpha);
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPulsePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

class _ConnectingArcPainter extends CustomPainter {
  const _ConnectingArcPainter({
    required this.rotation,
    required this.isDark,
  });

  final double rotation;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = size.center(Offset.zero);
    final radius = (size.width / 2) - 4;

    final sweep = SweepGradient(
      startAngle: 0.0,
      endAngle: 2 * math.pi,
      transform: GradientRotation(rotation),
      colors: <Color>[
        Colors.transparent,
        AppTheme.blueNeon.withAlpha(isDark ? 90 : 70),
        AppTheme.cyanNeon.withAlpha(235),
        AppTheme.emeraldLight,
        Colors.transparent,
      ],
      stops: const <double>[0.0, 0.45, 0.78, 0.94, 1.0],
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..shader = sweep.createShader(rect);

    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _ConnectingArcPainter oldDelegate) =>
      oldDelegate.rotation != rotation || oldDelegate.isDark != isDark;
}

class _ShockwaveBurstPainter extends CustomPainter {
  const _ShockwaveBurstPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final eased = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    final center = size.center(Offset.zero);
    final radius = 84.0 + ((size.width / 2 - 84.0) * eased);
    final alpha = ((1.0 - eased) * 195).round().clamp(0, 255);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0 * (1.0 - eased * 0.65)
      ..color = color.withAlpha(alpha);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _ShockwaveBurstPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _BackendModeCard extends StatelessWidget {
  const _BackendModeCard({
    required this.controller,
    required this.status,
    this.onOpenSettings,
  });

  final VpnController controller;
  final VpnStatus status;
  final VoidCallback? onOpenSettings;

  String _backendLabel(AppLocalizations l10n, String backend) {
    switch (backend) {
      case 'fastly':
        return l10n.backendModeFastly;
      case 'warp':
        return l10n.backendModeWarp;
      case 'worker':
        return l10n.backendModeWorker;
      default:
        return l10n.backendModeAuto;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode = status.connectionMode;
    final activeBackend = status.activeBackend;
    final isWarpMode = currentMode == 'warp' ||
        (currentMode == 'auto' && activeBackend == 'warp');
    final isWorkerMode = currentMode == 'worker' ||
        (currentMode == 'auto' && activeBackend == 'worker');
    final workerReady =
        status.workerConfigured || controller.settings.worker.isConfigured;
    final warpEndpoint = status.warpEndpoint.isNotEmpty
        ? status.warpEndpoint
        : (controller.lastWarpScan?.bestEndpoint ?? '');

    final modes = <({String id, String label, IconData icon})>[
      (
        id: 'auto',
        label: l10n.backendModeAuto,
        icon: Icons.auto_awesome_rounded,
      ),
      (
        id: 'fastly',
        label: l10n.backendModeFastly,
        icon: Icons.public_rounded,
      ),
      (
        id: 'warp',
        label: l10n.backendModeWarp,
        icon: Icons.bolt_rounded,
      ),
      (
        id: 'worker',
        label: l10n.backendModeWorker,
        icon: Icons.shield_rounded,
      ),
    ];

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.route_rounded,
                color: isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.backendModeSection,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (activeBackend.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: (isDark
                            ? AppTheme.cyanAccent
                            : AppTheme.emeraldPrimary)
                        .withAlpha(36),
                    border: Border.all(
                      color: (isDark
                              ? AppTheme.cyanNeon
                              : AppTheme.emeraldDark)
                          .withAlpha(110),
                    ),
                  ),
                  child: Text(
                    '${l10n.activeBackendLabel}: ${_backendLabel(l10n, activeBackend)}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: isDark
                              ? AppTheme.cyanNeon
                              : AppTheme.emeraldDeep,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final item in modes)
                _BackendModeChip(
                  label: item.label,
                  icon: item.icon,
                  selected: currentMode == item.id,
                  onTap: controller.busy
                      ? null
                      : () => controller.setBackendMode(item.id),
                ),
            ],
          ),
          if (isWarpMode) ...<Widget>[
            const Divider(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (warpEndpoint.isNotEmpty)
                  Text(
                    '${l10n.warpCurrentEndpointLabel}: $warpEndpoint',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? AppTheme.emeraldLight
                              : AppTheme.emeraldDeep,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                OutlinedButton.icon(
                  onPressed: controller.scanningWarp || controller.busy
                      ? null
                      : () => controller.scanWarpEndpoints(),
                  icon: controller.scanningWarp
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.radar_rounded, size: 17),
                  label: Text(
                    controller.scanningWarp
                        ? l10n.warpScanningLabel
                        : l10n.warpScanAction,
                  ),
                ),
              ],
            ),
            if (controller.lastWarpScan != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                controller.lastWarpScan!.ok
                    ? l10n.warpScanSuccess(
                        controller.lastWarpScan!.bestEndpoint,
                        controller.lastWarpScan!.bestLatencyMs,
                      )
                    : l10n.warpScanFailed,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: controller.lastWarpScan!.ok
                          ? (isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark)
                          : scheme.error,
                    ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              l10n.noAccountNotRequiredHint,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (isWorkerMode) ...<Widget>[
            const Divider(height: 22),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: (workerReady
                            ? AppTheme.emeraldPrimary
                            : AppTheme.warningAmber)
                        .withAlpha(36),
                  ),
                  child: Text(
                    workerReady
                        ? l10n.workerConfiguredBadge
                        : l10n.workerNotConfiguredBadge,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: workerReady
                              ? (isDark
                                  ? AppTheme.emeraldLight
                                  : AppTheme.emeraldDeep)
                              : AppTheme.warningAmber,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (controller.settings.worker.host.isNotEmpty)
                  Text(
                    controller.settings.worker.host,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                OutlinedButton.icon(
                  onPressed: controller.testingWorker || controller.busy
                      ? null
                      : () => controller.testWorker(),
                  icon: controller.testingWorker
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_check_rounded, size: 17),
                  label: Text(
                    controller.testingWorker
                        ? l10n.workerTestingLabel
                        : l10n.workerTestAction,
                  ),
                ),
                if (onOpenSettings != null)
                  TextButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: Text(l10n.workerConfigureAction),
                  ),
              ],
            ),
            if (controller.lastWorkerTest != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                controller.lastWorkerTest!.ok
                    ? l10n.workerTestPassed(
                        controller.lastWorkerTest!.ms,
                        controller.lastWorkerTest!.colo.isNotEmpty
                            ? controller.lastWorkerTest!.colo
                            : 'CF',
                      )
                    : (controller.lastWorkerTest!.error.isNotEmpty
                        ? controller.lastWorkerTest!.error
                        : l10n.workerTestFailed),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: controller.lastWorkerTest!.ok
                          ? (isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark)
                          : scheme.error,
                    ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              l10n.noAccountNotRequiredHint,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _BackendModeChip extends StatelessWidget {
  const _BackendModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: selected
                ? const LinearGradient(
                    colors: <Color>[
                      AppTheme.cyanAccent,
                      AppTheme.emeraldDark,
                    ],
                  )
                : null,
            color: selected
                ? null
                : (isDark
                    ? const Color(0xFF0A1426).withAlpha(185)
                    : scheme.surfaceContainerHighest),
            border: Border.all(
              color: selected
                  ? AppTheme.cyanNeon.withAlpha(190)
                  : (isDark
                      ? Colors.white.withAlpha(32)
                      : scheme.outlineVariant),
            ),
            boxShadow: selected && isDark
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppTheme.cyanAccent.withAlpha(95),
                      blurRadius: 12,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveServerCard extends StatelessWidget {
  const _ActiveServerCard({
    required this.controller,
    required this.status,
    required this.serverLabel,
    required this.onOpenServers,
  });

  final VpnController controller;
  final VpnStatus status;
  final String serverLabel;
  final VoidCallback onOpenServers;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final exitIp =
        status.exit?.ipv4.isNotEmpty == true ? status.exit!.ipv4 : '—';
    final protocol =
        (status.proxy?.transport ?? controller.settings.transport).toUpperCase();
    final downloadText = status.traffic != null
        ? _formatTraffic(
            status.traffic!.receivedBytes,
            status.traffic!.downloadRate,
          )
        : '—';
    final uploadText = status.traffic != null
        ? _formatTraffic(
            status.traffic!.sentBytes,
            status.traffic!.uploadRate,
          )
        : '—';

    final testButton = _GlowingCyanButton(
      label: l10n.testConnection,
      icon: Icons.speed_rounded,
      onPressed: controller.busy ? null : controller.runConnectionTest,
    );

    final testResultWidget = controller.lastConnectionTest != null
        ? Text(
            controller.lastConnectionTest!.ok
                ? '${l10n.connectionTestPassed} (${l10n.latencyMs(controller.lastConnectionTest!.latencyMs)})'
                : l10n.connectionTestFailed,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: controller.lastConnectionTest!.ok
                      ? (isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark)
                      : scheme.error,
                ),
          )
        : null;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final wide = constraints.maxWidth >= 560;
        return SurfaceCard(
          padding: const EdgeInsets.all(20),
          child: wide
              ? Column(
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // Start column: Exit IP + Download
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _MetricTile(
                                label: l10n.exitIpLabel,
                                value: exitIp,
                              ),
                              const SizedBox(height: 14),
                              _MetricTile(
                                label: l10n.downloadLabel,
                                value: downloadText,
                              ),
                            ],
                          ),
                        ),
                        // Middle column: Protocol + Upload
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _MetricTile(
                                label: l10n.protocolLabel,
                                value: protocol,
                              ),
                              const SizedBox(height: 14),
                              _MetricTile(
                                label: l10n.uploadLabel,
                                value: uploadText,
                              ),
                            ],
                          ),
                        ),
                        // End column: Active server selector
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: onOpenServers,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppTheme.cyanAccent.withAlpha(42),
                                      border: Border.all(
                                        color: AppTheme.cyanNeon.withAlpha(140),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.public_rounded,
                                      color: AppTheme.cyanNeon,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          l10n.activeServerLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          serverLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? AppTheme.emeraldLight
                                                    : AppTheme.emeraldDeep,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: <Widget>[
                        testButton,
                        if (testResultWidget != null) ...<Widget>[
                          const SizedBox(width: 14),
                          Expanded(child: testResultWidget),
                        ],
                      ],
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: onOpenServers,
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.cyanAccent.withAlpha(42),
                              border: Border.all(
                                color: AppTheme.cyanNeon.withAlpha(140),
                              ),
                            ),
                            child: const Icon(
                              Icons.public_rounded,
                              color: AppTheme.cyanNeon,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  l10n.activeServerLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                          color: scheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  serverLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? AppTheme.emeraldLight
                                            : AppTheme.emeraldDeep,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                    const Divider(height: 24),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _MetricTile(
                            label: l10n.exitIpLabel,
                            value: exitIp,
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: l10n.protocolLabel,
                            value: protocol,
                          ),
                        ),
                      ],
                    ),
                    if (status.traffic != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _MetricTile(
                              label: l10n.downloadLabel,
                              value: downloadText,
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: l10n.uploadLabel,
                              value: uploadText,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        testButton,
                        if (testResultWidget != null) testResultWidget,
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _GlowingCyanButton extends StatelessWidget {
  const _GlowingCyanButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: <Color>[AppTheme.cyanAccent, Color(0xFF0284C7)],
        ),
        boxShadow: isDark && onPressed != null
            ? <BoxShadow>[
                BoxShadow(
                  color: AppTheme.cyanNeon.withAlpha(110),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _DesktopConnectionModeCard extends StatelessWidget {
  const _DesktopConnectionModeCard({
    required this.controller,
    required this.status,
  });

  final VpnController controller;
  final VpnStatus status;

  Future<void> _selectMode(BuildContext context, String mode) async {
    final l10n = AppLocalizations.of(context);
    final result = await controller.setConnectionMode(mode);
    if (!context.mounted) return;
    if (result is TunServiceCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.tunInstallCancelled)),
      );
    } else if (result is TunServiceFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode =
        const <String>{'tun', 'set', 'clear'}.contains(status.systemProxy)
            ? status.systemProxy
            : 'clear';
    final tun = status.tun;
    final tunLabel = !tun.installed
        ? l10n.tunStatusNotInstalled
        : tun.isOn
            ? l10n.tunStatusActive
            : tun.isStarting
                ? l10n.tunStatusStarting
                : l10n.tunStatusOff;
    final tunColor = tun.isOn
        ? AppTheme.emeraldLight
        : tun.hasError
            ? scheme.error
            : scheme.onSurfaceVariant;

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lan_outlined, color: scheme.onSurfaceVariant, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.connectionModeSection,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                tunLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: tunColor,
                      fontWeight: FontWeight.w700,
                      shadows: tun.isOn && isDark
                          ? <Shadow>[
                              Shadow(
                                color: AppTheme.emeraldPrimary.withAlpha(140),
                                blurRadius: 12,
                              ),
                            ]
                          : null,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _ModeCapsuleBar(
                currentMode: currentMode,
                enabled: !controller.busy,
                tunLabel: l10n.modeTun,
                proxyLabel: l10n.modeSystemProxy,
                clearLabel: l10n.modeProxyOnly,
                onSelect: (String mode) => _selectMode(context, mode),
              ),
              if (!tun.installed)
                FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => _selectMode(context, 'tun'),
                  icon: const Icon(Icons.security_rounded, size: 18),
                  label: Text(l10n.installEnableTunAction),
                ),
            ],
          ),
          if (tun.hasError && tun.message.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              tun.message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.error),
            ),
          ],
          if (controller.tunInstallError != null &&
              controller.tunInstallError!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              controller.tunInstallError!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeCapsuleBar extends StatelessWidget {
  const _ModeCapsuleBar({
    required this.currentMode,
    required this.enabled,
    required this.tunLabel,
    required this.proxyLabel,
    required this.clearLabel,
    required this.onSelect,
  });

  final String currentMode;
  final bool enabled;
  final String tunLabel;
  final String proxyLabel;
  final String clearLabel;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final items = <({String id, String label})>[
      (id: 'tun', label: tunLabel),
      (id: 'set', label: proxyLabel),
      (id: 'clear', label: clearLabel),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A1426).withAlpha(190)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark ? Colors.white.withAlpha(32) : scheme.outlineVariant,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final item in items)
              _ModeCapsuleOption(
                label: item.label,
                selected: currentMode == item.id,
                isTun: item.id == 'tun',
                onTap: enabled ? () => onSelect(item.id) : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeCapsuleOption extends StatelessWidget {
  const _ModeCapsuleOption({
    required this.label,
    required this.selected,
    required this.isTun,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isTun;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: selected
                ? LinearGradient(
                    colors: isTun
                        ? const <Color>[
                            AppTheme.emeraldPrimary,
                            AppTheme.emeraldDark,
                          ]
                        : const <Color>[
                            AppTheme.cyanAccent,
                            Color(0xFF0284C7),
                          ],
                  )
                : null,
            boxShadow: selected && isDark
                ? <BoxShadow>[
                    BoxShadow(
                      color: (isTun
                              ? AppTheme.emeraldPrimary
                              : AppTheme.cyanAccent)
                          .withAlpha(110),
                      blurRadius: 14,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (selected && isTun) ...<Widget>[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountQuotaCard extends StatelessWidget {
  const _AccountQuotaCard({required this.activeAccount});

  final AccountItem? activeAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = activeAccount != null
        ? (activeAccount!.usedPercent / 100.0).clamp(0.0, 1.0)
        : 0.0;

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.shield_outlined,
                  color: scheme.onSurfaceVariant, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.accountQuotaLabel,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (activeAccount != null)
                Text(
                  l10n.usedPercentLabel(
                    activeAccount!.usedPercent.toStringAsFixed(0),
                  ),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 8,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                colors: <Color>[
                  AppTheme.goldAccent.withAlpha(isDark ? 190 : 140),
                  const Color(0xFFEAB308).withAlpha(isDark ? 185 : 135),
                  AppTheme.emeraldLight.withAlpha(isDark ? 185 : 145),
                ],
              ),
              boxShadow: isDark
                  ? <BoxShadow>[
                      BoxShadow(
                        color: AppTheme.goldAccent.withAlpha(65),
                        blurRadius: 10,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: progress > 0
                ? FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: progress,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(
                          colors: <Color>[
                            AppTheme.emeraldLight,
                            AppTheme.cyanNeon,
                          ],
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            activeAccount?.email.isNotEmpty == true
                ? activeAccount!.email
                : l10n.noAccountWarning,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _formatTraffic(int totalBytes, int rateBytesPerSec) {
  final total = _formatBytes(totalBytes);
  if (rateBytesPerSec > 0) {
    return '$total (${_formatBytes(rateBytesPerSec)}/s)';
  }
  return total;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final formatted = value >= 100 || unitIndex == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$formatted ${units[unitIndex]}';
}
