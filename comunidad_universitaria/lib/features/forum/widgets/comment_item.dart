import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/post.dart';
import '../../shared/widgets/anonymous_author_header.dart';
import '../../shared/widgets/report_dialog.dart';
import 'discord/discord_media_attachment.dart';

class CommentItemWidget extends StatelessWidget {
  final PostComment comment;
  final String postAuthorUserId;
  final int depth;
  final Function(PostComment targetComment) onReply;
  final Function(PostComment targetComment, String reason)? onReport;
  final Function(PostComment targetComment)? onDelete;
  final bool renderChildren;

  const CommentItemWidget({
    super.key,
    required this.comment,
    required this.postAuthorUserId,
    this.depth = 0,
    required this.onReply,
    this.onReport,
    this.onDelete,
    this.renderChildren = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Cap visual indentation depth to 4 levels so it looks clean on mobile
    final visualDepth = depth.clamp(0, 4);

    return Padding(
      padding: EdgeInsets.only(
        left: visualDepth > 0 ? (visualDepth * 14.0) : 0.0,
        top: 6,
        bottom: 6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: depth == 0
                  ? ZanateColors.card(isDark)
                  : ZanateColors.surface(isDark),
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header determinista anónimo
                AnonymousAuthorHeader(
                  authorAlias: comment.authorAlias,
                  authorHash: comment.authorHash,
                  avatarColorIndex: comment.avatarColorIndex,
                  avatarIconIndex: comment.avatarIconIndex,
                  isOp: comment.isOp,
                  isMine: comment.isMine,
                  createdAt: comment.createdAt,
                  compact: true,
                  onDelete: onDelete != null ? () => onDelete!(comment) : null,
                  onReport: onReport != null
                      ? () {
                          ReportDialog.show(
                            context,
                            title: 'Reportar Comentario',
                            subtitle: 'Comentario de ${comment.authorAlias}',
                            onSubmitted: (reason) => onReport!(comment, reason),
                          );
                        }
                      : null,
                  trailing: InkWell(
                    onTap: () => onReply(comment),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 48,
                      ),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PhosphorIcon(
                            PhosphorIconsRegular.arrowBendDownRight,
                            size: 14,
                            color: isDark
                                ? ZanateColors.zanateEyeYellow
                                : ZanateColors.zanateBlack,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Responder',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? ZanateColors.zanateEyeYellow
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Comment text (ocultar placeholder 'GIF adjunto' cuando el comentario solo contiene un GIF)
                if (!(comment.gifUrl != null &&
                    comment.gifUrl!.isNotEmpty &&
                    comment.content.trim() == 'GIF adjunto')) ...[
                  const SizedBox(height: 6),
                  Text(
                    comment.content,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],

                // GIF in comment if present
                if (comment.gifUrl != null && comment.gifUrl!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DiscordMediaAttachment(
                    imageUrl: comment.gifUrl!,
                    isGif: true,
                    maxHeight: 180,
                    maxWidth: 320,
                  ),
                ],
              ],
            ),
          ),

          // Render Nested Child Comments Recursively (limit max depth to 6 to prevent stack/memory runaway)
          if (renderChildren && depth < 6 && comment.children.isNotEmpty)
            ...comment.children.map(
              (child) => CommentItemWidget(
                key: ValueKey(child.id),
                comment: child,
                postAuthorUserId: postAuthorUserId,
                depth: depth + 1,
                onReply: onReply,
                onReport: onReport,
                onDelete: onDelete,
              ),
            ),
        ],
      ),
    );
  }
}
