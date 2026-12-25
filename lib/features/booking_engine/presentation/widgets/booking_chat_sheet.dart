// Gene - Dec, 25, 2026: two-way Realtime booking chat sheet with quick replies and unread clearing
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../models/booking.dart';
import '../../../../models/booking_message.dart';
import '../../../../services/auth_service.dart';
import '../../../../services/chat_service.dart';

class BookingChatSheet extends ConsumerStatefulWidget {
  final Booking booking;

  const BookingChatSheet({super.key, required this.booking});

  static Future<void> show(BuildContext context, Booking booking) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.78,
        child: BookingChatSheet(booking: booking),
      ),
    );
  }

  @override
  ConsumerState<BookingChatSheet> createState() => _BookingChatSheetState();
}

class _BookingChatSheetState extends ConsumerState<BookingChatSheet> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  ChatNotifier? _chatNotifier;
  bool _sending = false;
  String? _errorText;

  static const _clientQuickReplies = [
    'Running 10 mins late',
    'I am at the lobby / gate',
    'Quick question about prep',
  ];

  static const _clinicQuickReplies = [
    'Your specialist is ready',
    'Provider is on the way',
    'Please share gate pass / PIN',
  ];

  @override
  void initState() {
    super.initState();
    _chatNotifier = ref.read(chatProvider.notifier);
    Future.microtask(() async {
      if (!mounted) return;
      final notifier = _chatNotifier;
      if (notifier == null) return;
      final viewerId = _resolveSender().id;
      await notifier.loadMessages(widget.booking.id);
      notifier.subscribeToBooking(widget.booking.id);
      await notifier.markAllRead(widget.booking.id, viewerId: viewerId);
    });
  }

  @override
  void dispose() {
    _chatNotifier?.unsubscribeFromBooking(widget.booking.id);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  ({String id, String role, String name}) _resolveSender() {
    final user = ref.read(authProvider).user;
    if (user != null) {
      return (id: user.id, role: user.role, name: user.fullName);
    }
    return (
      id: widget.booking.clientId,
      role: 'client',
      name: widget.booking.clientName ?? 'Client',
    );
  }

  Future<void> _send(String text, {String messageType = 'text'}) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty || _sending) return;
    final sender = _resolveSender();

    setState(() {
      _sending = true;
      _errorText = null;
    });

    try {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(
            bookingId: widget.booking.id,
            businessId: widget.booking.businessId,
            senderId: sender.id,
            senderRole: sender.role,
            senderName: sender.name,
            body: cleaned,
            messageType: messageType,
          );
      if (messageType == 'text') {
        _inputCtrl.clear();
      }
      if (!mounted) return;
      setState(() => _sending = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _errorText = AppErrorFormatter.format(
          e,
          context: AppErrorContext.general,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    final authUser = ref.watch(authProvider).user;
    final viewerId = authUser?.id ?? widget.booking.clientId;
    final isClientViewer = (authUser?.role ?? 'client') == 'client';
    final quickReplies = isClientViewer
        ? _clientQuickReplies
        : _clinicQuickReplies;
    final messages = ref.watch(bookingMessagesProvider(widget.booking.id));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            // Sheet Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Booking Messages',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.booking.displayServiceSummary} • #${widget.booking.formattedId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close chat',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),

            // Message Thread
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No messages yet. Send a quick update or question below.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: textSecondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.all(16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        return _MessageBubble(
                          message: msg,
                          isMine: msg.senderId == viewerId,
                          isDark: isDark,
                        );
                      },
                    ),
            ),

            // Quick Replies Strip
            SizedBox(
              height: 46,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                scrollDirection: Axis.horizontal,
                itemCount: quickReplies.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final label = quickReplies[index];
                  return ActionChip(
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    backgroundColor: surface,
                    side: BorderSide(color: borderColor),
                    onPressed: _sending
                        ? null
                        : () => _send(label, messageType: 'quick_reply'),
                  );
                },
              ),
            ),

            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _errorText!,
                    style: TextStyle(
                      fontSize: 12,
                      color: NeumorphicColors.errorFor(isDark),
                    ),
                  ),
                ),
              ),

            // Composer Bar
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('booking_chat_input'),
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (val) => _send(val),
                      decoration: InputDecoration(
                        hintText: 'Write a message...',
                        isDense: true,
                        filled: true,
                        fillColor: surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: borderColor),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('booking_chat_send_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NeumorphicColors.tealPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _sending ? null : () => _send(_inputCtrl.text),
                    child: const Icon(
                      Icons.send_rounded,
                      size: 20,
                      semanticLabel: 'Send message',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final BookingMessage message;
  final bool isMine;
  final bool isDark;

  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bubbleBg = isMine
        ? NeumorphicColors.tealPrimary
        : (isDark ? NeumorphicColors.darkHighlight : Colors.white);
    final bodyColor = isMine
        ? Colors.white
        : (isDark
              ? NeumorphicColors.darkTextPrimary
              : NeumorphicColors.lightTextPrimary);
    final metaColor = isMine
        ? Colors.white.withValues(alpha: 0.85)
        : (isDark
              ? NeumorphicColors.darkTextSecondary
              : NeumorphicColors.lightTextSecondary);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: bubbleBg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
            border: isMine
                ? null
                : Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${message.senderName} • ${message.formattedTime}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: metaColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message.body,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: bodyColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
