import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/widgets/user_avatar.dart';
import 'package:private_connect/features/connections/data/connection_repository.dart';
import 'package:private_connect/features/connections/domain/connection_model.dart';
import 'package:private_connect/features/connections/presentation/connections_provider.dart';
import 'package:private_connect/features/connections/presentation/direct_connect_helper.dart';

class FindPeopleScreen extends ConsumerStatefulWidget {
  const FindPeopleScreen({super.key});

  @override
  ConsumerState<FindPeopleScreen> createState() => _FindPeopleScreenState();
}

class _FindPeopleScreenState extends ConsumerState<FindPeopleScreen> {
  static const List<String> _alphabet = [
    'All',
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _isLoading = false;
  String? _error;
  String _selectedLetter = 'All';
  List<UserSearchItem> _results = [];
  final Set<String> _busyUserIds = {};

  @override
  void initState() {
    super.initState();
    _runSearch('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {
      _selectedLetter = value.trim().isEmpty ? 'All' : '';
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _runSearch(value);
    });
  }

  void _onSelectLetter(String letter) {
    _debounce?.cancel();
    setState(() {
      _selectedLetter = letter;
    });
    if (letter == 'All') {
      _searchCtrl.clear();
      _runSearch('');
    } else {
      _searchCtrl.text = letter.toLowerCase();
      _searchCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _searchCtrl.text.length),
      );
      _runSearch(letter);
    }
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await ref.read(connectionRepositoryProvider).searchUsers(trimmed);
      if (mounted) {
        setState(() {
          _results = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _sendRequest(UserSearchItem user) async {
    setState(() => _busyUserIds.add(user.id));
    try {
      await ref.read(connectionRepositoryProvider).sendRequest(user.id);
      ref.invalidate(connectionsOverviewProvider);
      await _runSearch(_searchCtrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Request sent to @${user.username}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  Future<void> _acceptRequest(UserSearchItem user) async {
    if (user.connectionId == null) return;
    setState(() => _busyUserIds.add(user.id));
    try {
      await ref.read(connectionRepositoryProvider).acceptRequest(user.connectionId!);
      ref.invalidate(connectionsOverviewProvider);
      await _runSearch(_searchCtrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Connected with ${user.displayName}!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  Future<void> _cancelOrDecline(UserSearchItem user) async {
    if (user.connectionId == null) return;
    setState(() => _busyUserIds.add(user.id));
    try {
      if (user.connectionStatus == 'pending_received') {
        await ref.read(connectionRepositoryProvider).declineRequest(user.connectionId!);
      } else {
        await ref.read(connectionRepositoryProvider).removeConnection(user.connectionId!);
      }
      ref.invalidate(connectionsOverviewProvider);
      await _runSearch(_searchCtrl.text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Find People'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _runSearch(_searchCtrl.text),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: 'Type name, @username, or single letter (e.g. a)...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => _onSelectLetter('All'),
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _alphabet.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final letter = _alphabet[idx];
                final selected = _selectedLetter == letter;
                return ChoiceChip(
                  label: Text(letter),
                  selected: selected,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => _onSelectLetter(letter),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _buildBody(colorScheme),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 40),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _runSearch(_searchCtrl.text),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isLoading && _results.isEmpty) {
      final q = _searchCtrl.text.trim();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            q.isEmpty
                ? 'No other users registered yet.'
                : 'No users found matching "$q"',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final user = _results[index];
        final isBusy = _busyUserIds.contains(user.id);

        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    UserAvatar(
                      displayName: user.displayName,
                      imageUrl: user.profileImage,
                      radius: 22,
                      isOnline: user.isOnline,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '@${user.username} • ${user.isOnline ? 'Online' : 'Offline'}',
                            style: TextStyle(
                              fontSize: 12,
                              color: user.isOnline
                                  ? const Color(0xFF22C55E)
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isBusy)
                      const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      _buildStatusAction(user),
                  ],
                ),
                if (user.connectionStatus == 'accepted') ...[
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _QuickDirectBtn(
                        icon: Icons.chat_bubble_outline,
                        label: 'Chat',
                        onTap: () => openDirectCommunication(
                          context,
                          ref,
                          peerUserId: user.id,
                          action: DirectAction.chat,
                        ),
                      ),
                      _QuickDirectBtn(
                        icon: Icons.call_outlined,
                        label: 'Voice',
                        onTap: () => openDirectCommunication(
                          context,
                          ref,
                          peerUserId: user.id,
                          action: DirectAction.audioCall,
                        ),
                      ),
                      _QuickDirectBtn(
                        icon: Icons.videocam_outlined,
                        label: 'Video',
                        onTap: () => openDirectCommunication(
                          context,
                          ref,
                          peerUserId: user.id,
                          action: DirectAction.videoCall,
                        ),
                      ),
                      _QuickDirectBtn(
                        icon: Icons.screen_share_outlined,
                        label: 'Share',
                        onTap: () => openDirectCommunication(
                          context,
                          ref,
                          peerUserId: user.id,
                          action: DirectAction.screenShare,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusAction(UserSearchItem user) {
    final compactFilledStyle = FilledButton.styleFrom(
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final compactOutlinedStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    switch (user.connectionStatus) {
      case 'accepted':
        return Chip(
          avatar: const Icon(Icons.check_circle, size: 16, color: Color(0xFF22C55E)),
          label: const Text('Connected', style: TextStyle(fontSize: 12)),
          visualDensity: VisualDensity.compact,
        );
      case 'pending_sent':
        return OutlinedButton(
          style: compactOutlinedStyle,
          onPressed: () => _cancelOrDecline(user),
          child: const Text('Requested'),
        );
      case 'pending_received':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Decline',
              icon: const Icon(Icons.close, color: Colors.redAccent),
              onPressed: () => _cancelOrDecline(user),
            ),
            FilledButton(
              style: compactFilledStyle,
              onPressed: () => _acceptRequest(user),
              child: const Text('Accept'),
            ),
          ],
        );
      default:
        return FilledButton.icon(
          style: compactFilledStyle,
          onPressed: () => _sendRequest(user),
          icon: const Icon(Icons.person_add_alt_1, size: 18),
          label: const Text('Connect'),
        );
    }
  }
}

class _QuickDirectBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickDirectBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: colorScheme.primary),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
