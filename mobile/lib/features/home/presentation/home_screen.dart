import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:private_connect/core/widgets/user_avatar.dart';
import 'package:private_connect/features/authentication/presentation/auth_provider.dart';
import 'package:private_connect/features/connections/data/connection_repository.dart';
import 'package:private_connect/features/connections/domain/connection_model.dart';
import 'package:private_connect/features/connections/presentation/connections_provider.dart';
import 'package:private_connect/features/connections/presentation/direct_connect_helper.dart';
import 'package:private_connect/features/portal/portal_provider.dart';
import 'package:private_connect/features/rooms/presentation/rooms_provider.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tabIndex = 0;
  final Set<String> _busyConnIds = {};

  Future<void> _respond(String connId, bool accept) async {
    setState(() => _busyConnIds.add(connId));
    try {
      if (accept) {
        await ref.read(connectionRepositoryProvider).acceptRequest(connId);
      } else {
        await ref.read(connectionRepositoryProvider).declineRequest(connId);
      }
      ref.invalidate(connectionsOverviewProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(accept ? 'Connection request accepted!' : 'Request declined')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyConnIds.remove(connId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final connectionsAsync = ref.watch(connectionsOverviewProvider);
    final roomsAsync = ref.watch(myRoomsProvider);
    final colorScheme = Theme.of(context).colorScheme;

    final pendingCount = connectionsAsync.valueOrNull?.incomingRequests.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Private Connect',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Lock Portal',
            icon: const Icon(Icons.lock_outline),
            onPressed: () {
              ref.read(isPrivateUnlockedProvider.notifier).state = false;
              context.go('/portal-gate');
            },
          ),
          IconButton(
            tooltip: 'Find People',
            icon: const Icon(Icons.person_search_rounded),
            onPressed: () => context.push('/people/search'),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () => context.push('/profile'),
              child: UserAvatar(
                displayName: user?.displayName ?? 'User',
                imageUrl: user?.profileImage,
                radius: 17,
                isOnline: true,
              ),
            ),
          ),
        ],
      ),
      body: _tabIndex == 0
          ? _buildDirectTab(context, connectionsAsync, user?.displayName, colorScheme)
          : _buildRoomsTab(context, roomsAsync, user?.displayName, colorScheme),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              child: const Icon(Icons.people_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              child: const Icon(Icons.people),
            ),
            label: 'Direct',
          ),
          const NavigationDestination(
            icon: Icon(Icons.meeting_room_outlined),
            selectedIcon: Icon(Icons.meeting_room),
            label: 'Rooms',
          ),
        ],
      ),
    );
  }

  Widget _buildDirectTab(
    BuildContext context,
    AsyncValue<ConnectionsOverview> connectionsAsync,
    String? displayName,
    ColorScheme colorScheme,
  ) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(connectionsOverviewProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Hello, ${displayName ?? 'there'}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Search by @username to connect, then chat, call, video call, or share screens directly.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.push('/people/search'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, color: colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Search @username to add a contact...',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  Icon(Icons.person_add_alt_1, size: 20, color: colorScheme.primary),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          connectionsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 36),
                    const SizedBox(height: 10),
                    Text(err.toString(), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => ref.invalidate(connectionsOverviewProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
            data: (overview) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (overview.incomingRequests.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          'Connection Requests',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(width: 8),
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: colorScheme.primary,
                          child: Text(
                            '${overview.incomingRequests.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...overview.incomingRequests.map((req) {
                      final busy = _busyConnIds.contains(req.id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                UserAvatar(
                                  displayName: req.peer.displayName,
                                  imageUrl: req.peer.profileImage,
                                  radius: 22,
                                  isOnline: req.peer.isOnline,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        req.peer.displayName,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '@${req.peer.username} wants to connect',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (busy)
                                  const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                else ...[
                                  IconButton(
                                    tooltip: 'Decline',
                                    icon: const Icon(Icons.close, color: Colors.redAccent),
                                    onPressed: () => _respond(req.id, false),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _respond(req.id, true),
                                    child: const Text('Accept'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 18),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Direct Contacts (${overview.contacts.length})',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 20),
                        onPressed: () => ref.invalidate(connectionsOverviewProvider),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (overview.contacts.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
                        child: Column(
                          children: [
                            Icon(
                              Icons.people_outline_rounded,
                              size: 46,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No contacts yet',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Search for a friend by @username and send them a request to unlock direct calls, chat, and screen sharing.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => context.push('/people/search'),
                              icon: const Icon(Icons.person_search),
                              label: const Text('Find People'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...overview.contacts.map((contact) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _DirectContactCard(contact: contact),
                      );
                    }),
                  if (overview.outgoingRequests.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Sent Requests (${overview.outgoingRequests.length})',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 8),
                    ...overview.outgoingRequests.map((req) {
                      return Card(
                        child: ListTile(
                          leading: UserAvatar(
                            displayName: req.peer.displayName,
                            imageUrl: req.peer.profileImage,
                            radius: 20,
                            isOnline: req.peer.isOnline,
                          ),
                          title: Text(
                            req.peer.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text('@${req.peer.username} • Pending acceptance'),
                          trailing: TextButton(
                            onPressed: () async {
                              await ref.read(connectionRepositoryProvider).removeConnection(req.id);
                              ref.invalidate(connectionsOverviewProvider);
                            },
                            child: const Text('Cancel'),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRoomsTab(
    BuildContext context,
    AsyncValue<List<dynamic>> roomsAsync,
    String? displayName,
    ColorScheme colorScheme,
  ) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(myRoomsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Private Rooms',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Start a group room or join with an 8-digit code.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _ActionCard(
                  icon: Icons.add_box_rounded,
                  title: 'Create Room',
                  subtitle: 'New 8-digit code',
                  color: colorScheme.primary,
                  onTap: () => context.push('/rooms/create'),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _ActionCard(
                  icon: Icons.pin_outlined,
                  title: 'Join Room',
                  subtitle: 'Enter 8-digit code',
                  color: colorScheme.secondary,
                  onTap: () => context.push('/rooms/join'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Active & Recent Rooms',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: () => ref.invalidate(myRoomsProvider),
              ),
            ],
          ),
          const SizedBox(height: 8),
          roomsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 36),
                    const SizedBox(height: 10),
                    Text(err.toString(), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => ref.invalidate(myRoomsProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
            data: (rooms) {
              if (rooms.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.meeting_room_outlined,
                          size: 44,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No active rooms yet',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Create a room or join one using an 8-digit invitation code.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: rooms.map((room) {
                  final createdLabel = DateFormat('MMM d, HH:mm').format(room.createdAt.toLocal());
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            room.isLocked ? Icons.lock : Icons.groups_rounded,
                            color: colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          room.roomName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Code: ${room.roomCode} • ${room.memberCount} member(s) • $createdLabel',
                        ),
                        trailing: Icon(
                          Icons.chevron_right,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        onTap: () => context.push('/rooms/${room.id}'),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DirectContactCard extends ConsumerWidget {
  final ConnectionItem contact;

  const _DirectContactCard({required this.contact});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final peer = contact.peer;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                UserAvatar(
                  displayName: peer.displayName,
                  imageUrl: peer.profileImage,
                  radius: 23,
                  isOnline: peer.isOnline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        peer.displayName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '@${peer.username} • ${peer.isOnline ? 'Online' : 'Offline'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: peer.isOnline
                              ? const Color(0xFF22C55E)
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ContactActionBtn(
                  icon: Icons.chat_bubble_outline,
                  label: 'Chat',
                  color: colorScheme.primary,
                  onTap: () => openDirectCommunication(
                    context,
                    ref,
                    peerUserId: peer.id,
                    action: DirectAction.chat,
                  ),
                ),
                _ContactActionBtn(
                  icon: Icons.call_outlined,
                  label: 'Voice Call',
                  color: const Color(0xFF22C55E),
                  onTap: () => openDirectCommunication(
                    context,
                    ref,
                    peerUserId: peer.id,
                    action: DirectAction.audioCall,
                  ),
                ),
                _ContactActionBtn(
                  icon: Icons.videocam_outlined,
                  label: 'Video Call',
                  color: colorScheme.secondary,
                  onTap: () => openDirectCommunication(
                    context,
                    ref,
                    peerUserId: peer.id,
                    action: DirectAction.videoCall,
                  ),
                ),
                _ContactActionBtn(
                  icon: Icons.screen_share_outlined,
                  label: 'Screen Share',
                  color: Colors.amberAccent,
                  onTap: () => openDirectCommunication(
                    context,
                    ref,
                    peerUserId: peer.id,
                    action: DirectAction.screenShare,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ContactActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
