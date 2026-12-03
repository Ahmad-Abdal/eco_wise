import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/review_feedback_providers.dart';

/// Displays store reviews with optional masked reviewer names (`u***r`),
/// like button + count, and Vendor / Admin replies.
class StoreReviewsSection extends ConsumerStatefulWidget {
  final String storeId;
  final bool maskReviewerNames;
  final bool allowLikes;
  final String? replyAsRole; // 'vendor' | 'admin' | null (read-only replies)

  const StoreReviewsSection({
    super.key,
    required this.storeId,
    this.maskReviewerNames = false,
    this.allowLikes = true,
    this.replyAsRole,
  });

  @override
  ConsumerState<StoreReviewsSection> createState() => _StoreReviewsSectionState();
}

class _StoreReviewsSectionState extends ConsumerState<StoreReviewsSection> {
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color sectionFill = Color(0xFFF7F8F6);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color starColor = Color(0xFFF59E0B);

  final Set<String> _likingIds = {};

  String _formatRelative(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    final d = createdAt.toLocal();
    return '${d.day}/${d.month}/${d.year}';
  }

  Future<void> _toggleLike(StoreReviewItem item) async {
    if (_likingIds.contains(item.id)) return;
    setState(() => _likingIds.add(item.id));
    try {
      await ref.read(reviewFeedbackControllerProvider).toggleLike(
            reviewId: item.id,
            storeId: widget.storeId,
            currentlyLiked: item.isLikedByMe,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update like: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _likingIds.remove(item.id));
    }
  }

  Future<void> _openReplyDialog(StoreReviewItem item) async {
    final role = widget.replyAsRole;
    if (role == null) return;

    final controller = TextEditingController();
    final displayAuthor =
        widget.maskReviewerNames ? item.maskedName : item.reviewerName;

    final submitted = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Reply to $displayAuthor',
          style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          style: const TextStyle(color: textDark, fontSize: 14),
          decoration: InputDecoration(
            hintText: role == 'admin'
                ? 'Write an official admin response...'
                : 'Thank the customer or address their feedback...',
            hintStyle: const TextStyle(color: textGray, fontSize: 13),
            filled: true,
            fillColor: sectionFill,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: borderGray),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: borderGray),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: primaryGreen, width: 1.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel', style: TextStyle(color: textGray)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryGreen,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dialogCtx, text);
            },
            child: const Text('Send Reply', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (submitted == null || submitted.isEmpty || !mounted) return;
    try {
      await ref.read(reviewFeedbackControllerProvider).submitReply(
            reviewId: item.id,
            storeId: widget.storeId,
            replyText: submitted,
            senderRole: role,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reply posted on review.'),
          backgroundColor: primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to post reply: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviewsAsync = ref.watch(storeReviewsWithFeedbackProvider(widget.storeId));

    return reviewsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator(color: primaryGreen)),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('Could not load reviews: $err', style: const TextStyle(color: textGray)),
      ),
      data: (reviews) {
        if (reviews.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
            decoration: BoxDecoration(
              color: sectionFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderGray),
            ),
            child: const Column(
              children: [
                Icon(Icons.reviews_outlined, color: textGray, size: 36),
                SizedBox(height: 10),
                Text(
                  'No reviews yet for this store',
                  style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                SizedBox(height: 4),
                Text(
                  'Customer ratings and written feedback will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textGray, fontSize: 12.5),
                ),
              ],
            ),
          );
        }

        return Column(
          children: reviews.map((item) {
            final name = widget.maskReviewerNames ? item.maskedName : item.reviewerName;
            final avatarChar = name.isNotEmpty ? name[0].toUpperCase() : 'U';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderGray),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: lightGreenBg,
                        child: Text(
                          avatarChar,
                          style: const TextStyle(
                            color: primaryGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: textDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                ...List.generate(
                                  5,
                                  (i) => Icon(
                                    i < item.rating ? Icons.star_rounded : Icons.star_border_rounded,
                                    color: starColor,
                                    size: 14,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _formatRelative(item.createdAt),
                                  style: const TextStyle(color: textGray, fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (widget.allowLikes)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _toggleLike(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: item.isLikedByMe
                                  ? Colors.redAccent.withValues(alpha: 0.1)
                                  : sectionFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: item.isLikedByMe
                                    ? Colors.redAccent.withValues(alpha: 0.35)
                                    : borderGray,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.isLikedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  size: 15,
                                  color: item.isLikedByMe ? Colors.redAccent : textGray,
                                ),
                                if (item.likeCount > 0) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    '${item.likeCount}',
                                    style: TextStyle(
                                      color: item.isLikedByMe ? Colors.redAccent : textDark,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      else if (item.likeCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: sectionFill,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.favorite_rounded, size: 13, color: Colors.redAccent),
                              const SizedBox(width: 4),
                              Text(
                                '${item.likeCount}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textDark),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (item.comment != null && item.comment!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      item.comment!.trim(),
                      style: const TextStyle(color: textDark, fontSize: 13, height: 1.45),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Rated without a written comment.',
                      style: TextStyle(color: textGray, fontSize: 12, fontStyle: FontStyle.italic),
                    ),
                  ],

                  // Replies list
                  if (item.replies.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: sectionFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderGray),
                      ),
                      child: Column(
                        children: item.replies.map((reply) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  reply.isAdminReply ? Icons.verified_user_rounded : Icons.storefront_rounded,
                                  size: 15,
                                  color: reply.isAdminReply ? const Color(0xFF1E6FB8) : primaryGreen,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reply.isAdminReply ? 'Super Admin' : reply.senderName,
                                        style: TextStyle(
                                          color: reply.isAdminReply ? const Color(0xFF1E6FB8) : primaryGreen,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        reply.replyText,
                                        style: const TextStyle(color: textDark, fontSize: 12.5, height: 1.35),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  if (widget.replyAsRole != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: primaryGreen,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _openReplyDialog(item),
                        icon: const Icon(Icons.reply_rounded, size: 16),
                        label: const Text('Reply', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
