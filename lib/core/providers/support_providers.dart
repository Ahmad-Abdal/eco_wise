import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupportStoreChoice {
  final String id;
  final String name;
  final String? vendorId;
  final String? vendorName;

  const SupportStoreChoice({
    required this.id,
    required this.name,
    this.vendorId,
    this.vendorName,
  });

  String get mentionHandle {
    final v = (vendorName ?? '').trim();
    return v.isNotEmpty ? v : name;
  }
}

class SupportTicket {
  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final String? storeId;
  final String? storeName;
  final String? vendorId;
  final String? vendorName;
  final String subject;
  final String category;
  final String description;
  final String status; // 'open' | 'in_review' | 'in_progress' | 'not_done' | 'done'
  final String? statusReason;
  final String? updatedByRole;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;

  const SupportTicket({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    this.storeId,
    this.storeName,
    this.vendorId,
    this.vendorName,
    required this.subject,
    required this.category,
    required this.description,
    required this.status,
    this.statusReason,
    this.updatedByRole,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
  });

  bool get isDone => status == 'done';

  bool get isStoreTicket =>
      (storeId != null && storeId!.trim().isNotEmpty) &&
      (vendorId != null && vendorId!.trim().isNotEmpty);

  String get mentionHandle {
    final v = (vendorName ?? '').trim();
    if (v.isNotEmpty) return v;
    final s = (storeName ?? '').trim();
    return s.isNotEmpty ? s : 'Vendor';
  }

  /// Remaining duration until 24h escalation unlocks Admin intervention.
  Duration timeUntilAdminEscalation({DateTime? now}) {
    if (!isStoreTicket || isDone) return Duration.zero;
    final current = (now ?? DateTime.now()).toUtc();
    final deadline = createdAt.toUtc().add(const Duration(hours: 24));
    final diff = deadline.difference(current);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// True when a store/vendor ticket remains unresolved for >= 24 hours.
  bool isEscalatedUrgent({DateTime? now}) {
    if (!isStoreTicket || isDone) return false;
    final current = (now ?? DateTime.now()).toUtc();
    return current.difference(createdAt.toUtc()) >= const Duration(hours: 24);
  }

  /// General platform tickets can always be handled by Admin; store tickets allow
  /// Admin intervention once 24 hours pass without resolution.
  bool canAdminInterfere({DateTime? now}) {
    if (!isStoreTicket) return true;
    return isEscalatedUrgent(now: now);
  }

  String get statusLabel {
    switch (status) {
      case 'done':
        return 'Done';
      case 'not_done':
        return 'Not Done';
      case 'in_review':
        return 'In Review';
      case 'in_progress':
        return 'In Review';
      default:
        return 'Open';
    }
  }

  Color get statusColor {
    switch (status) {
      case 'done':
        return const Color(0xFF1B7A43);
      case 'not_done':
        return const Color(0xFFC9442B);
      case 'in_review':
      case 'in_progress':
        return const Color(0xFFD68A12);
      default:
        return const Color(0xFF1E6FB8);
    }
  }

  factory SupportTicket.fromMap(Map<String, dynamic> map) => SupportTicket(
        id: map['id'] as String,
        userId: map['user_id'] as String? ?? '',
        userName: map['user_name'] as String? ?? '',
        userEmail: map['user_email'] as String? ?? '',
        storeId: map['store_id'] as String?,
        storeName: map['store_name'] as String?,
        vendorId: map['vendor_id'] as String?,
        vendorName: map['vendor_name'] as String?,
        subject: map['subject'] as String? ?? '',
        category: map['category'] as String? ?? 'General Issue',
        description: map['description'] as String? ?? '',
        status: map['status'] as String? ?? 'open',
        statusReason: map['status_reason'] as String?,
        updatedByRole: map['updated_by_role'] as String?,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
        updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? DateTime.now(),
        resolvedAt: map['resolved_at'] != null ? DateTime.tryParse(map['resolved_at'] as String) : null,
      );
}

class SupportTicketMessage {
  final String id;
  final String ticketId;
  final String senderId;
  final String senderRole; // 'user' | 'vendor' | 'admin'
  final String senderName;
  final String message;
  final DateTime createdAt;

  const SupportTicketMessage({
    required this.id,
    required this.ticketId,
    required this.senderId,
    required this.senderRole,
    required this.senderName,
    required this.message,
    required this.createdAt,
  });

  bool get isAdminMessage => senderRole == 'admin';
  bool get isVendorMessage => senderRole == 'vendor';
  bool get isUserMessage => senderRole == 'user';

  String get displaySenderName {
    if (isAdminMessage) {
      return senderName.trim().isNotEmpty ? senderName.trim() : 'Super Admin';
    }
    if (isVendorMessage) {
      return senderName.trim().isNotEmpty ? senderName.trim() : 'Store Vendor';
    }
    return senderName.trim().isNotEmpty ? senderName.trim() : 'User';
  }

  factory SupportTicketMessage.fromMap(Map<String, dynamic> map) => SupportTicketMessage(
        id: map['id'] as String,
        ticketId: map['ticket_id'] as String? ?? '',
        senderId: map['sender_id'] as String? ?? '',
        senderRole: map['sender_role'] as String? ?? 'user',
        senderName: map['sender_name'] as String? ?? '',
        message: map['message'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      );
}

SupabaseClient get _supabase => Supabase.instance.client;

const List<String> ticketCategories = [
  'Service Complaint',
  'Product Issue',
  'Store / Vendor Issue',
  'App Bug',
  'General Issue',
];

/// Lists approved stores + their assigned vendor info so users can select which
/// store a support ticket is raised against.
final supportStoreChoicesProvider =
    FutureProvider.autoDispose<List<SupportStoreChoice>>((ref) async {
  final storeRows = await _supabase
      .from('stores')
      .select('id, name, vendor_id')
      .eq('is_approved', true)
      .order('name');

  final storesList = (storeRows as List<dynamic>).cast<Map<String, dynamic>>();
  final vendorIds = storesList
      .map((s) => s['vendor_id'] as String?)
      .whereType<String>()
      .where((id) => id.isNotEmpty)
      .toSet()
      .toList();

  final Map<String, String> vendorNames = {};
  if (vendorIds.isNotEmpty) {
    try {
      final profileRows = await _supabase
          .from('profiles')
          .select('id, name')
          .inFilter('id', vendorIds);
      for (final row in (profileRows as List<dynamic>)) {
        final m = row as Map<String, dynamic>;
        final id = m['id'] as String?;
        final name = (m['name'] as String? ?? '').trim();
        if (id != null && name.isNotEmpty) {
          vendorNames[id] = name;
        }
      }
    } catch (_) {}
  }

  return storesList.map((s) {
    final vId = s['vendor_id'] as String?;
    return SupportStoreChoice(
      id: s['id'] as String,
      name: (s['name'] as String? ?? '').trim(),
      vendorId: vId,
      vendorName: vId != null ? vendorNames[vId] : null,
    );
  }).toList();
});

/// Live real-time stream of the current user's tickets.
final userTicketsStreamProvider =
    StreamProvider.autoDispose<List<SupportTicket>>((ref) {
  final userId = _supabase.auth.currentUser?.id;
  if (userId == null) return Stream.value(const []);

  return _supabase
      .from('support_tickets')
      .stream(primaryKey: ['id'])
      .eq('user_id', userId)
      .order('updated_at', ascending: false)
      .map((rows) => rows.map(SupportTicket.fromMap).toList());
});

/// Live real-time stream of tickets assigned to the logged-in vendor.
final vendorTicketsStreamProvider =
    StreamProvider.autoDispose<List<SupportTicket>>((ref) {
  final userId = _supabase.auth.currentUser?.id;
  if (userId == null) return Stream.value(const []);

  return _supabase
      .from('support_tickets')
      .stream(primaryKey: ['id'])
      .eq('vendor_id', userId)
      .order('updated_at', ascending: false)
      .map((rows) => rows.map(SupportTicket.fromMap).toList());
});

/// Open / non-done ticket count badge for the Vendor Drawer.
final vendorOpenTicketsCountProvider = Provider.autoDispose<int>((ref) {
  final asyncTickets = ref.watch(vendorTicketsStreamProvider);
  return asyncTickets.maybeWhen(
    data: (tickets) => tickets.where((t) => !t.isDone).length,
    orElse: () => 0,
  );
});

/// Live real-time stream of all tickets for the Admin portal, placing urgent
/// >=24h unresolved store tickets at the top.
final adminAllTicketsStreamProvider =
    StreamProvider.autoDispose<List<SupportTicket>>((ref) {
  return _supabase
      .from('support_tickets')
      .stream(primaryKey: ['id'])
      .order('updated_at', ascending: false)
      .map((rows) {
        final list = rows.map(SupportTicket.fromMap).toList();
        list.sort((a, b) {
          final aUrgent = a.isEscalatedUrgent() ? 1 : 0;
          final bUrgent = b.isEscalatedUrgent() ? 1 : 0;
          if (aUrgent != bUrgent) return bUrgent.compareTo(aUrgent);
          return b.updatedAt.compareTo(a.updatedAt);
        });
        return list;
      });
});

/// Open / pending ticket count badge for the Admin Drawer.
final adminOpenTicketsCountProvider = Provider.autoDispose<int>((ref) {
  final asyncTickets = ref.watch(adminAllTicketsStreamProvider);
  return asyncTickets.maybeWhen(
    data: (tickets) => tickets.where((t) => !t.isDone).length,
    orElse: () => 0,
  );
});

/// Count of escalated (>=24h unresolved) store tickets requiring urgent Super Admin review.
final adminUrgentTicketsCountProvider = Provider.autoDispose<int>((ref) {
  final asyncTickets = ref.watch(adminAllTicketsStreamProvider);
  return asyncTickets.maybeWhen(
    data: (tickets) => tickets.where((t) => t.isEscalatedUrgent()).length,
    orElse: () => 0,
  );
});

/// Live stream for a single ticket so status changes reflect in real time.
final ticketByIdStreamProvider =
    StreamProvider.autoDispose.family<SupportTicket?, String>((ref, ticketId) {
  return _supabase
      .from('support_tickets')
      .stream(primaryKey: ['id'])
      .eq('id', ticketId)
      .map((rows) => rows.isEmpty ? null : SupportTicket.fromMap(rows.first));
});

/// Live message thread for a single ticket.
final ticketMessagesStreamProvider =
    StreamProvider.autoDispose.family<List<SupportTicketMessage>, String>((ref, ticketId) {
  return _supabase
      .from('support_ticket_messages')
      .stream(primaryKey: ['id'])
      .eq('ticket_id', ticketId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(SupportTicketMessage.fromMap).toList());
});

class SupportController {
  Future<SupportTicket> createTicket({
    required String subject,
    required String category,
    required String description,
    String? storeId,
    String? storeName,
    String? vendorId,
    String? vendorName,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Please sign in to create a support ticket.');

    String userName = (user.userMetadata?['name'] as String? ?? '').trim();
    String userEmail = (user.email ?? '').trim();
    try {
      final profile = await _supabase
          .from('profiles')
          .select('name, email')
          .eq('id', user.id)
          .maybeSingle();
      if (profile != null) {
        final pName = (profile['name'] as String? ?? '').trim();
        final pEmail = (profile['email'] as String? ?? '').trim();
        if (pName.isNotEmpty) userName = pName;
        if (pEmail.isNotEmpty) userEmail = pEmail;
      }
    } catch (_) {}

    if (userName.isEmpty) {
      userName = userEmail.contains('@') ? userEmail.split('@').first : 'EcoWise User';
    }

    final row = await _supabase.from('support_tickets').insert({
      'user_id': user.id,
      'user_name': userName,
      'user_email': userEmail,
      'store_id': storeId,
      'store_name': storeName,
      'vendor_id': vendorId,
      'vendor_name': vendorName,
      'subject': subject.trim(),
      'category': category.trim(),
      'description': description.trim(),
      'status': 'open',
    }).select().single();

    return SupportTicket.fromMap(row);
  }

  Future<void> sendMessage({
    required String ticketId,
    required String message,
    bool isAdmin = false,
    String? senderRole, // 'user' | 'vendor' | 'admin'
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('Session expired. Please sign in again.');

    final effectiveRole = senderRole ?? (isAdmin ? 'admin' : 'user');

    final ticketRow = await _supabase
        .from('support_tickets')
        .select()
        .eq('id', ticketId)
        .maybeSingle();

    if (ticketRow != null) {
      final ticket = SupportTicket.fromMap(ticketRow);
      if (effectiveRole == 'admin') {
        if (!ticket.canAdminInterfere()) {
          throw Exception(
            'Admin can intervene on vendor tickets only if unresolved after 24 hours.',
          );
        }
      } else if (ticket.isDone) {
        throw Exception(
          'This ticket is marked Done. Please create a new ticket for further help.',
        );
      }
    }

    String senderName;
    if (effectiveRole == 'admin') {
      senderName = 'Super Admin';
    } else {
      senderName = (user.userMetadata?['name'] as String? ?? '').trim();
      if (senderName.isEmpty) {
        try {
          final profile = await _supabase
              .from('profiles')
              .select('name')
              .eq('id', user.id)
              .maybeSingle();
          senderName = (profile?['name'] as String? ?? '').trim();
        } catch (_) {}
      }
      if (senderName.isEmpty) {
        senderName = effectiveRole == 'vendor' ? 'Store Vendor' : 'EcoWise User';
      }
    }

    await _supabase.from('support_ticket_messages').insert({
      'ticket_id': ticketId,
      'sender_id': user.id,
      'sender_role': effectiveRole,
      'sender_name': senderName,
      'message': trimmed,
    });
  }

  Future<void> updateTicketStatus({
    required String ticketId,
    required String status,
    String? reason,
    String updatedByRole = 'admin',
  }) async {
    final cleanReason = (reason ?? '').trim();
    if (cleanReason.isEmpty) {
      throw Exception('Please provide a reason for updating the ticket status.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await _supabase.from('support_tickets').update({
      'status': status,
      'status_reason': cleanReason,
      'updated_by_role': updatedByRole,
      'updated_at': now,
      'resolved_at': status == 'done' ? now : null,
    }).eq('id', ticketId);
  }
}

final supportControllerProvider = Provider<SupportController>((ref) {
  return SupportController();
});

/// Formats a ticket or message timestamp as `MMM d · h:mm AM/PM` in local time.
String formatTicketTimestamp(DateTime dt) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final local = dt.toLocal();
  final month = months[local.month - 1];
  final hour24 = local.hour;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$month ${local.day} · $hour12:$minute $period';
}
