import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Masks a user's display name so complete personal names stay private on
/// vendor review screens (e.g. "user" -> "u***r", "Abdal Khan" -> "A***n").
String maskReviewerName(String? name) {
  final clean = (name ?? '').trim();
  if (clean.isEmpty) return 'u***r';
  if (clean.length == 1) return '${clean[0]}***';
  return '${clean[0]}***${clean[clean.length - 1]}';
}

class StoreReviewReply {
  final String id;
  final String reviewId;
  final String storeId;
  final String senderId;
  final String senderRole; // 'vendor' | 'admin'
  final String senderName;
  final String replyText;
  final DateTime createdAt;

  const StoreReviewReply({
    required this.id,
    required this.reviewId,
    required this.storeId,
    required this.senderId,
    required this.senderRole,
    required this.senderName,
    required this.replyText,
    required this.createdAt,
  });

  bool get isAdminReply => senderRole == 'admin';

  factory StoreReviewReply.fromMap(Map<String, dynamic> map) => StoreReviewReply(
        id: map['id'] as String,
        reviewId: map['review_id'] as String? ?? '',
        storeId: map['store_id'] as String? ?? '',
        senderId: map['sender_id'] as String? ?? '',
        senderRole: map['sender_role'] as String? ?? 'vendor',
        senderName: map['sender_name'] as String? ?? '',
        replyText: map['reply_text'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      );
}

class StoreReviewItem {
  final String id;
  final String storeId;
  final String userId;
  final String reviewerName;
  final int rating;
  final String? comment;
  final DateTime createdAt;
  final int likeCount;
  final bool isLikedByMe;
  final List<StoreReviewReply> replies;

  const StoreReviewItem({
    required this.id,
    required this.storeId,
    required this.userId,
    required this.reviewerName,
    required this.rating,
    this.comment,
    required this.createdAt,
    this.likeCount = 0,
    this.isLikedByMe = false,
    this.replies = const [],
  });

  String get maskedName => maskReviewerName(reviewerName);
}

SupabaseClient get _supabase => Supabase.instance.client;

final storeReviewsWithFeedbackProvider =
    FutureProvider.autoDispose.family<List<StoreReviewItem>, String>((ref, storeId) async {
  final currentUserId = _supabase.auth.currentUser?.id;

  final ratingRows = await _supabase
      .from('store_ratings')
      .select('id, store_id, user_id, rating, comment, created_at')
      .eq('store_id', storeId)
      .order('created_at', ascending: false);

  final list = (ratingRows as List<dynamic>).cast<Map<String, dynamic>>();
  if (list.isEmpty) return const [];

  final reviewIds = list.map((r) => r['id'] as String).toList();
  final userIds = list
      .map((r) => r['user_id'] as String?)
      .whereType<String>()
      .toSet()
      .toList();

  final Map<String, String> userNames = {};
  if (userIds.isNotEmpty) {
    try {
      final profileRows = await _supabase
          .from('profiles')
          .select('id, name')
          .inFilter('id', userIds);
      for (final p in (profileRows as List<dynamic>)) {
        final m = p as Map<String, dynamic>;
        final id = m['id'] as String?;
        final name = (m['name'] as String? ?? '').trim();
        if (id != null && name.isNotEmpty) userNames[id] = name;
      }
    } catch (_) {}
  }

  final Map<String, int> likeCounts = {};
  final Set<String> likedByMe = {};
  try {
    final likeRows = await _supabase
        .from('store_review_likes')
        .select('review_id, user_id')
        .inFilter('review_id', reviewIds);
    for (final row in (likeRows as List<dynamic>)) {
      final m = row as Map<String, dynamic>;
      final rid = m['review_id'] as String?;
      final uid = m['user_id'] as String?;
      if (rid == null) continue;
      likeCounts[rid] = (likeCounts[rid] ?? 0) + 1;
      if (currentUserId != null && uid == currentUserId) {
        likedByMe.add(rid);
      }
    }
  } catch (_) {}

  final Map<String, List<StoreReviewReply>> repliesByReview = {};
  try {
    final replyRows = await _supabase
        .from('store_review_replies')
        .select()
        .inFilter('review_id', reviewIds)
        .order('created_at', ascending: true);
    for (final row in (replyRows as List<dynamic>)) {
      final reply = StoreReviewReply.fromMap(row as Map<String, dynamic>);
      repliesByReview.putIfAbsent(reply.reviewId, () => []).add(reply);
    }
  } catch (_) {}

  return list.map((m) {
    final id = m['id'] as String;
    final uid = m['user_id'] as String? ?? '';
    return StoreReviewItem(
      id: id,
      storeId: m['store_id'] as String? ?? storeId,
      userId: uid,
      reviewerName: userNames[uid] ?? 'user',
      rating: (m['rating'] as num?)?.toInt() ?? 5,
      comment: m['comment'] as String?,
      createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ?? DateTime.now(),
      likeCount: likeCounts[id] ?? 0,
      isLikedByMe: likedByMe.contains(id),
      replies: repliesByReview[id] ?? const [],
    );
  }).toList();
});

class ReviewFeedbackController {
  final Ref ref;
  ReviewFeedbackController(this.ref);

  Future<void> toggleLike({
    required String reviewId,
    required String storeId,
    required bool currentlyLiked,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw Exception('Please sign in first.');

    if (currentlyLiked) {
      await _supabase
          .from('store_review_likes')
          .delete()
          .eq('review_id', reviewId)
          .eq('user_id', userId);
    } else {
      await _supabase.from('store_review_likes').upsert({
        'review_id': reviewId,
        'user_id': userId,
      }, onConflict: 'review_id,user_id');
    }

    ref.invalidate(storeReviewsWithFeedbackProvider(storeId));
  }

  Future<void> submitReply({
    required String reviewId,
    required String storeId,
    required String replyText,
    required String senderRole, // 'vendor' | 'admin'
  }) async {
    final clean = replyText.trim();
    if (clean.isEmpty) throw Exception('Write a reply message first.');

    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Please sign in first.');

    String senderName = senderRole == 'admin' ? 'Super Admin' : 'Store Vendor';
    if (senderRole == 'vendor') {
      try {
        final store = await _supabase
            .from('stores')
            .select('name')
            .eq('id', storeId)
            .maybeSingle();
        final sName = (store?['name'] as String? ?? '').trim();
        if (sName.isNotEmpty) senderName = sName;
      } catch (_) {}
    }

    await _supabase.from('store_review_replies').insert({
      'review_id': reviewId,
      'store_id': storeId,
      'sender_id': user.id,
      'sender_role': senderRole,
      'sender_name': senderName,
      'reply_text': clean,
    });

    ref.invalidate(storeReviewsWithFeedbackProvider(storeId));
  }
}

final reviewFeedbackControllerProvider = Provider<ReviewFeedbackController>((ref) {
  return ReviewFeedbackController(ref);
});
