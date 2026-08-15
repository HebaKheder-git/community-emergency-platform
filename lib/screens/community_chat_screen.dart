// lib/screens/community_chat_screen.dart

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../models/chat_message.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/auth/auth_cubit.dart';
import '../cubits/auth/auth_state.dart';
import '../widgets/unverified_access_notice.dart';
import '../cubits/chat/chat_cubit.dart';
import '../cubits/chat/chat_state.dart';
import 'package:geolocator/geolocator.dart';
import '../screens/member_profile_screen.dart'; // add near the other imports
import '../cubits/emergency_group/emergency_group_cubit.dart';
import '../core/api_exception.dart'; // NEW — for reportMessage's error handling
import 'package:flutter/gestures.dart'; // NEW — for tappable links in chat bubbles
import '../core/external_link_launcher.dart'; // NEW — shared link opener (has clipboard fallback)

// ════════════════════════════════════════════════════════════════════════════
// CommunityChatScreen
//
// Shown when "Chat" is tapped in the bottom navigation bar.
// Features:
//  • Group header with avatar + REAL name + REAL members subtitle, tappable
//    to open a member-list sheet showing who's online / when they were last seen
//  • Scrollable message list (text, image-attachment, quoted-reply bubbles)
//  • Outgoing (right-aligned, borderless) and incoming (left-aligned, white
//    card) bubble styles matching the Figma exactly
//  • Tick / double-tick read status for outgoing messages, driven live by
//    the `.messages.read` socket event
//  • "X is typing…" indicator, driven live by the `.user.typing` socket event
//  • Input bar with paperclip (attach), message field, emoji-moon icon, and
//    a mic icon (idle) that swaps to a send arrow when text is present
//  • Image picker integration: selecting a photo appends an image-attachment
//    bubble to the list
//  • Voice recording UX: long-press mic → shows a recording indicator (no
//    real audio recording — wire up when Qubit / audio plugin is ready)
// ════════════════════════════════════════════════════════════════════════════


// NEW — programmatically darkens AppColors.primaryRed for gradients. Using
// HSL math instead of a second hardcoded hex means this adapts to whatever
// exact red app_theme.dart defines, rather than guessing a shade that might
// not match.
Color _darken(Color color, [double amount = .12]) {
  final hsl = HSLColor.fromColor(color);
  final darkened = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));
  return darkened.toColor();
}


class CommunityChatScreen extends StatefulWidget {
  // CHANGED — no more selectedNavIndex/onNavTap/hasUnread params. This
  // screen used to render its own Scaffold + bottom nav bar (as if it were
  // a standalone pushed route) and needed those to keep that nav bar in
  // sync. Now it's just body content living inside HomeScreen's
  // IndexedStack — HomeScreen owns the Scaffold, the nav bar, and all tab
  // switching. See home_screen.dart for the new structure.
  const CommunityChatScreen({super.key});

  @override
  State<CommunityChatScreen> createState() => _CommunityChatScreenState();
}

class _CommunityChatScreenState extends State<CommunityChatScreen> {
  final ChatCubit _chatCubit = ChatCubit();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    // CHANGED — no longer touches ChatNotificationListener here. With
    // IndexedStack, this screen is built once and stays mounted for the
    // whole session (initState only fires once, ever), so it can't
    // reliably answer "is chat visible right now" anymore — HomeScreen's
    // _onNavTap is the single source of truth for that now.
    _chatCubit.loadMessages();
    _scrollController.addListener(_onScroll);
    _textController.addListener(() {
      final hasText = _textController.text.trim().isNotEmpty;
      if (hasText != _hasText) setState(() => _hasText = hasText);
      _chatCubit.onTypingTextChanged(_textController.text); // drives the typing indicator for others
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _onScroll() {
    if (_scrollController.position.pixels <= 100) {
      _chatCubit.loadOlderMessages();
    }
  }

  @override
  void dispose() {
    // NOTE: with IndexedStack keeping this screen permanently mounted,
    // dispose() now effectively only runs when the whole app/HomeScreen is
    // torn down (e.g. logout) — not on ordinary tab switches anymore.
    _textController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _chatCubit.close();
    super.dispose();
  }

  // ── helpers ────────────────────────────────────────────────────────────────

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendText() {
    final body = _textController.text.trim();
    if (body.isEmpty) return;
    _chatCubit.sendMessage(body);
    _textController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final List<XFile> picked = await picker.pickMultiImage(imageQuality: 80);
    if (picked.isEmpty || !mounted) return;

    for (final xfile in picked) {
      final file = File(xfile.path);
      final sizeBytes = await file.length();
      if (sizeBytes > 2 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${xfile.name} is over 2MB and was skipped.')),
        );
        continue;
      }
      // Server accepts one attachment per message, so each picked photo
      // goes out as its own message.
      await _chatCubit.sendImage(file);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  // NEW — confirmation before sharing location, matches the same
  // bottom-sheet language as the report/already-reported sheets elsewhere
  // in this screen instead of a generic AlertDialog.
  Future<bool> _confirmSendLocation() async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.primaryRed.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.location_on_rounded, color: AppColors.primaryRed, size: 28),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Share your current location?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                const Text(
                  'A Google Maps link to where you are right now will be sent to everyone in this group chat.',
                  style: TextStyle(fontSize: 13, color: AppColors.textGrey),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primaryRed),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => Navigator.pop(sheetContext, false),
                        child: const Text('Cancel', style: TextStyle(color: AppColors.primaryRed)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryRed,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => Navigator.pop(sheetContext, true),
                        child: const Text('Send location', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _sendCurrentLocation() async {
    final confirmed = await _confirmSendLocation(); // NEW — ask before touching GPS at all
    if (!confirmed || !mounted) return;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw 'Location services are turned off on this device.';

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw 'Location permission denied.';
      }
      if (permission == LocationPermission.deniedForever) {
        throw 'Location permission is permanently denied. Enable it from Settings.';
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final mapsUrl = 'https://www.google.com/maps?q=${position.latitude},${position.longitude}';
      _chatCubit.sendMessage('📍 My current location: $mapsUrl');
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is String ? e : 'Could not get your location.')),
      );
    }
  }

 // CHANGED — was _startRecording/_stopRecording driving a recording-UI
  // long-press; with no real recording implemented yet and _RecordingBar
  // removed, the mic is now a plain tap that just explains it's not ready.
  //void _onMicTap() {
  //  ScaffoldMessenger.of(context).showSnackBar(
  //    const SnackBar(content: Text("Sending voice messages isn't supported by the server yet.")),
  //  );
  //}


  // ── NEW — spam report sheet ────────────────────────────────────────────

  void _showReportSheet(ChatMessage message) {
    if (message.isReportedSpam??false) {
      _showAlreadyReportedSheet();
      return;
    }

    final detailsController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.flag_outlined, color: AppColors.primaryRed),
                  SizedBox(width: 8),
                  Text(
                    'Report spam message',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                message.senderName.isNotEmpty
                    ? 'Report ${message.senderName} for spamming the group chat?'
                    : 'Report this message as spam?',
                style: const TextStyle(fontSize: 13, color: AppColors.textGrey),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: detailsController,
                maxLines: 3,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Add details (optional)',
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.primaryRed),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Cancel', style: TextStyle(color: AppColors.primaryRed)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _submitReport(message, detailsController.text);
                      },
                      child: const Text('Report', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAlreadyReportedSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: AppColors.primaryRed, size: 32),
                const SizedBox(height: 10),
                const Text(
                  "You've already reported this message.\nOur team will review it.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textDark),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryRed),
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Close', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitReport(ChatMessage message, String details) async {
    try {
      await _chatCubit.reportMessage(message, details: details.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message reported. Thanks for keeping the group safe.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  // ── NEW — members subtitle + member-list sheet ─────────────────────────

  /// "You, Zein and Yosef" — built from the real roster instead of hardcoded.
  String _membersSubtitle(ChatState state) {
    if (state.members.isEmpty) return '';
    final others = state.members
        .where((m) => m.id != state.myId)
        .map((m) => m.name)
        .where((n) => n.isNotEmpty)
        .toList();
    if (others.isEmpty) return 'Just you';
    if (others.length == 1) return 'You and ${others.first}';
    return 'You, ${others.sublist(0, others.length - 1).join(', ')} and ${others.last}';
  }

  String _formatLastSeen(DateTime? dt) {
    if (dt == null) return 'Offline';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Last seen just now';
    if (diff.inMinutes < 60) return 'Last seen ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Last seen ${diff.inHours}h ago';
    return 'Last seen ${diff.inDays}d ago';
  }

  void _showMembersSheet(ChatState state) {
    final mainContext = context;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final members = state.members;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'Group members',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No member info available right now.',
                    style: TextStyle(color: AppColors.textGrey),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: members.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final m = members[index];
                      final isMe = m.id == state.myId;
                      return ListTile(
                        leading: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: const Color(0xFFFFF0EF),
                              backgroundImage: (m.avatarUrl != null && m.avatarUrl!.isNotEmpty)
                                  ? NetworkImage(m.avatarUrl!)
                                  : null,
                              child: (m.avatarUrl == null || m.avatarUrl!.isEmpty)
                                  ? Text(
                                      m.name.isNotEmpty ? m.name[0].toUpperCase() : '?',
                                      style: const TextStyle(
                                        color: AppColors.primaryRed,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
                            ),
                            if (m.isOnline)
                              Positioned(
                                right: -1,
                                bottom: -1,
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF34C759),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Text(isMe ? '${m.name} (You)' : m.name),
                        subtitle: Text(
                          m.isOnline ? 'Online' : _formatLastSeen(m.lastSeenAt),
                          style: TextStyle(
                            fontSize: 12,
                            color: m.isOnline ? const Color(0xFF34C759) : AppColors.textGrey,
                          ),
                        ),
                        trailing: isMe
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.person_outline_rounded,
                                    color: AppColors.primaryRed),
                                tooltip: 'View profile',
                                onPressed: () {
                                  final groupId = mainContext.read<EmergencyGroupCubit>().state.homeGroupInfo?.groupId;
                                  if (groupId == null) {
                                    ScaffoldMessenger.of(mainContext).showSnackBar(
                                      const SnackBar(
                                          content: Text('Could not determine your group.')),
                                    );
                                    return;
                                  }
                                  Navigator.pop(sheetContext);
                                  Navigator.push(
                                    mainContext,
                                    MaterialPageRoute(
                                      builder: (_) => MemberProfileScreen(
                                        userId: m.id,
                                        groupId: groupId,
                                        initialName: m.name,
                                        initialAvatarUrl: m.avatarUrl,
                                      ),
                                    ),
                                  );
                                },
                              ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }


  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _chatCubit,
      child: BlocConsumer<ChatCubit, ChatState>(
        listener: (context, chatState) {
          if (chatState.status == ChatStatus.loaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          }
        },
        builder: (context, chatState) {
          // CHANGED — no more Scaffold/bottomNavigationBar here; HomeScreen
          // owns those now (see home_screen.dart). This just returns the
          // header + body content as a plain Column, filling whatever
          // space HomeScreen's IndexedStack gives it.
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.18],
                colors: [
                  AppColors.primaryRed.withOpacity(0.05),
                  const Color(0xFFF7F7F8),
                ],
              ),
            ),
            child: Column(
              children: [
                _buildAppBar(chatState),
                Expanded(
                  child: BlocBuilder<AuthCubit, AuthState>(
                    builder: (context, authState) {
                      final verified = authState.isTrusted;
                      if (!verified) return const UnverifiedAccessNotice();
                      return _buildChatBody(chatState);
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // NEW — header now shows the real group name/members and is tappable.
  // Returns a PreferredSize widget (originally sized for Scaffold.appBar);
  // it renders fine as a plain Column child too — the preferredSize hint
  // is just ignored by Column, which is harmless here.
  PreferredSizeWidget _buildAppBar(ChatState chatState) {
    final anyOnline = chatState.members.any((m) => m.isOnline && m.id != chatState.myId);

    return PreferredSize(
      preferredSize: const Size.fromHeight(76),
      child: SafeArea(
        bottom: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            // CHANGED — was a soft red-tinted boxShadow, which read as an
            // unwanted glow/halo under the whole header. A plain hairline
            // border separates it from the message list just as clearly,
            // without any color bleeding into it.
            border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0), width: 1)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _showMembersSheet(chatState),
                  child: Row(
                    children: [
                      // Gradient-ring avatar with a soft glow — the header's
                      // one deliberate accent moment.
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [AppColors.primaryRed, _darken(AppColors.primaryRed, .18)],
                              ),
                              // CHANGED — dropped the boxShadow glow; the
                              // gradient ring itself is enough of an accent.
                            ),
                            child: const CircleAvatar(
                              backgroundColor: Color(0xFFFFF0EF),
                              // CHANGED — shield instead of a generic group
                              // icon, ties to "Soteria" (goddess of safety).
                              // Swap back to Icons.group_outlined if you'd
                              // rather keep it literal.
                              child: Icon(Icons.shield_outlined, color: AppColors.primaryRed, size: 22),
                            ),
                          ),
                          if (anyOnline)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF34C759),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2.5),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              chatState.groupName ?? 'Community Group',
                              overflow: TextOverflow.ellipsis,
                              // CHANGED — dark text instead of red, so red
                              // reads as an accent rather than competing
                              // with the gradient bubbles/send button.
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                if (anyOnline)
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.only(right: 5),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF34C759),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                Flexible(
                                  child: Text(
                                    _membersSubtitle(chatState),
                                    overflow: TextOverflow.ellipsis,
                                    // CHANGED — was turning the whole names
                                    // string green whenever ANY member was
                                    // online, misleadingly implying every
                                    // listed name is online. The dot to the
                                    // left is already the online signal —
                                    // the text stays neutral grey.
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textGrey,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.primaryRed.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.info_outline_rounded, color: AppColors.primaryRed, size: 21),
                  onPressed: () => _showMembersSheet(chatState),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Extracted from build() so both this and the appBar read from the same
  // outer chatState — previously the appBar was built outside any BlocBuilder
  // at all, which is why it could never show real data.
  Widget _buildChatBody(ChatState chatState) {
    if (chatState.status == ChatStatus.initial || chatState.status == ChatStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (chatState.status == ChatStatus.noHomeGroup) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            "You haven't joined your home emergency group yet — "
            "join one to unlock its chat.",
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (chatState.status == ChatStatus.failure && chatState.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(chatState.errorMessage ?? 'Something went wrong.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _chatCubit.loadMessages,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            itemCount: chatState.messages.length + (chatState.isLoadingMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (chatState.isLoadingMore && index == 0) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                );
              }
              final msgIndex = chatState.isLoadingMore ? index - 1 : index;
              final msg = chatState.messages[msgIndex];
              final prevMsg = msgIndex > 0 ? chatState.messages[msgIndex - 1] : null;
              final showSenderName = msg.sender == MessageSender.other &&
                  msg.senderName.isNotEmpty &&
                  (prevMsg == null ||
                      prevMsg.senderName != msg.senderName ||
                      prevMsg.sender != MessageSender.other);
              return _ChatBubble(message: msg, showSenderName: showSenderName,
              onLongPress: msg.sender == MessageSender.other
                    ? () => _showReportSheet(msg)
                    : null,
              );
            },
          ),
        ),
        // NEW — "X is typing…" as a floating pill instead of a full-width
        // bar, matches the lighter, card-based feel of the redesign.
        if (chatState.typingUserNames.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(left: 12, bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              child: Text(
                chatState.typingUserNames.length == 1
                    ? '${chatState.typingUserNames.first} is typing…'
                    : '${chatState.typingUserNames.join(', ')} are typing…',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primaryRed,
                  fontWeight: FontWeight.w600,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
        _ChatInputBar(
          controller: _textController,
          hasText: _hasText,
          onAttach: _pickImage,
          onSend: _sendText,// CHANGED — was onMicStart/onMicEnd
          onLocationTap: _sendCurrentLocation,
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// _ChatBubble
// ════════════════════════════════════════════════════════════════════════════

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final bool showSenderName;
  final VoidCallback? onLongPress; // NEW — null for own messages (nothing to report)

  const _ChatBubble({
    required this.message,
    required this.showSenderName,
    this.onLongPress, // NEW
  });

  @override
  Widget build(BuildContext context) {
    final isMe = message.sender == MessageSender.me;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isMe) const Spacer(flex: 2),
          Flexible(
            flex: 5,
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // Sender name label for incoming messages
                if (showSenderName)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 3),
                    child: Text(
                      message.senderName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                // NEW — long-press → report sheet (see _showReportSheet in
                // _CommunityChatScreenState). A subtle red ring flashes the
                // bubble briefly so the press registers visually, since
                // there's no context menu popping up to confirm it for them.
                GestureDetector(
                  onLongPress: onLongPress == null
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          onLongPress!();
                        },
                  child: message.isReportedSpam??false
                      ? Opacity(opacity: 0.6, child: _buildBubbleContent(isMe))
                      : _buildBubbleContent(isMe),
                ),
                if (message.isReportedSpam??false)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.flag_rounded, size: 11, color: AppColors.textGrey),
                        SizedBox(width: 3),
                        Text('Reported', style: TextStyle(fontSize: 10, color: AppColors.textGrey)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (!isMe) const Spacer(flex: 2),
        ],
      ),
    );
  }

  Widget _buildBubbleContent(bool isMe) {
    switch (message.type) {
      case MessageType.text:
        return _TextBubble(message: message, isMe: isMe);
      case MessageType.image:
        return _ImageBubble(message: message, isMe: isMe);
      //case MessageType.voice:
      //  return _VoiceBubble(message: message, isMe: isMe);
      case MessageType.file:
        return _FileBubble(message: message, isMe: isMe);
    }
  }
}

// ─── Text bubble ────────────────────────────────────────────────────────────

class _TextBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;

  const _TextBubble({required this.message, required this.isMe});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        // CHANGED — sent bubbles now carry the brand's red gradient;
        // received bubbles stay clean white with a hairline red-tinted
        // border instead of a shadow-only card.
        gradient: isMe
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primaryRed, _darken(AppColors.primaryRed, .12)],
              )
            : null,
        color: isMe ? null : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: isMe ? const Radius.circular(18) : const Radius.circular(4),
          bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(18),
        ),
        border: isMe ? null : Border.all(color: AppColors.primaryRed.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: isMe ? AppColors.primaryRed.withOpacity(0.22) : Colors.black.withOpacity(0.04),
            blurRadius: isMe ? 10 : 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.replyToSenderName != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isMe ? Colors.white.withOpacity(0.14) : const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(
                    color: isMe ? Colors.white.withOpacity(0.7) : AppColors.primaryRed,
                    width: 3,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message.replyToSenderName!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isMe ? Colors.white : AppColors.primaryRed,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message.replyToText ?? '',
                    style: TextStyle(
                      fontSize: 12,
                      color: isMe ? Colors.white.withOpacity(0.85) : AppColors.textGrey,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: _LinkifiedText(
                  text: message.text ?? '',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    color: isMe ? Colors.white : AppColors.textDark,
                  ),
                  // CHANGED — link needs to read on both backgrounds: a
                  // light underline on the red gradient (isMe), the brand
                  // red underline on white received bubbles.
                  linkColor: isMe ? Colors.white : AppColors.primaryRed,
                ),
              ),
              const SizedBox(width: 8),
              // CHANGED — onTint tells _TimeAndTick it's sitting on the red
              // gradient, not white, so text/ticks switch to light colors.
              _TimeAndTick(time: message.time, isMe: isMe, isRead: message.isRead, onTint: isMe),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Image attachment bubble ─────────────────────────────────────────────────

class _ImageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;

  const _ImageBubble({required this.message, required this.isMe});

  @override
  Widget build(BuildContext context) {
    return GestureDetector( // NEW — tap opens the photo full-screen
      onTap: () => _openFullImage(context),
      child: Container(
        width: 230,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: isMe ? const Radius.circular(18) : const Radius.circular(4),
            bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(18),
          ),
          border: Border.all(color: AppColors.primaryRed.withOpacity(0.1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // NEW — Hero tag matches _FullScreenImageViewer below, so the
            // thumbnail visibly expands into the full view instead of a
            // hard cut.
            Hero(
              tag: 'chat-image-${message.id}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: _buildThumbnail(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message.fileName ?? '',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryRed,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  message.fileSize ?? '',
                  style: const TextStyle(fontSize: 12, color: AppColors.primaryRed),
                ),
                _TimeAndTick(time: message.time, isMe: isMe, isRead: message.isRead),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // NEW — pushes the full photo with a fade + Hero-expand transition.
  // No-ops if there's genuinely nothing to show yet (shouldn't happen in
  // practice — _buildThumbnail already falls back to a placeholder icon —
  // but guards against a stray tap on that placeholder before a caption-
  // only optimistic message resolves).
  void _openFullImage(BuildContext context) {
    final url = message.imageUrl;
    if (url == null || url.isEmpty) return;

    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (_, __, ___) => _FullScreenImageViewer(
          imageUrl: url,
          heroTag: 'chat-image-${message.id}',
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  // NEW — three cases: a local file we just picked (File.existsSync()), a
  // remote URL from the server (Image.network), or nothing usable yet
  // (grey placeholder — also what a broken/unreachable URL falls back to
  // via errorBuilder, so a bad attachment link never crashes the bubble).
  Widget _buildThumbnail() {
    final url = message.imageUrl;
    if (url == null || url.isEmpty) return _placeholder();

    final isRemote = url.startsWith('http://') || url.startsWith('https://');

    if (!isRemote) {
      final file = File(url);
      if (file.existsSync()) {
        return Image.file(file, width: 90, height: 70, fit: BoxFit.cover);
      }
      return _placeholder();
    }

    return Image.network(
      url,
      width: 90,
      height: 70,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: 90,
          height: 70,
          color: const Color(0xFFE8E8E8),
          child: const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) => _placeholder(),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 90,
      height: 70,
      color: const Color(0xFFE8E8E8),
      child: const Icon(Icons.image_outlined, color: Color(0xFFADADAD), size: 32),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// _FullScreenImageViewer — NEW
// ════════════════════════════════════════════════════════════════════════════

class _FullScreenImageViewer extends StatelessWidget {
  final String imageUrl;
  final String heroTag;

  const _FullScreenImageViewer({required this.imageUrl, required this.heroTag});

  @override
  Widget build(BuildContext context) {
    final isRemote = imageUrl.startsWith('http://') || imageUrl.startsWith('https://');

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: Hero(
                tag: heroTag,
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: isRemote
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const Center(
                              child: CircularProgressIndicator(color: Colors.white),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) => const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white54,
                            size: 64,
                          ),
                        )
                      : Image.file(File(imageUrl), fit: BoxFit.contain),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Voice bubble ────────────────────────────────────────────────────────────

//class _VoiceBubble extends StatefulWidget {
//  final ChatMessage message;
//  final bool isMe;
//
//  const _VoiceBubble({required this.message, required this.isMe});
//
//  @override
//  State<_VoiceBubble> createState() => _VoiceBubbleState();
//}
//
//class _VoiceBubbleState extends State<_VoiceBubble> {
//  bool _playing = false;
//
//  @override
//  Widget build(BuildContext context) {
//    return Container(
//      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
//      decoration: BoxDecoration(
//        color: Colors.white,
//        borderRadius: BorderRadius.only(
//          topLeft: const Radius.circular(18),
//          topRight: const Radius.circular(18),
//          bottomLeft: widget.isMe ? const Radius.circular(18) : const Radius.circular(4),
//          bottomRight: widget.isMe ? const Radius.circular(4) : const Radius.circular(18),
//        ),
//        boxShadow: [
//          BoxShadow(
//            color: Colors.black.withOpacity(0.05),
//            blurRadius: 4,
//            offset: const Offset(0, 1),
//          ),
//        ],
//      ),
//      child: Row(
//        mainAxisSize: MainAxisSize.min,
//        children: [
//          GestureDetector(
//            onTap: () => setState(() => _playing = !_playing),
//            child: Icon(
//              _playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
//              color: AppColors.primaryRed,
//              size: 34,
//            ),
//          ),
//          const SizedBox(width: 8),
//          // Waveform placeholder
//          Row(
//            children: List.generate(
//              18,
//              (i) => Container(
//                margin: const EdgeInsets.symmetric(horizontal: 1.5),
//                width: 3,
//                height: (i % 4 == 0
//                        ? 18
//                        : i % 3 == 0
//                            ? 14
//                            : 8)
//                    .toDouble(),
//                decoration: BoxDecoration(
//                  color: AppColors.primaryRed.withOpacity(0.55),
//                  borderRadius: BorderRadius.circular(2),
//                ),
//              ),
//            ),
//          ),
//          const SizedBox(width: 8),
//          Text(
//            widget.message.voiceDuration ?? '0:00',
//            style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
//          ),
//          const SizedBox(width: 6),
//          _TimeAndTick(
//            time: widget.message.time,
//            isMe: widget.isMe,
//            isRead: widget.message.isRead,
//          ),
//        ],
//      ),
//    );
//  }
//}

// ─── Generic file bubble ─────────────────────────────────────────────────────

class _FileBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;

  const _FileBubble({required this.message, required this.isMe});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.insert_drive_file_outlined, color: AppColors.primaryRed, size: 28),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message.fileName ?? 'File', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(message.fileSize ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
            ],
          ),
          const SizedBox(width: 10),
          _TimeAndTick(time: message.time, isMe: isMe, isRead: message.isRead),
        ],
      ),
    );
  }
}

// ─── Time + tick widget ───────────────────────────────────────────────────────

class _TimeAndTick extends StatelessWidget {
  final String time;
  final bool isMe;
  final bool isRead;
  final bool onTint; // NEW — true when sitting on the red gradient bubble

  const _TimeAndTick({
    required this.time,
    required this.isMe,
    required this.isRead,
    this.onTint = false, // NEW
  });

  @override
  Widget build(BuildContext context) {
    final timeColor = onTint ? Colors.white.withOpacity(0.75) : AppColors.textGrey;
    final tickColor = onTint
        ? (isRead ? Colors.white : Colors.white.withOpacity(0.7))
        : (isRead ? AppColors.primaryRed : AppColors.textGrey);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(time, style: TextStyle(fontSize: 10.5, color: timeColor, fontWeight: FontWeight.w500)),
        if (isMe) ...[
          const SizedBox(width: 3),
          Icon(
            isRead ? Icons.done_all_rounded : Icons.done_rounded,
            size: 13,
            color: tickColor,
          ),
        ],
      ],
    );
  }
}

// ─── Linkified text ───────────────────────────────────────────────────────

// NEW — renders message text with any http(s) URL inside it as a tappable
// link (this is what makes the location message's Google Maps URL
// actually openable, instead of just looking like a link). A separate
// StatefulWidget rather than inline TextSpans in _TextBubble so the
// TapGestureRecognizers it creates get disposed properly instead of
// leaking on every rebuild.


class _LinkifiedText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color linkColor;

  const _LinkifiedText({
    required this.text,
    required this.style,
    required this.linkColor,
  });

  @override
  State<_LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<_LinkifiedText> {
  static final RegExp _urlRegex = RegExp(r'(https?://[^\s]+)');
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _urlRegex.allMatches(widget.text);
    if (matches.isEmpty) {
      // CHANGED — SelectableText instead of Text: long-press now selects
      // and shows the standard Copy toolbar, same as any normal chat app.
      return SelectableText(widget.text, style: widget.style);
    }

    final spans = <TextSpan>[];
    int cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }
      final url = widget.text.substring(match.start, match.end);
      final recognizer = TapGestureRecognizer()..onTap = () => _openLink(url);
      _recognizers.add(recognizer);
      spans.add(TextSpan(
        text: url,
        style: TextStyle(color: widget.linkColor, decoration: TextDecoration.underline, decorationColor: widget.linkColor,),
        recognizer: recognizer,
      ));
      cursor = match.end;
    }
    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }

    // CHANGED — SelectableText.rich supports the same per-span
    // TapGestureRecognizer trick Text.rich does, so the link still opens
    // on tap while the rest of the message is still select-and-copyable.
    return SelectableText.rich(
      TextSpan(style: widget.style, children: spans),
    );
  }

  // CHANGED — was calling url_launcher directly; now routes through the
  // app's shared launcher, so a device with no browser/maps app installed
  // falls back to copying the link to the clipboard instead of silently
  // doing nothing, same as every other external link in the app.
  Future<void> _openLink(String url) async {
    await ExternalLinkLauncher.website(context, url: url);
  }
}


// ════════════════════════════════════════════════════════════════════════════
// _RecordingBar
// ════════════════════════════════════════════════════════════════════════════

//class _RecordingBar extends StatelessWidget {
//  final int seconds;
//
//  const _RecordingBar({required this.seconds});
//
//  @override
//  Widget build(BuildContext context) {
//    final min = (seconds ~/ 60).toString().padLeft(1, '0');
//    final sec = (seconds % 60).toString().padLeft(2, '0');
//    return Container(
//      color: Colors.white,
//      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
//      child: Row(
//        children: [
//          const Icon(Icons.mic_rounded, color: AppColors.primaryRed),
//          const SizedBox(width: 10),
//          Text(
//            'Recording  $min:$sec',
//            style: const TextStyle(
//              fontSize: 14,
//              color: AppColors.primaryRed,
//              fontWeight: FontWeight.w600,
//            ),
//          ),
//          const Spacer(),
//          const Text(
//            'Slide to cancel',
//            style: TextStyle(fontSize: 13, color: AppColors.textGrey),
//          ),
//        ],
//      ),
//    );
//  }
//}

// ════════════════════════════════════════════════════════════════════════════
// _ChatInputBar
// ════════════════════════════════════════════════════════════════════════════

class _ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool hasText;
  final VoidCallback onAttach;
  final VoidCallback onSend; // CHANGED — plain tap, no more long-press-to-record
  final VoidCallback onLocationTap;

  const _ChatInputBar({
    required this.controller,
    required this.hasText,
    required this.onAttach,
    required this.onSend, // CHANGED
    required this.onLocationTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _RoundIconButton(icon: Icons.attach_file_rounded, onTap: onAttach),
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F8),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.primaryRed.withOpacity(0.12)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        minLines: 1,
                        maxLines: 4,
                        style: const TextStyle(fontSize: 15, color: AppColors.textDark),
                        decoration: const InputDecoration(
                          hintText: 'Message',
                          hintStyle: TextStyle(fontSize: 15, color: AppColors.textGrey),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                      ),
                    ),
                    GestureDetector(
                      onTap: onLocationTap,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Icon(Icons.location_on_outlined, color: AppColors.primaryRed.withOpacity(0.7), size: 21),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // CHANGED — circular gradient send/mic button instead of a bare
            // icon; this is the input bar's one deliberate accent.
            GestureDetector(
              onTap: hasText ? onSend : null, // CHANGED — no more long-press
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primaryRed, _darken(AppColors.primaryRed, .15)],
                  ),
                  boxShadow: [
                    BoxShadow(color: AppColors.primaryRed.withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 3)),
                  ],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child:Icon(
                    hasText ? Icons.send_rounded : Icons.send_rounded , // CHANGED — no more mic icon, just a disabled state
                    key: ValueKey(hasText ? 'send' : null ),
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// NEW — small reusable circular button for the input bar's attach action.
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: AppColors.primaryRed.withOpacity(0.08), shape: BoxShape.circle),
        child: Icon(icon, color: AppColors.primaryRed, size: 21),
      ),
    );
  }
}