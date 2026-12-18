import 'package:flutter/material.dart';
import '../../../shared/widgets/zanate_images.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../../core/constants/zanate_colors.dart';
import '../../models/discord_forum_models.dart';
import 'forum_carrera_picker_dialog.dart';

class ForumServerRail extends StatefulWidget {
  final List<ForumServer> servers;
  final ForumServer activeServer;
  final Function(ForumServer) onSelectServer;
  final Function(ForumServer) onAddServer;
  final Function(ForumServer)? onRemoveServer;
  final bool showAddButton;

  const ForumServerRail({
    super.key,
    required this.servers,
    required this.activeServer,
    required this.onSelectServer,
    required this.onAddServer,
    this.onRemoveServer,
    this.showAddButton = true,
  });

  @override
  State<ForumServerRail> createState() => _ForumServerRailState();
}

class _ForumServerRailState extends State<ForumServerRail> {
  String? _pendingDeleteServerId;

  bool _canRemove(ForumServer server) {
    return widget.onRemoveServer != null &&
        server.id != 'general' &&
        !server.isGroups &&
        server.id != 'todas';
  }

  Future<void> _addServer(BuildContext context) async {
    setState(() => _pendingDeleteServerId = null);
    ForumServer? selectedServer;
    await ForumCarreraPickerDialog.show(
      context,
      existingServerIds: widget.servers.map((s) => s.id).toSet(),
      onServerSelected: (server) {
        selectedServer = server;
        widget.onAddServer(server);
      },
    );
    if (selectedServer != null) widget.onSelectServer(selectedServer!);
  }

  @override
  void didUpdateWidget(covariant ForumServerRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pendingDeleteServerId != null &&
        !widget.servers.any((s) => s.id == _pendingDeleteServerId)) {
      _pendingDeleteServerId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railBackground = isDark ? ZanateColors.darkBg : ZanateColors.surfaceBg;

    final visibleServers = <ForumServer>[];
    for (final server in widget.servers) {
      if (!server.isGroups &&
          !visibleServers.any((item) => item.id == server.id)) {
        visibleServers.add(server);
      }
    }

    return Container(
      width: 68,
      color: railBackground,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final server in visibleServers.reversed)
                    _buildServerItem(server),
                ],
              ),
            ),
            if (widget.showAddButton)
              Padding(
                padding: const EdgeInsets.only(bottom: 14, top: 8),
                child: Tooltip(
                  message: 'Agregar servidor',
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: Material(
                      color: ZanateColors.card(isDark),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        onTap: () => _addServer(context),
                        borderRadius: BorderRadius.circular(16),
                        child: Center(
                          child: PhosphorIcon(
                            PhosphorIconsRegular.plus,
                            size: 20,
                            color: isDark
                                ? Colors.white
                                : ZanateColors.zanateDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildServerItem(ForumServer server) {
    final isPendingDelete = _pendingDeleteServerId == server.id;
    final canRemove = _canRemove(server);

    final button = _ServerButton(
      server: server,
      isSelected: server.id == widget.activeServer.id,
      isPendingDelete: isPendingDelete,
      onTap: () {
        if (isPendingDelete) {
          widget.onRemoveServer?.call(server);
          setState(() => _pendingDeleteServerId = null);
          return;
        }
        if (_pendingDeleteServerId != null) {
          setState(() => _pendingDeleteServerId = null);
        }
        widget.onSelectServer(server);
      },
      onLongPress: canRemove
          ? () => setState(() => _pendingDeleteServerId = server.id)
          : null,
    );

    if (!isPendingDelete) return button;

    return TapRegion(
      onTapOutside: (_) {
        if (mounted) {
          setState(() => _pendingDeleteServerId = null);
        }
      },
      child: button,
    );
  }
}

class _ServerButton extends StatelessWidget {
  final ForumServer server;
  final bool isSelected;
  final bool isPendingDelete;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ServerButton({
    required this.server,
    required this.isSelected,
    required this.isPendingDelete,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg =
        isDark ? ZanateColors.zanateEyeYellow : ZanateColors.zanateBlack;
    final inactiveBg = ZanateColors.surface(isDark);
    final activeFg =
        isDark ? ZanateColors.zanateBlack : Colors.white;
    final inactiveFg = ZanateColors.textSecondary(isDark);
    final logoAsset = server.resolvedLogoAsset;
    final hasLogo = logoAsset != null && logoAsset.isNotEmpty;

    final containerBg = hasLogo
        ? ZanateColors.card(isDark)
        : (isSelected ? activeBg : inactiveBg);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Tooltip(
        message: server.name.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim(),
        preferBelow: false,
        triggerMode: TooltipTriggerMode.manual,
        child: SizedBox(
          height: 48,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Píldora indicadora izquierda
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: isSelected ? 4 : 0,
                height: isSelected ? 28 : 0,
                decoration: BoxDecoration(
                  color: isDark
                      ? ZanateColors.zanateEyeYellow
                      : ZanateColors.zanateBlack,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(4),
                    bottomRight: Radius.circular(4),
                  ),
                ),
              ),
              // Ícono o escudo de facultad en formato squircle 48x48px
              Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: containerBg,
                    // Activo se expande a forma ligeramente más cuadrada (14px), inactivo más redondeado (20px)
                    borderRadius: BorderRadius.circular(isSelected ? 14 : 20),
                    border: hasLogo && isSelected
                        ? Border.all(
                            color: activeBg,
                            width: 2,
                          )
                        : null,
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: activeBg.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onTap,
                      onLongPress: onLongPress,
                      borderRadius: BorderRadius.circular(isSelected ? 14 : 20),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Center(
                            child: hasLogo
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      isSelected ? 12 : 18,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Image.asset(
                                        logoAsset,
                                        width: 36,
                                        height: 36,
                                        cacheWidth: resolveImageCacheExtent(
                                          context,
                                          36,
                                        ),
                                        fit: BoxFit.contain,
                                        errorBuilder:
                                            (context, error, stackTrace) =>
                                                Icon(
                                                  server.icon,
                                                  size: 22,
                                                  color: isSelected
                                                      ? activeFg
                                                      : inactiveFg,
                                                ),
                                      ),
                                    ),
                                  )
                                : Icon(
                                    server.icon,
                                    size: 22,
                                    color: isSelected ? activeFg : inactiveFg,
                                  ),
                          ),
                          if (isPendingDelete)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                isSelected ? 14 : 20,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.45),
                                      Colors.black.withValues(alpha: 0.78),
                                    ],
                                  ),
                                ),
                                child: const Center(
                                  child: Icon(
                                    PhosphorIconsFill.trash,
                                    size: 21,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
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
