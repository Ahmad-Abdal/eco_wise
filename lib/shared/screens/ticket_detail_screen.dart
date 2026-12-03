import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/support_providers.dart';

enum TicketViewerRole { user, vendor, admin }

/// Shared real-time 3-way ticket conversation & status management screen for
/// User, Vendor, and Super Admin.
class TicketDetailScreen extends ConsumerStatefulWidget {
  final String ticketId;
  final bool isAdmin;
  final TicketViewerRole? viewerRole;
  final VoidCallback? onCreateNewTicket;

  const TicketDetailScreen({
    super.key,
    required this.ticketId,
    this.isAdmin = false,
    this.viewerRole,
    this.onCreateNewTicket,
  });

  @override
  ConsumerState<TicketDetailScreen> createState() => TicketDetailScreenState();
}

class TicketDetailScreenState extends ConsumerState<TicketDetailScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final messageController = TextEditingController();
  final scrollController = ScrollController();
  bool isSending = false;
  bool isUpdatingStatus = false;
  bool isHeaderCollapsed = false;
  bool _showMentionPicker = false;

  TicketViewerRole get _role =>
      widget.viewerRole ??
      (widget.isAdmin ? TicketViewerRole.admin : TicketViewerRole.user);

  @override
  void initState() {
    super.initState();
    messageController.addListener(_handleComposerTextChanged);
  }

  @override
  void dispose() {
    messageController.removeListener(_handleComposerTextChanged);
    messageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _handleComposerTextChanged() {
    if (_role != TicketViewerRole.admin) return;
    final text = messageController.text;
    final shouldShow = RegExp(r'(^|\s)@[^\s]*$').hasMatch(text);
    if (shouldShow != _showMentionPicker) {
      setState(() => _showMentionPicker = shouldShow);
    }
  }

  void _insertVendorMention(String handle) {
    final cleanHandle = handle.trim();
    if (cleanHandle.isEmpty) return;

    final current = messageController.text;
    final mentionToken = '@$cleanHandle ';
    String updated;
    final trailingAtMatch = RegExp(r'(^|\s)@[^\s]*$').firstMatch(current);
    if (trailingAtMatch != null) {
      final prefixEnd = trailingAtMatch.start + (trailingAtMatch.group(1)?.length ?? 0);
      updated = '${current.substring(0, prefixEnd)}$mentionToken';
    } else if (current.isEmpty || current.endsWith(' ')) {
      updated = '$current$mentionToken';
    } else {
      updated = '$current $mentionToken';
    }

    messageController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    setState(() => _showMentionPicker = false);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendReply(SupportTicket ticket) async {
    final text = messageController.text.trim();
    if (text.isEmpty || isSending) return;

    setState(() => isSending = true);
    try {
      await ref.read(supportControllerProvider).sendMessage(
            ticketId: widget.ticketId,
            message: text,
            isAdmin: _role == TicketViewerRole.admin,
            senderRole: _role.name,
          );
      messageController.clear();
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => isSending = false);
    }
  }

  Future<void> _promptAndUpdateStatus(String status, String statusLabel) async {
    if (isUpdatingStatus) return;

    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: pureWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Mark Ticket $statusLabel',
          style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Provide a clear reason for marking this ticket "$statusLabel":',
              style: const TextStyle(color: textGray, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              autofocus: true,
              maxLines: 3,
              style: const TextStyle(color: textDark, fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Reason *',
                hintText: status == 'done'
                    ? 'e.g. Resolved with customer replacement'
                    : (status == 'in_review'
                        ? 'e.g. Checking inventory & store logs'
                        : 'e.g. Customer unreachable / pending verification'),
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
          ],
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
              final clean = reasonController.text.trim();
              if (clean.isEmpty) {
                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                  const SnackBar(content: Text('Please enter a reason')),
                );
                return;
              }
              Navigator.pop(dialogCtx, clean);
            },
            child: const Text('Confirm', style: TextStyle(color: pureWhite, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (reason == null || reason.isEmpty || !mounted) return;

    setState(() => isUpdatingStatus = true);
    try {
      await ref.read(supportControllerProvider).updateTicketStatus(
            ticketId: widget.ticketId,
            status: status,
            reason: reason,
            updatedByRole: _role.name,
          );
      if (!mounted) return;
      setState(() => isHeaderCollapsed = true);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ticket marked $statusLabel.'),
          backgroundColor: primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => isUpdatingStatus = false);
    }
  }

  String _formatDate(DateTime dt) => formatTicketTimestamp(dt);

  String _formatRemaining(Duration remaining) {
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  /// Renders chat message text while highlighting any `@VendorName` mentions.
  Widget _buildHighlightedMessageText(
    String message,
    SupportTicket ticket, {
    required bool isMine,
  }) {
    final baseStyle = TextStyle(
      color: isMine ? pureWhite : textDark,
      fontSize: 13.5,
      height: 1.4,
    );

    final handle = ticket.mentionHandle;
    final escapedHandle = RegExp.escape(handle);
    final mentionRegex = RegExp(
      ticket.isStoreTicket
          ? '(@$escapedHandle(?=(\\s|\$|[,!?.:]))|@[A-Za-z0-9_]+)'
          : '@[A-Za-z0-9_]+',
      caseSensitive: false,
    );

    final matches = mentionRegex.allMatches(message).toList();
    if (matches.isEmpty) {
      return Text(message, style: baseStyle);
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: message.substring(cursor, match.start)));
      }
      final mentionText = message.substring(match.start, match.end);
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: isMine
                  ? Colors.white.withValues(alpha: 0.22)
                  : const Color(0xFFE7F4EC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isMine
                    ? Colors.white.withValues(alpha: 0.45)
                    : primaryGreen.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              mentionText,
              style: TextStyle(
                color: isMine ? pureWhite : primaryGreen,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < message.length) {
      spans.add(TextSpan(text: message.substring(cursor)));
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }

  @override
  Widget build(BuildContext context) {
    final ticketAsync = ref.watch(ticketByIdStreamProvider(widget.ticketId));
    final messagesAsync = ref.watch(ticketMessagesStreamProvider(widget.ticketId));

    ref.listen(ticketMessagesStreamProvider(widget.ticketId), (_, next) {
      if (next.hasValue) _scrollToBottom();
    });

    ref.listen(ticketByIdStreamProvider(widget.ticketId), (prev, next) {
      final prevStatus = prev?.asData?.value?.status;
      final nextStatus = next.asData?.value?.status;
      if (prevStatus != null && nextStatus != null && prevStatus != nextStatus) {
        if (mounted) setState(() => isHeaderCollapsed = true);
      }
    });

    String title;
    switch (_role) {
      case TicketViewerRole.admin:
        title = 'Admin Support Desk';
        break;
      case TicketViewerRole.vendor:
        title = 'Vendor Support Desk';
        break;
      case TicketViewerRole.user:
        title = 'Support Ticket';
        break;
    }

    return Scaffold(
      backgroundColor: sectionFill,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: Text(
          title,
          style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 17),
        ),
      ),
      body: ticketAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
        error: (_, _) => const Center(child: Text('Could not load ticket.', style: TextStyle(color: textDark))),
        data: (ticket) {
          if (ticket == null) {
            return const Center(child: Text('Ticket not found.', style: TextStyle(color: textDark)));
          }

          final userLocked = _role == TicketViewerRole.user && ticket.isDone;
          final vendorLocked = _role == TicketViewerRole.vendor && ticket.isDone;
          final adminBlockedUnder24h =
              _role == TicketViewerRole.admin && !ticket.canAdminInterfere();
          final showStatusActions = (_role == TicketViewerRole.vendor) ||
              (_role == TicketViewerRole.admin && ticket.canAdminInterfere());

          return SafeArea(
            child: Column(
              children: [
                // Docked Ticket Header Card
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: pureWhite,
                    border: Border(bottom: BorderSide(color: borderGray)),
                  ),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    alignment: Alignment.topCenter,
                    child: isHeaderCollapsed
                        ? InkWell(
                            onTap: () => setState(() => isHeaderCollapsed = false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                    decoration: BoxDecoration(
                                      color: ticket.statusColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: ticket.statusColor.withValues(alpha: 0.35)),
                                    ),
                                    child: Text(
                                      ticket.statusLabel,
                                      style: TextStyle(
                                        color: ticket.statusColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      ticket.subject,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: textDark,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: sectionFill,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: borderGray),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Details',
                                          style: TextStyle(
                                            color: primaryGreen,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(width: 2),
                                        Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: primaryGreen),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                      decoration: BoxDecoration(
                                        color: lightGreenBg,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        ticket.category,
                                        style: const TextStyle(
                                          color: primaryGreen,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                      decoration: BoxDecoration(
                                        color: ticket.statusColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: ticket.statusColor.withValues(alpha: 0.35)),
                                      ),
                                      child: Text(
                                        ticket.statusLabel,
                                        style: TextStyle(
                                          color: ticket.statusColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (ticket.isStoreTicket)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                        decoration: BoxDecoration(
                                          color: sectionFill,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: borderGray),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.storefront_rounded, size: 12, color: primaryGreen),
                                            const SizedBox(width: 4),
                                            Text(
                                              ticket.storeName ?? 'Store',
                                              style: const TextStyle(
                                                color: textDark,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ticket.subject,
                                        style: const TextStyle(
                                          color: textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => setState(() => isHeaderCollapsed = true),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: sectionFill,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: borderGray),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'Hide',
                                              style: TextStyle(
                                                color: textGray,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            SizedBox(width: 2),
                                            Icon(Icons.keyboard_arrow_up_rounded, size: 16, color: textGray),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  ticket.description,
                                  style: const TextStyle(color: textGray, fontSize: 13, height: 1.4),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _role == TicketViewerRole.user
                                      ? 'Opened ${_formatDate(ticket.createdAt)}'
                                      : 'From ${ticket.userName} (${ticket.userEmail}) · ${_formatDate(ticket.createdAt)}',
                                  style: const TextStyle(color: textGray, fontSize: 11),
                                ),
                                if (ticket.statusReason != null && ticket.statusReason!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: ticket.statusColor.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: ticket.statusColor.withValues(alpha: 0.25)),
                                    ),
                                    child: Text(
                                      'Status Reason (${ticket.statusLabel}): ${ticket.statusReason!}',
                                      style: const TextStyle(
                                        color: textDark,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                if (ticket.isEscalatedUrgent()) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFEFEF),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.45)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.notification_important_rounded, color: Colors.redAccent, size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _role == TicketViewerRole.admin
                                                ? 'URGENT NEED FOR REVIEW: 24+ hours passed unresolved. Super Admin intervention & @mentions unlocked.'
                                                : 'Escalated to Super Admin for urgent review after 24 hours.',
                                            style: const TextStyle(
                                              color: Color(0xFFB3261E),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (adminBlockedUnder24h) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF5FD),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFF1E6FB8).withValues(alpha: 0.3)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.visibility_outlined, color: Color(0xFF1E6FB8), size: 17),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Monitoring User <-> Vendor chat. Admin can intervene if unresolved after 24h (${_formatRemaining(ticket.timeUntilAdminEscalation())} left).',
                                            style: const TextStyle(
                                              color: Color(0xFF1E4E79),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (showStatusActions) ...[
                                  const SizedBox(height: 10),
                                  const Divider(height: 1, color: borderGray),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _statusActionButton(
                                        label: 'Mark Done',
                                        icon: Icons.check_circle_rounded,
                                        color: primaryGreen,
                                        active: ticket.status == 'done',
                                        onTap: isUpdatingStatus
                                            ? null
                                            : () => _promptAndUpdateStatus('done', 'Done'),
                                      ),
                                      _statusActionButton(
                                        label: 'In Review',
                                        icon: Icons.manage_search_rounded,
                                        color: const Color(0xFFD68A12),
                                        active: ticket.status == 'in_review' || ticket.status == 'in_progress',
                                        onTap: isUpdatingStatus
                                            ? null
                                            : () => _promptAndUpdateStatus('in_review', 'In Review'),
                                      ),
                                      _statusActionButton(
                                        label: 'Not Done',
                                        icon: Icons.cancel_outlined,
                                        color: const Color(0xFFC9442B),
                                        active: ticket.status == 'not_done',
                                        onTap: isUpdatingStatus
                                            ? null
                                            : () => _promptAndUpdateStatus('not_done', 'Not Done'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                  ),
                ),

                // Real-time messages list
                Expanded(
                  child: ClipRect(
                    child: messagesAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator(color: primaryGreen)),
                      error: (_, _) => const Center(child: Text('Could not load messages.')),
                      data: (messages) {
                        if (messages.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _role == TicketViewerRole.admin
                                    ? (adminBlockedUnder24h
                                        ? 'No chat replies yet. Waiting on Vendor <-> User.'
                                        : 'No replies yet. Send a response or @mention the vendor.')
                                    : (_role == TicketViewerRole.vendor
                                        ? 'Customer is waiting on your response. Reply below or update status.'
                                        : 'Ticket submitted! The store vendor or Super Admin team will respond shortly.'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: textGray, fontSize: 13.5),
                              ),
                            ),
                          );
                        }

                        return ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final msg = messages[index];
                            final isMine = (_role == TicketViewerRole.admin && msg.isAdminMessage) ||
                                (_role == TicketViewerRole.vendor && msg.isVendorMessage) ||
                                (_role == TicketViewerRole.user && msg.isUserMessage);

                            Color senderLabelColor;
                            if (isMine) {
                              senderLabelColor = Colors.white.withValues(alpha: 0.88);
                            } else if (msg.isAdminMessage) {
                              senderLabelColor = const Color(0xFF1E6FB8);
                            } else if (msg.isVendorMessage) {
                              senderLabelColor = const Color(0xFFD68A12);
                            } else {
                              senderLabelColor = primaryGreen;
                            }

                            final senderBadgeText = msg.isVendorMessage
                                ? '${msg.displaySenderName} (Vendor)'
                                : msg.displaySenderName;

                            return Align(
                              alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.sizeOf(context).width * 0.80,
                                ),
                                decoration: BoxDecoration(
                                  color: isMine ? primaryGreen : pureWhite,
                                  borderRadius: BorderRadius.circular(18),
                                  border: isMine ? null : Border.all(color: borderGray),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      senderBadgeText,
                                      style: TextStyle(
                                        color: senderLabelColor,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    _buildHighlightedMessageText(
                                      msg.message,
                                      ticket,
                                      isMine: isMine,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _formatDate(msg.createdAt),
                                      style: TextStyle(
                                        color: isMine ? Colors.white.withValues(alpha: 0.72) : textGray,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),

                // Bottom Bar: User Done Lock / Admin <24h Monitoring / Active Composer + Admin @Mention
                if (userLocked)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    decoration: const BoxDecoration(
                      color: pureWhite,
                      border: Border(top: BorderSide(color: borderGray)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: lightGreenBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_rounded, color: primaryGreen, size: 20),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'This ticket has been marked Done. Create a new ticket if you need further assistance.',
                                  style: TextStyle(color: textDark, fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.onCreateNewTicket != null) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onCreateNewTicket!();
                              },
                              icon: const Icon(Icons.add_circle_outline_rounded, color: pureWhite, size: 18),
                              label: const Text(
                                'Create New Ticket',
                                style: TextStyle(color: pureWhite, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else if (vendorLocked)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: pureWhite,
                      border: Border(top: BorderSide(color: borderGray)),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: lightGreenBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.check_circle_rounded, color: primaryGreen, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'This ticket is marked Done. Chat is closed.',
                              style: TextStyle(color: textDark, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (adminBlockedUnder24h)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: pureWhite,
                      border: Border(top: BorderSide(color: borderGray)),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF5FD),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_clock_outlined, color: Color(0xFF1E6FB8), size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Read-only monitoring: Super Admin can join & @mention vendor only if unresolved after 24 hours.',
                              style: TextStyle(color: Color(0xFF1E4E79), fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                    decoration: const BoxDecoration(
                      color: pureWhite,
                      border: Border(top: BorderSide(color: borderGray)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_role == TicketViewerRole.admin &&
                            ticket.isStoreTicket &&
                            (_showMentionPicker || ticket.isEscalatedUrgent()))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Wrap(
                              spacing: 8,
                              children: [
                                ActionChip(
                                  avatar: const Icon(Icons.alternate_email_rounded, size: 15, color: primaryGreen),
                                  label: Text(
                                    'Mention @${ticket.mentionHandle}',
                                    style: const TextStyle(
                                      color: primaryGreen,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                  backgroundColor: lightGreenBg,
                                  side: BorderSide(color: primaryGreen.withValues(alpha: 0.3)),
                                  onPressed: () => _insertVendorMention(ticket.mentionHandle),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: messageController,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _sendReply(ticket),
                                maxLines: 3,
                                minLines: 1,
                                style: const TextStyle(color: textDark, fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: _role == TicketViewerRole.admin
                                      ? (ticket.isStoreTicket
                                          ? 'Reply or type @ to mention vendor...'
                                          : 'Reply to user...')
                                      : (_role == TicketViewerRole.vendor
                                          ? 'Reply to customer...'
                                          : 'Write a message...'),
                                  hintStyle: const TextStyle(color: textGray, fontSize: 13.5),
                                  filled: true,
                                  fillColor: sectionFill,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(color: borderGray),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(color: borderGray),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    borderSide: const BorderSide(color: primaryGreen, width: 1.4),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 46,
                              height: 46,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryGreen,
                                  padding: EdgeInsets.zero,
                                  elevation: 0,
                                  shape: const CircleBorder(),
                                ),
                                onPressed: isSending ? null : () => _sendReply(ticket),
                                child: isSending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(color: pureWhite, strokeWidth: 2),
                                      )
                                    : const Icon(Icons.send_rounded, color: pureWhite, size: 19),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statusActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool active,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? color : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? pureWhite : color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? pureWhite : color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
