import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../shared/widgets/zanate_images.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../core/constants/zanate_colors.dart';
import '../../core/utils/responsive.dart';
import '../forum/screens/forum_screen.dart';
import '../groups/screens/groups_screen.dart';
import '../marketplace/marketplace_theme.dart';
import '../marketplace/screens/marketplace_screen.dart';
import '../map/screens/campus_map_screen.dart';
import '../rules/screens/rules_screen.dart';

/// Permite que las pantallas hijas abran un `Drawer` en el `Scaffold` raíz de
/// `AppShell`, manteniéndolo en primer plano sobre la cabecera y la navbar.
class AppShellDrawerScope extends InheritedWidget {
  final void Function(WidgetBuilder builder) openDrawer;
  final VoidCallback closeDrawer;
  final VoidCallback notifyDrawerChanged;
  final bool Function() isDrawerOpen;

  const AppShellDrawerScope({
    super.key,
    required this.openDrawer,
    required this.closeDrawer,
    required this.notifyDrawerChanged,
    required this.isDrawerOpen,
    required super.child,
  });

  static AppShellDrawerScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppShellDrawerScope>();
  }

  @override
  bool updateShouldNotify(AppShellDrawerScope oldWidget) => false;
}

class AppShell extends StatefulWidget {
  final StatefulNavigationShell? navigationShell;
  final String activeAlias;
  final Function(String newAlias) onAliasChanged;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const AppShell({
    super.key,
    this.navigationShell,
    required this.activeAlias,
    required this.onAliasChanged,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ValueNotifier<bool> _showMobileTopBar = ValueNotifier<bool>(true);
  final ValueNotifier<int> _drawerTick = ValueNotifier<int>(0);
  final Set<int> _visitedTabs = {0};
  WidgetBuilder? _mobileDrawerBuilder;
  bool _isMobileDrawerOpen = false;

  final List<FocusNode> _desktopTabFocusNodes = List.generate(
    4,
    (index) => FocusNode(debugLabel: 'Desktop tab $index'),
  );

  @override
  void dispose() {
    _showMobileTopBar.dispose();
    _drawerTick.dispose();
    for (final focusNode in _desktopTabFocusNodes) {
      focusNode.dispose();
    }
    super.dispose();
  }

  int get _activeNavIndex => widget.navigationShell != null
      ? widget.navigationShell!.currentIndex
      : _navigationIndexForScreen(_currentIndex);

  void _openMobileDrawer(WidgetBuilder builder) {
    setState(() {
      _mobileDrawerBuilder = builder;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scaffoldKey.currentState?.openDrawer();
      }
    });
  }

  void _closeMobileDrawer() {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      _scaffoldKey.currentState?.closeDrawer();
    }
  }

  void _notifyMobileDrawerChanged() {
    if (!_isMobileDrawerOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isMobileDrawerOpen) {
        _drawerTick.value++;
      }
    });
  }

  bool _isMobileDrawerCurrentlyOpen() =>
      _scaffoldKey.currentState?.isDrawerOpen == true;

  void _selectTab(int navIndex) {
    _showMobileTopBar.value = true;
    _closeMobileDrawer();
    final shell = widget.navigationShell;
    if (shell != null) {
      shell.goBranch(
        navIndex,
        initialLocation: navIndex == shell.currentIndex,
      );
      return;
    }

    final screenIndex = _screenIndexForNavigation(navIndex);
    if (_currentIndex != screenIndex || !_visitedTabs.contains(screenIndex)) {
      setState(() {
        _currentIndex = screenIndex;
        _visitedTabs.add(screenIndex);
      });
    }
  }

  void _selectDesktopTab(int tabIndex) {
    _selectTab(tabIndex);
    _desktopTabFocusNodes[tabIndex].requestFocus();
  }

  KeyEventResult _handleDesktopTabKey(int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final nextIndex = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight =>
        (index + 1) % _desktopTabFocusNodes.length,
      LogicalKeyboardKey.arrowLeft =>
        (index - 1 + _desktopTabFocusNodes.length) %
            _desktopTabFocusNodes.length,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => _desktopTabFocusNodes.length - 1,
      LogicalKeyboardKey.enter || LogicalKeyboardKey.space => index,
      _ => null,
    };

    if (nextIndex == null) return KeyEventResult.ignored;

    _selectDesktopTab(nextIndex);
    return KeyEventResult.handled;
  }

  void _navigateToRules() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RulesScreen()));
  }

  void _showDisclaimerModal() {
    showDialog(
      context: context,
      requestFocus: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = ZanateColors.card(isDark);
        final titleColor = ZanateColors.textPrimary(isDark);
        final bodyColor = ZanateColors.textSecondary(isDark);
        return AlertDialog(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: ZanateColors.border(isDark),
            ),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: ZanateColors.zanateEyeYellow.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      PhosphorIconsFill.info,
                      color: isDark
                          ? ZanateColors.zanateEyeYellow
                          : ZanateColors.zanateBlack,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Aviso Comunitario',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: ZanateColors.zanateEyeYellow,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ],
          ),
          content: Text(
            'Comunidad Universitaria es una plataforma estudiantil colaborativa, autónoma y sin fines de lucro. No representa formalmente a la administración ni a las autoridades de la Universidad de San Carlos de Guatemala. Los datos académicos, pensums y directorios son informativos y compartidos entre compañeros.',
            style: TextStyle(fontSize: 13.5, height: 1.45, color: bodyColor),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: titleColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                _navigateToRules();
              },
              child: const Text(
                'Ver Normas Completas',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            ElevatedButton(
              autofocus: true,
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? ZanateColors.zanateEyeYellow
                    : ZanateColors.zanateBlack,
                foregroundColor: isDark
                    ? ZanateColors.zanateBlack
                    : Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'Entendido',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMobile = Responsive.isMobile(context);

    final brandTitle = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 4,
        vertical: 2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildBrandMark(context),
          const SizedBox(width: 10),
          Text(
            'Zanate',
            style: GoogleFonts.croissantOne(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: ZanateColors.textPrimary(widget.isDarkMode),
            ),
          ),
        ],
      ),
    );

    final mobileFab = isMobile ? _buildContextualFloatingActionButton() : null;

    return Scaffold(
      key: _scaffoldKey,
      extendBody: isMobile,
      drawer: isMobile && _mobileDrawerBuilder != null
          ? ValueListenableBuilder<int>(
              valueListenable: _drawerTick,
              builder: (drawerContext, _, _) =>
                  _mobileDrawerBuilder!(drawerContext),
            )
          : null,
      onDrawerChanged: (isOpen) {
        _isMobileDrawerOpen = isOpen;
        if (!isOpen && _mobileDrawerBuilder != null && mounted) {
          setState(() {
            _mobileDrawerBuilder = null;
          });
        }
      },
      appBar: isMobile
          ? null
          : AppBar(
              toolbarHeight: 58,
              elevation: 0,
              backgroundColor: ZanateColors.card(widget.isDarkMode),
              shape: Border(
                bottom: BorderSide(
                  color: ZanateColors.border(widget.isDarkMode),
                  width: 0.8,
                ),
              ),
              titleSpacing: 16,
              title: Row(
                children: [
                  InkWell(
                    onTap: _showDisclaimerModal,
                    borderRadius: BorderRadius.circular(8),
                    child: brandTitle,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FocusTraversalGroup(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Semantics(
                            container: true,
                            explicitChildNodes: true,
                            role: SemanticsRole.tabBar,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildNavTab(
                                  index: 0,
                                  label: 'Foro',
                                  activeIcon: PhosphorIconsFill.chatsCircle,
                                  inactiveIcon:
                                      PhosphorIconsRegular.chatsCircle,
                                ),
                                const SizedBox(width: 6),
                                _buildNavTab(
                                  index: 1,
                                  label: 'Grupos',
                                  activeIcon: PhosphorIconsFill.usersThree,
                                  inactiveIcon:
                                      PhosphorIconsRegular.usersThree,
                                ),
                                const SizedBox(width: 6),
                                _buildNavTab(
                                  index: 2,
                                  label: 'Mapa',
                                  activeIcon: PhosphorIconsFill.mapTrifold,
                                  inactiveIcon:
                                      PhosphorIconsRegular.mapTrifold,
                                ),
                                const SizedBox(width: 6),
                                _buildNavTab(
                                  index: 3,
                                  label: 'Marketplace',
                                  activeIcon: PhosphorIconsFill.shoppingBag,
                                  inactiveIcon:
                                      PhosphorIconsRegular.shoppingBag,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      body: AppShellDrawerScope(
        openDrawer: _openMobileDrawer,
        closeDrawer: _closeMobileDrawer,
        notifyDrawerChanged: _notifyMobileDrawerChanged,
        isDrawerOpen: _isMobileDrawerCurrentlyOpen,
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (!isMobile || _isMobileDrawerOpen) return false;
          if (notification.metrics.axis != Axis.vertical) return false;

          if (notification is ScrollUpdateNotification) {
            final dy = notification.scrollDelta ?? 0;
            if (dy > 2 && notification.metrics.pixels > 20) {
              if (_showMobileTopBar.value) {
                _showMobileTopBar.value = false;
              }
            } else if (dy < -2) {
              if (!_showMobileTopBar.value) {
                _showMobileTopBar.value = true;
              }
            }
            if (notification.metrics.pixels <= 10 && !_showMobileTopBar.value) {
              _showMobileTopBar.value = true;
            }
          } else if (notification is UserScrollNotification) {
            if (notification.direction == ScrollDirection.reverse &&
                _showMobileTopBar.value &&
                notification.metrics.pixels > 20) {
              _showMobileTopBar.value = false;
            } else if (notification.direction == ScrollDirection.forward &&
                !_showMobileTopBar.value) {
              _showMobileTopBar.value = true;
            }
          }
          return false;
        },
        child: isMobile
            ? Column(
                children: [
                  ColoredBox(
                    color: ZanateColors.card(widget.isDarkMode),
                    child: SafeArea(
                      bottom: false,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _showMobileTopBar,
                        child: _buildMobileHeader(theme),
                        builder: (context, showBars, child) {
                          return _MobileCollapsibleBar(
                            visible: showBars,
                            hiddenOffset: const Offset(0, -1),
                            collapseLayoutHeight: true,
                            child: child!,
                          );
                        },
                      ),
                    ),
                  ),
                  Expanded(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _showMobileTopBar,
                      child: RepaintBoundary(
                        child: widget.navigationShell ?? _buildIndexedStack(isMobile),
                      ),
                      builder: (context, showBars, child) {
                        final mq = MediaQuery.of(context).removePadding(
                          removeTop: true,
                        );
                        return MediaQuery(
                          data: mq.copyWith(
                            padding: mq.padding.copyWith(
                              bottom:
                                  mq.padding.bottom + (showBars ? 60.0 : 0.0),
                            ),
                          ),
                          child: child!,
                        );
                      },
                    ),
                  ),
                ],
              )
            : RepaintBoundary(
                child: widget.navigationShell ?? _buildIndexedStack(isMobile),
              ),
        ),
      ),
      floatingActionButton: mobileFab == null
          ? null
          : ValueListenableBuilder<bool>(
              valueListenable: _showMobileTopBar,
              child: mobileFab,
              builder: (_, showBars, child) =>
                  showBars ? child! : const SizedBox.shrink(),
            ),
      bottomNavigationBar: !isMobile
          ? null
          : ValueListenableBuilder<bool>(
              valueListenable: _showMobileTopBar,
              child: Container(
                decoration: BoxDecoration(
                  color: ZanateColors.card(widget.isDarkMode),
                  border: Border(
                    top: BorderSide(
                      color: ZanateColors.border(widget.isDarkMode),
                      width: 0.8,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 60,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildBottomNavItem(
                          navIndex: 0,
                          label: 'Foro',
                          activeIcon: PhosphorIconsFill.chatsCircle,
                          inactiveIcon: PhosphorIconsRegular.chatsCircle,
                        ),
                        _buildBottomNavItem(
                          navIndex: 1,
                          label: 'Grupos',
                          activeIcon: PhosphorIconsFill.usersThree,
                          inactiveIcon: PhosphorIconsRegular.usersThree,
                        ),
                        _buildBottomNavItem(
                          navIndex: 2,
                          label: 'Mapa',
                          activeIcon: PhosphorIconsFill.mapTrifold,
                          inactiveIcon: PhosphorIconsRegular.mapTrifold,
                        ),
                        _buildBottomNavItem(
                          navIndex: 3,
                          label: 'Marketplace',
                          activeIcon: PhosphorIconsFill.shoppingBag,
                          inactiveIcon: PhosphorIconsRegular.shoppingBag,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              builder: (context, showBars, child) {
                return _MobileCollapsibleBar(
                  visible: showBars,
                  hiddenOffset: const Offset(0, 1),
                  collapseLayoutHeight: false,
                  child: child!,
                );
              },
            ),
    );
  }

  Widget _buildBottomNavItem({
    required int navIndex,
    required String label,
    required IconData activeIcon,
    required IconData inactiveIcon,
  }) {
    final isSelected = _activeNavIndex == navIndex;
    final isDark = widget.isDarkMode;

    final activeColor = isDark
        ? ZanateColors.zanateEyeYellow
        : ZanateColors.zanateBlack;
    final inactiveColor = ZanateColors.textMuted(isDark);

    return Semantics(
      label: label,
      selected: isSelected,
      button: true,
      child: InkWell(
        onTap: () => _selectTab(navIndex),
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? ZanateColors.zanateEyeYellow.withValues(alpha: 0.22)
                    : ZanateColors.zanateEyeYellow.withValues(alpha: 0.28))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: PhosphorIcon(
            isSelected ? activeIcon : inactiveIcon,
            size: 24,
            color: isSelected ? activeColor : inactiveColor,
          ),
        ),
      ),
    );
  }

  int _screenIndexForNavigation(int navigationIndex) {
    return const [0, 2, 3, 1][navigationIndex];
  }

  int _navigationIndexForScreen(int screenIndex) {
    return switch (screenIndex) {
      0 => 0,
      2 => 1,
      3 => 2,
      1 => 3,
      _ => 0,
    };
  }

  Widget _buildMobileHeader(ThemeData theme) {
    final isDark = widget.isDarkMode;
    return Container(
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        border: Border(
          bottom: BorderSide(
            color: ZanateColors.border(isDark),
            width: 0.8,
          ),
        ),
      ),
      child: InkWell(
        onTap: _showDisclaimerModal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildBrandMark(context),
            const SizedBox(width: 8),
            Text(
              'Zanate',
              style: GoogleFonts.croissantOne(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: ZanateColors.textPrimary(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIndexedStack(bool isMobile) {
    return IndexedStack(
      index: _currentIndex,
      children: [
        _visitedTabs.contains(0)
            ? ExcludeSemantics(
                excluding: _currentIndex != 0,
                child: ForumScreen(
                  activeAlias: widget.activeAlias,
                  onAliasChanged: widget.onAliasChanged,
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              )
            : const SizedBox.shrink(),
        _visitedTabs.contains(1)
            ? ExcludeSemantics(
                excluding: _currentIndex != 1,
                child: MarketplaceTheme.wrap(
                  context,
                  MarketplaceScreen(
                    activeAlias: widget.activeAlias,
                    onAliasChanged: widget.onAliasChanged,
                    onToggleTheme: widget.onToggleTheme,
                  ),
                ),
              )
            : const SizedBox.shrink(),
        _visitedTabs.contains(2)
            ? ExcludeSemantics(
                excluding: _currentIndex != 2,
                child: GroupsScreen(
                  activeAlias: widget.activeAlias,
                  onAliasChanged: widget.onAliasChanged,
                  onToggleTheme: widget.onToggleTheme,
                  showFloatingActionButton: false,
                  floatingActionButtonHeroTag: 'shell_groups_screen_fab',
                ),
              )
            : const SizedBox.shrink(),
        _visitedTabs.contains(3)
            ? ExcludeSemantics(
                excluding: _currentIndex != 3,
                child: CampusMapScreen(
                  activeAlias: widget.activeAlias,
                  onAliasChanged: widget.onAliasChanged,
                  onToggleTheme: widget.onToggleTheme,
                ),
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildBrandMark(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Image.asset(
        'assets/images/zanate_logo.png',
        fit: BoxFit.contain,
        cacheWidth: resolveImageCacheExtent(context, 48),
        semanticLabel: 'Logo de Zanate',
      ),
    );
  }

  Widget _buildNavTab({
    required int index,
    required String label,
    required IconData activeIcon,
    required IconData inactiveIcon,
  }) {
    final isSelected = _activeNavIndex == index;
    final isDark = widget.isDarkMode;
    final activeColor = ZanateColors.textPrimary(isDark);
    final inactiveColor = ZanateColors.textMuted(isDark);

    return Semantics(
      container: true,
      label: label,
      selected: isSelected,
      role: SemanticsRole.tab,
      onTap: () => _selectDesktopTab(index),
      child: ExcludeSemantics(
        child: Focus(
          focusNode: _desktopTabFocusNodes[index],
          skipTraversal: !isSelected,
          onKeyEvent: (_, event) => _handleDesktopTabKey(index, event),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: InkWell(
              canRequestFocus: false,
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              focusColor: Colors.transparent,
              onTap: () => _selectDesktopTab(index),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected
                          ? ZanateColors.zanateEyeYellow
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PhosphorIcon(
                      isSelected ? activeIcon : inactiveIcon,
                      size: 17,
                      color: isSelected ? activeColor : inactiveColor,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      label,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected ? activeColor : inactiveColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _buildContextualFloatingActionButton() {
    return null;
  }
}

class _MobileCollapsibleBar extends StatefulWidget {
  final bool visible;
  final Offset hiddenOffset;
  final bool collapseLayoutHeight;
  final Widget child;

  const _MobileCollapsibleBar({
    required this.visible,
    required this.hiddenOffset,
    required this.collapseLayoutHeight,
    required this.child,
  });

  @override
  State<_MobileCollapsibleBar> createState() => _MobileCollapsibleBarState();
}

class _MobileCollapsibleBarState extends State<_MobileCollapsibleBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: widget.visible ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
    _slide = Tween<Offset>(
      begin: widget.hiddenOffset,
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void didUpdateWidget(covariant _MobileCollapsibleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      if (widget.visible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
      builder: (context, child) {
        final hidden = _controller.isDismissed;
        final content = widget.collapseLayoutHeight
            ? ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: _curved.value,
                  child: child,
                ),
              )
            : ClipRect(child: child);

        return Offstage(
          offstage: hidden,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: content,
          ),
        );
      },
    );
  }
}
