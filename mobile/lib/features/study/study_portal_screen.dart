import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:private_connect/core/config/app_config.dart';

class StudyTopic {
  final String id;
  final String title;
  final String subject;
  final String note;
  final bool completed;

  const StudyTopic({
    required this.id,
    required this.title,
    required this.subject,
    required this.note,
    required this.completed,
  });

  StudyTopic copyWith({bool? completed, String? note}) {
    return StudyTopic(
      id: id,
      title: title,
      subject: subject,
      note: note ?? this.note,
      completed: completed ?? this.completed,
    );
  }
}

class SessionStudyFile {
  final String name;
  final String sizeLabel;
  final DateTime uploadedAt;

  const SessionStudyFile({
    required this.name,
    required this.sizeLabel,
    required this.uploadedAt,
  });
}

/// Dummy Study Material Portal.
/// All topics, progress, and uploaded files live strictly in RAM for the current
/// session and reset automatically when the app is closed and reopened.
class StudyPortalScreen extends ConsumerStatefulWidget {
  const StudyPortalScreen({super.key});

  @override
  ConsumerState<StudyPortalScreen> createState() => _StudyPortalScreenState();
}

class _StudyPortalScreenState extends ConsumerState<StudyPortalScreen> {
  final List<StudyTopic> _topics = [
    const StudyTopic(
      id: 't1',
      title: 'Arrays, Linked Lists & Stacks',
      subject: 'Data Structures',
      note: 'Revise time complexities and stack applications.',
      completed: false,
    ),
    const StudyTopic(
      id: 't2',
      title: 'Process Scheduling & Deadlocks',
      subject: 'Operating Systems',
      note: 'Review Round Robin and Banker’s algorithm.',
      completed: false,
    ),
    const StudyTopic(
      id: 't3',
      title: 'SQL Normalization (1NF - BCNF)',
      subject: 'Database Systems',
      note: 'Practice functional dependency examples.',
      completed: false,
    ),
    const StudyTopic(
      id: 't4',
      title: 'TCP/IP & HTTP/HTTPS Handshake',
      subject: 'Computer Networks',
      note: 'Compare 3-way handshake and TLS flow.',
      completed: false,
    ),
  ];

  final List<SessionStudyFile> _sessionFiles = [];

  Future<void> _pickAndAddSessionFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: false);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final kb = (file.size / 1024).toStringAsFixed(1);
      setState(() {
        _sessionFiles.insert(
          0,
          SessionStudyFile(
            name: file.name,
            sizeLabel: '$kb KB',
            uploadedAt: DateTime.now(),
          ),
        );
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Loaded "${file.name}" for this session only')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open file picker: $e')),
        );
      }
    }
  }

  Future<void> _showAddTopicDialog() async {
    final titleCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Study Topic'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Topic Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: subjectCtrl,
              decoration: const InputDecoration(labelText: 'Subject'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Quick Note (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (added == true && titleCtrl.text.trim().isNotEmpty) {
      setState(() {
        _topics.insert(
          0,
          StudyTopic(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            title: titleCtrl.text.trim(),
            subject: subjectCtrl.text.trim().isEmpty
                ? 'General'
                : subjectCtrl.text.trim(),
            note: noteCtrl.text.trim(),
            completed: false,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = ref.watch(appConfigProvider).isDarkMode;
    final completedCount = _topics.where((t) => t.completed).length;
    final progress = _topics.isEmpty ? 0.0 : completedCount / _topics.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Study Material',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to Light Theme' : 'Switch to Dark Theme',
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            onPressed: () =>
                ref.read(appConfigProvider.notifier).setDarkMode(!isDark),
          ),
          IconButton(
            tooltip: 'Lock',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => context.go('/portal-gate'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddTopicDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Topic'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 90),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Session Progress',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Text(
                        '$completedCount / ${_topics.length} done',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Temporary session mode — nothing is saved after closing the app.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Session Study Files (${_sessionFiles.length})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                onPressed: _pickAndAddSessionFile,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Upload File'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_sessionFiles.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No files uploaded in this session yet. Tap "Upload File" to attach notes or PDFs.',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            ..._sessionFiles.map((f) {
              final timeLabel = DateFormat('HH:mm').format(f.uploadedAt);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(Icons.description_outlined, color: colorScheme.primary),
                    title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${f.sizeLabel} • Uploaded $timeLabel'),
                    trailing: IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _sessionFiles.remove(f)),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 18),
          Text(
            'Topics to Study',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          ..._topics.map((topic) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: CheckboxListTile(
                  value: topic.completed,
                  onChanged: (val) {
                    setState(() {
                      final idx = _topics.indexWhere((t) => t.id == topic.id);
                      if (idx != -1) {
                        _topics[idx] = topic.copyWith(completed: val ?? false);
                      }
                    });
                  },
                  title: Text(
                    topic.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: topic.completed ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topic.subject,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (topic.note.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(topic.note, style: const TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
