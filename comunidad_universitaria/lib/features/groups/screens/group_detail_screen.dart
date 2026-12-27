import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/whatsapp_group.dart';
import '../../../core/services/groups_service.dart';
import '../../../core/services/profile_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/url_utils.dart';
import '../../navigation/app_router.dart';
import '../../shared/widgets/auth_modal.dart';
import '../../shared/widgets/empty_state_widget.dart';
import '../widgets/group_card.dart';
import '../widgets/group_card_skeleton.dart';

/// Vista dedicada para visualizar un grupo individual (`/grupos/:groupId`).
/// Funciona tanto al tocar un grupo desde la lista como al abrir un enlace
/// compartido directo, sin mostrar las barras de `AppShell`.
class GroupDetailScreen extends StatefulWidget {
  final String groupId;
  final WhatsAppGroup? initialGroup;
  final Future<WhatsAppGroup?> Function(String groupId)? fetchGroupFn;
  final VoidCallback? onBack;

  const GroupDetailScreen({
    super.key,
    required this.groupId,
    this.initialGroup,
    this.fetchGroupFn,
    this.onBack,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  late bool _isLoading;
  WhatsAppGroup? _group;

  @override
  void initState() {
    super.initState();
    _group = widget.initialGroup;
    _isLoading = _group == null;
    if (_group == null) {
      _loadGroup();
    }
  }

  @override
  void didUpdateWidget(covariant GroupDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId && widget.initialGroup == null) {
      _loadGroup();
    }
  }

  Future<void> _loadGroup() async {
    setState(() {
      _isLoading = true;
      _group = null;
    });
    final loader = widget.fetchGroupFn ?? GroupsService.fetchGroupById;
    final loaded = await loader(widget.groupId);
    if (!mounted) return;
    setState(() {
      _group = loaded;
      _isLoading = false;
    });
  }

  void _goBackToGroups() {
    if (widget.onBack != null) {
      widget.onBack!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go(AppRoutes.grupos);
    }
  }

  Future<void> _handleUpvote() async {
    final current = _group;
    if (current == null) return;
    if (SupabaseConfig.isConfigured && !SupabaseService.isAuthenticated) {
      AuthModal.show(
        context,
        title: 'Iniciar sesión',
        subtitle: 'Inicia sesión para votar grupos.',
        onAuthenticated: _handleUpvote,
      );
      return;
    }

    final wasUpvoted = current.isUpvotedByMe;
    final optimisticUpvotes = (current.upvotes + (wasUpvoted ? -1 : 1)).clamp(
      0,
      999999,
    );
    setState(() {
      _group = current.copyWith(
        isUpvotedByMe: !wasUpvoted,
        upvotes: optimisticUpvotes,
      );
    });

    final ok = await GroupsService.toggleUpvote(current);
    if (!mounted || ok) return;
    setState(() {
      _group = current;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No se pudo actualizar tu voto.'),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _handleShare() async {
    final current = _group;
    if (current == null) return;

    final optimistic = current.sharesCount + 1;
    setState(() {
      _group = current.copyWith(sharesCount: optimistic);
    });

    final updatedCount = await GroupsService.incrementShareCount(current.id);
    if (mounted && updatedCount != null) {
      setState(() {
        _group = _group?.copyWith(sharesCount: updatedCount);
      });
    }

    if (!mounted) return;
    final shareUrl = UrlUtils.currentSiteUrl(AppRoutes.grupoDetail(current.id));
    await UrlUtils.shareContent(
      context,
      text: shareUrl,
      subject: current.title,
    );
  }

  Future<void> _handleShareDirect() async {
    final current = _group;
    if (current == null) return;
    final directUrl = current.link.trim();
    if (directUrl.isEmpty) return;

    await UrlUtils.shareContent(
      context,
      text: directUrl,
      subject: current.title,
    );
  }

  Future<void> _handleReport(String reason) async {
    final current = _group;
    if (current == null) return;
    final submitted = await GroupsService.reportGroup(
      groupId: current.id,
      reason: reason,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          submitted ? 'Reporte enviado' : 'No se pudo enviar el reporte.',
        ),
      ),
    );
  }

  Future<void> _handleDelete() async {
    final current = _group;
    if (current == null) return;
    final ok = await ProfileService.deleteGroup(current.id);
    if (!mounted) return;
    if (ok) {
      _goBackToGroups();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No se pudo eliminar el grupo.'),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = _group;

    return PopScope(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go(AppRoutes.grupos);
        }
      },
      child: Scaffold(
        backgroundColor: ZanateColors.bg(isDark),
        appBar: AppBar(
          backgroundColor: ZanateColors.card(isDark),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Volver a grupos',
            icon: PhosphorIcon(
              PhosphorIconsBold.caretLeft,
              size: 22,
              color: ZanateColors.textPrimary(isDark),
            ),
            onPressed: _goBackToGroups,
          ),
          title: Text(
            current?.title ?? 'Grupo',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: ZanateColors.textPrimary(isDark),
            ),
          ),
        ),
        body: _isLoading
            ? const SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                child: Center(
                  child: SizedBox(
                    width: 640,
                    child: GroupCardSkeleton(showImage: true),
                  ),
                ),
              )
            : current == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const EmptyStateWidget(
                        icon: PhosphorIconsRegular.usersThree,
                        title: 'Grupo no disponible',
                        showIconBackground: false,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => context.go(AppRoutes.grupos),
                        child: const Text('Ir a grupos'),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: GroupCard(
                      group: current,
                      onUpvote: _handleUpvote,
                      onReport: _handleReport,
                      onDelete: current.isMine ? _handleDelete : null,
                      onShare: _handleShare,
                      onShareDirect: _handleShareDirect,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
