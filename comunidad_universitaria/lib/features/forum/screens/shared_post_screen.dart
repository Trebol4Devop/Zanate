import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/post.dart';
import '../../../core/services/forum_service.dart';
import '../../navigation/app_router.dart';
import '../../shared/widgets/empty_state_widget.dart';
import '../widgets/post_card_skeleton.dart';
import 'post_detail_screen.dart';

/// Pantalla destino para enlaces compartidos `/foro/:postId`.
/// Carga la publicación real desde Supabase mostrando un esqueleto shimmer
/// mientras responde y permite volver al foro si no existe o fue ocultada.
class SharedPostScreen extends StatefulWidget {
  final String postId;
  final String activeAlias;
  final Future<Post?> Function(String postId)? fetchPostFn;

  const SharedPostScreen({
    super.key,
    required this.postId,
    required this.activeAlias,
    this.fetchPostFn,
  });

  @override
  State<SharedPostScreen> createState() => _SharedPostScreenState();
}

class _SharedPostScreenState extends State<SharedPostScreen> {
  bool _isLoading = true;
  Post? _post;

  @override
  void initState() {
    super.initState();
    _loadPost();
  }

  @override
  void didUpdateWidget(covariant SharedPostScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.postId != widget.postId) {
      _loadPost();
    }
  }

  Future<void> _loadPost() async {
    setState(() {
      _isLoading = true;
      _post = null;
    });
    final loader = widget.fetchPostFn ?? ForumService.fetchPostById;
    final loaded = await loader(widget.postId);
    if (!mounted) return;
    setState(() {
      _post = loaded;
      _isLoading = false;
    });
  }

  void _goBackToForum() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go(AppRoutes.foro);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_post != null) {
      return PopScope(
        canPop: Navigator.of(context).canPop(),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            context.go(AppRoutes.foro);
          }
        },
        child: PostDetailScreen(
          initialPost: _post!,
          activeAlias: widget.activeAlias,
          onBack: _goBackToForum,
        ),
      );
    }

    return Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      appBar: AppBar(
        backgroundColor: ZanateColors.card(isDark),
        elevation: 0,
        leading: IconButton(
          tooltip: 'Volver al foro',
          icon: PhosphorIcon(
            PhosphorIconsBold.caretLeft,
            size: 22,
            color: ZanateColors.textPrimary(isDark),
          ),
          onPressed: _goBackToForum,
        ),
        title: Text(
          'Publicación',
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
              child: Column(
                children: [
                  PostCardSkeleton(showMedia: true),
                  PostCardSkeleton(showMedia: false),
                ],
              ),
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EmptyStateWidget(
                      icon: PhosphorIconsRegular.chatsCircle,
                      title: 'Publicación no disponible',
                      showIconBackground: false,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go(AppRoutes.foro),
                      child: const Text('Ir al foro'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
