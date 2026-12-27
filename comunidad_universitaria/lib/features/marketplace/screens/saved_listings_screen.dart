import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/marketplace_item.dart';
import '../../../core/services/marketplace_service.dart';
import '../../../core/utils/responsive.dart';
import '../../shared/widgets/empty_state_widget.dart';
import '../marketplace_theme.dart';
import '../widgets/marketplace_card.dart';
import '../widgets/marketplace_card_skeleton.dart';
import 'product_detail_screen.dart';
import 'store_profile_screen.dart';

class SavedListingsScreen extends StatefulWidget {
  final List<MarketplaceItem>? initialItems;

  const SavedListingsScreen({
    super.key,
    this.initialItems,
  });

  @override
  State<SavedListingsScreen> createState() => _SavedListingsScreenState();
}

class _SavedListingsScreenState extends State<SavedListingsScreen> {
  List<MarketplaceItem> _savedItems = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialItems != null) {
      _savedItems = widget.initialItems!;
      _isLoading = false;
    } else {
      _loadSavedItems();
    }
  }

  Future<void> _loadSavedItems() async {
    setState(() => _isLoading = true);
    try {
      final items = await MarketplaceService.fetchBookmarkedListings();
      if (!mounted) return;
      setState(() {
        _savedItems = items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _handleToggleBookmark(MarketplaceItem item) async {
    final previousItems = List<MarketplaceItem>.from(_savedItems);
    setState(() {
      _savedItems.removeWhere((i) => i.id == item.id);
    });

    try {
      final result = await MarketplaceService.toggleBookmark(item.id);
      if (!mounted) return;
      if (result) {
        // If it was somehow bookmarked back
        setState(() {
          _savedItems = previousItems;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quitado de guardados'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savedItems = previousItems;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo quitar de guardados.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDesktop = Responsive.isDesktop(context);

    return MarketplaceTheme.wrap(
      context,
      Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      appBar: AppBar(
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Volver',
          icon: PhosphorIcon(
            PhosphorIconsBold.caretLeft,
            size: 22,
            color: ZanateColors.textPrimary(isDark),
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Guardados',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ZanateColors.textPrimary(isDark),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final maxContentW = isDesktop ? 1100.0 : constraints.maxWidth;
                  final effectiveW = constraints.maxWidth < maxContentW
                      ? constraints.maxWidth
                      : maxContentW;
                  final hPad =
                      ((constraints.maxWidth - effectiveW) / 2).clamp(
                        0.0,
                        double.infinity,
                      ) +
                      12.0;
                  final crossAxisCount = effectiveW >= 900
                      ? 3
                      : (effectiveW >= 600 ? 2 : 1);
                  if (crossAxisCount == 1) {
                    return ListView.separated(
                      padding: EdgeInsets.symmetric(
                        horizontal: hPad,
                        vertical: 12,
                      ),
                      itemCount: 4,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, _) => const MarketplaceCardSkeleton(),
                    );
                  }
                  return GridView.builder(
                    padding: EdgeInsets.symmetric(
                      horizontal: hPad,
                      vertical: 12,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 340,
                    ),
                    itemCount: crossAxisCount * 2,
                    itemBuilder: (_, _) => const MarketplaceCardSkeleton(),
                  );
                },
              )
            : RefreshIndicator(
              onRefresh: _loadSavedItems,
              child: _savedItems.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
                        child: const EmptyStateWidget(
                          icon: PhosphorIconsRegular.bookmarkSimple,
                          title: 'Sin guardados',
                          showIconBackground: false,
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final maxContentW = isDesktop
                            ? 1100.0
                            : constraints.maxWidth;
                        final effectiveW = constraints.maxWidth < maxContentW
                            ? constraints.maxWidth
                            : maxContentW;
                        final horizontalPad =
                            ((constraints.maxWidth - effectiveW) / 2).clamp(
                              0.0,
                              double.infinity,
                            ) +
                            16.0;

                        return CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPad,
                                16,
                                horizontalPad,
                                12,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: Text(
                                  '${_savedItems.length} guardados',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: ZanateColors.textMuted(isDark),
                                  ),
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPad,
                                0,
                                horizontalPad,
                                32,
                              ),
                              sliver: SliverList.builder(
                                itemCount: _savedItems.length,
                                itemBuilder: (ctx, i) {
                                  final item = _savedItems[i];
                                  return MarketplaceCard(
                                    key: ValueKey('saved_${item.id}'),
                                    item: item.copyWith(isBookmarked: true),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ProductDetailScreen(
                                            itemId: item.id,
                                            initialItem: item,
                                          ),
                                        ),
                                      );
                                    },
                                    onOpenStore: item.sellerPublicId != null
                                        ? () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    StoreProfileScreen(
                                                      sellerPublicId:
                                                          item.sellerPublicId!,
                                                    ),
                                              ),
                                            );
                                          }
                                        : null,
                                    onToggleBookmark: () =>
                                        _handleToggleBookmark(item),
                                    onUpvote: () {},
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
      ),
      ),
    );
  }
}
