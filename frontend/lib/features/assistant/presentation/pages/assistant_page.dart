import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_status_badge.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../authentication/models/session.dart';

import 'package:frontend/features/home/data/api_task_repository.dart';

import '../../../home/data/task_store.dart';
import '../../../home/models/task.dart';
import '../../../task_management/data/models/task_breakdown.dart';
import '../../../task_management/domain/usecases/parse_quick_add.dart';
import '../../../task_management/presentation/widgets/task_breakdown_sheet.dart';
import '../../data/assistant_service.dart';
import '../../models/chat_message.dart';

const List<String> _quickPrompts = <String>[
  'What should I work on today?',
  'Create a task',
  'Plan my week',
  'Summarise my progress',
  'Break down a project',
];

String _dueLabel(DateTime dueDate) {
  final today = DateTime.now();
  final date = DateTime(dueDate.year, dueDate.month, dueDate.day);
  final todayDate = DateTime(today.year, today.month, today.day);
  if (date == todayDate) return 'Today';
  if (date == todayDate.add(const Duration(days: 1))) return 'Tomorrow';
  return formatDateOnly(dueDate);
}

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    super.key,
    required this.ownerId,
    this.session,
    this.store,
    this.api,
  });

  final String ownerId;
  final Session? session;
  final TaskStore? store;
  final ApiClient? api;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage>
    with SingleTickerProviderStateMixin {
  // Reference-inspired fresh lime/emerald & soft neutral palette
  static const Color _bgLight = Color(0xFFF4F7F4);
  static const Color _bgDark = Color(0xFF0B0E14);
  static const Color _surfaceLight = Color(0xFFFFFFFF);
  static const Color _surfaceDark = Color(0xFF12161F);
  static const Color _accentLime = Color(0xFF8BE24A);
  static const Color _accentEmerald = Color(0xFF4CAF50);
  static const Color _userBubbleLight = Color(0xFFD5EDC6);
  static const Color _userBubbleDark = Color(0xFF1E3524);

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _composerFocus = FocusNode();
  final SpeechToText _speech = SpeechToText();
  final List<Object> _entries = <Object>[];

  late final AssistantService _service = AssistantService(api: widget.api);
  late final TaskStore _store;
  late final bool _ownsStore;
  late final AnimationController _orbController;

  final ParseQuickAdd _parser = const ParseQuickAdd();
  bool _typing = false;
  bool _awaitingTaskDescription = false;
  bool _listening = false;
  bool _voiceChatMode = false;
  bool _deepThink = true;
  String _voicePrefix = '';
  String _liveTranscript = '';

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store =
        widget.store ??
        TaskStore(repository: ApiTaskRepository(), ownerId: widget.ownerId);
    if (_ownsStore && !_store.hasLoaded && !_store.isLoading) _store.load();
    // A finite entrance animation keeps the orb lively without an endless
    // ticker, which would prevent widget tests from ever settling.
    _orbController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
  }

  @override
  void dispose() {
    _orbController.dispose();
    _controller.dispose();
    _scroll.dispose();
    _composerFocus.dispose();
    unawaited(_speech.stop());
    if (_ownsStore) _store.dispose();
    super.dispose();
  }

  bool get _hasMessages => _entries.isNotEmpty;

  String _formatTimestamp(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute$period';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _addAssistantMessage(String text, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _entries.add(
        _MessageEntry(
          ChatMessage(role: ChatRole.assistant, text: text, isError: isError),
          timestamp: DateTime.now(),
        ),
      );
    });
    _scrollToBottom();
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _controller.text).trim();
    if (text.isEmpty || _typing) return;
    if (overrideText == null) _controller.clear();
    setState(() {
      _entries.add(
        _MessageEntry(
          ChatMessage(role: ChatRole.user, text: text),
          timestamp: DateTime.now(),
        ),
      );
      _typing = true;
    });
    _scrollToBottom();

    try {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      await _respondTo(text, _newRequestId());
    } finally {
      if (mounted) {
        setState(() => _typing = false);
        _scrollToBottom();
      }
    }
  }

  Future<void> _enterVoiceChat() async {
    setState(() {
      _voiceChatMode = true;
      _liveTranscript = '';
    });
    await _startListening(autoSendOnDone: true);
  }

  Future<void> _exitVoiceChat() async {
    await _speech.stop();
    if (!mounted) return;
    final pending = _liveTranscript.trim();
    setState(() {
      _listening = false;
      _voiceChatMode = false;
      _liveTranscript = '';
    });
    if (pending.isNotEmpty) {
      await _send(pending);
    }
  }

  Future<void> _toggleVoiceInput() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    await _startListening(autoSendOnDone: false);
  }

  Future<void> _startListening({required bool autoSendOnDone}) async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _listening = false);
            if (autoSendOnDone &&
                _voiceChatMode &&
                _liveTranscript.trim().isNotEmpty) {
              final spoken = _liveTranscript.trim();
              setState(() {
                _voiceChatMode = false;
                _liveTranscript = '';
              });
              unawaited(_send(spoken));
            }
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() {
            _listening = false;
            _voiceChatMode = false;
          });
          _addAssistantMessage(
            'Voice input is unavailable: ${error.errorMsg}',
            isError: true,
          );
        },
      );
      if (!mounted) return;
      if (!available) {
        setState(() => _voiceChatMode = false);
        _addAssistantMessage(
          'Voice recognition is not available on this device or browser.',
          isError: true,
        );
        return;
      }
      _voicePrefix = autoSendOnDone ? '' : _controller.text.trim();
      setState(() => _listening = true);
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: true,
          pauseFor: const Duration(seconds: 3),
          listenFor: const Duration(seconds: 30),
        ),
        onResult: (result) {
          if (!mounted || result.recognizedWords.trim().isEmpty) return;
          final transcript = result.recognizedWords.trim();
          if (autoSendOnDone) {
            setState(() => _liveTranscript = transcript);
          } else {
            final text = _voicePrefix.isEmpty
                ? transcript
                : '$_voicePrefix $transcript';
            _controller.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _voiceChatMode = false;
      });
      _addAssistantMessage(
        'Voice input could not start. Check microphone permission and try again.',
        isError: true,
      );
    }
  }

  Future<void> _respondTo(String text, [String? requestId]) async {
    final normalized = text.trim().toLowerCase().replaceAll(
      RegExp(r'[.!?]+$'),
      '',
    );

    if (normalized == 'create a task' || normalized == 'create task') {
      _awaitingTaskDescription = true;
      _addAssistantMessage(
        'Tell me what the task is. Include a due date, priority or project '
        'if you want, for example: "Revise calculus tomorrow high priority".',
      );
      return;
    }

    if (normalized == 'update a task' || normalized == 'edit a task') {
      _addAssistantMessage(
        'Include the task title and the change, for example: '
        '"Update task Revise calculus tomorrow high priority".',
      );
      return;
    }

    if (normalized == 'delete a task' || normalized == 'remove a task') {
      _addAssistantMessage(
        'Include the task title you want to remove, for example: '
        '"Delete task Revise calculus".',
      );
      return;
    }

    if (normalized == 'break down a project') {
      _awaitingTaskDescription = false;
      await _breakDownProject();
      return;
    }
    if (normalized == 'summarise my progress' ||
        normalized == 'summarize my progress') {
      _addAssistantMessage(_progressSummary());
      return;
    }

    final session = widget.session;
    final awaiting = _awaitingTaskDescription;
    if (awaiting) _awaitingTaskDescription = false;

    if (session != null) {
      final message = awaiting ? 'create a task ${text.trim()}' : text;
      // Forward the idempotency key generated by _send so a retry cannot
      // create duplicate tasks on the backend.
      await _handleWithBackend(message, session, requestId);
      return;
    }

    if (awaiting) {
      _showAction(
        _AssistantAction(kind: _ActionKind.create, preview: _parse(text)),
      );
      return;
    }

    final action = _detectAction(text);
    if (action != null) {
      _showAction(action);
      return;
    }

    if (normalized == 'what should i work on today?') {
      _addAssistantMessage(_focusAdvice());
      return;
    }
    if (normalized == 'plan my week') {
      _addAssistantMessage(_weekPlan());
      return;
    }

    _addAssistantMessage(
      'Sign in to chat with the AI assistant. Local task actions still work: '
      'try "Create a task to revise calculus tomorrow".',
    );
  }

  Future<void> _handleWithBackend(
    String text,
    Session session, [
    String? requestId,
  ]) async {
    final message = text.trim();
    if (message.isEmpty) return;
    try {
      final result = await _service.act(
        token: session.token,
        message: message,
        context: _conversationContext(),
        currentDate: DateTime.now().toIso8601String().substring(0, 10),
        utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
        clientRequestId: requestId ?? _newRequestId(),
      );
      if (!mounted) return;
      await _applyActResult(result, session);
    } on ApiException catch (err) {
      if (!mounted) return;
      _addAssistantMessage(
        err.isUnauthorized
            ? 'Your session has expired. Please sign in again.'
            : '${err.message} Nothing was changed.',
        isError: true,
      );
    } catch (_) {
      if (!mounted) return;
      _addAssistantMessage(
        'Something went wrong while contacting the assistant. '
        'Your tasks were not changed.',
        isError: true,
      );
    }
  }

  Future<void> _applyActResult(
    AssistantActResult result,
    Session session,
  ) async {
    _addAssistantMessage(result.reply, isError: result.isFailure);

    if (result.needsConfirmation && result.confirmation != null) {
      _addPendingConfirmation(result.confirmation!, session);
    }

    if (result.isAction && result.executed) {
      setState(() {
        _entries.add(_ExecutedEntry(result));
      });
      _scrollToBottom();
      await _refreshTasks();
    } else if (result.refresh.tasks || result.refresh.reminders) {
      await _refreshTasks();
    }
  }

  void _addPendingConfirmation(
    AssistantPendingConfirmation confirmation,
    Session session,
  ) {
    setState(() {
      _entries.add(_PendingConfirmationEntry(confirmation, session));
    });
    _scrollToBottom();
  }

  Future<void> _confirmBackendPending(_PendingConfirmationEntry entry) async {
    if (entry.status != _PendingStatus.pending) return;
    setState(() => entry.status = _PendingStatus.working);
    final session = widget.session;
    if (session == null) {
      setState(() => entry.status = _PendingStatus.pending);
      return;
    }
    try {
      final result = await _service.confirmPendingAction(
        token: session.token,
        pendingActionId: entry.confirmation.pendingActionId,
      );
      if (!mounted) return;
      setState(() {
        entry.status = result.executed
            ? _PendingStatus.done
            : _PendingStatus.failed;
      });
      await _applyActResult(result, session);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => entry.status = _PendingStatus.failed);
      _addAssistantMessage(
        err.isUnauthorized
            ? 'Your session has expired. Please sign in again.'
            : '${err.message} Nothing was changed.',
        isError: true,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => entry.status = _PendingStatus.failed);
      _addAssistantMessage(
        'The confirmed action could not be completed. Your tasks were not changed.',
        isError: true,
      );
    }
  }

  Future<void> _cancelBackendPending(_PendingConfirmationEntry entry) async {
    if (entry.status != _PendingStatus.pending) return;
    final session = widget.session;
    if (session != null) {
      try {
        await _service.cancelPendingAction(
          token: session.token,
          pendingActionId: entry.confirmation.pendingActionId,
        );
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => entry.status = _PendingStatus.cancelled);
    _addAssistantMessage('Cancelled. Nothing was changed.');
  }

  Future<void> _refreshTasks() async {
    try {
      await _store.load();
    } catch (_) {}
  }

  String _newRequestId() {
    final rnd = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final hexed = bytes.map(hex).join();
    return '${hexed.substring(0, 8)}-${hexed.substring(8, 12)}-'
        '${hexed.substring(12, 16)}-${hexed.substring(16, 20)}-'
        '${hexed.substring(20)}';
  }

  List<Map<String, String>> _conversationContext() {
    final messages = _entries.whereType<_MessageEntry>().toList();
    if (messages.isNotEmpty) messages.removeLast();
    return messages.reversed
        .take(10)
        .toList(growable: false)
        .reversed
        .map(
          (entry) => <String, String>{
            'role': entry.message.isUser ? 'user' : 'assistant',
            'content': entry.message.text,
          },
        )
        .toList(growable: false);
  }

  Future<void> _usePrompt(String prompt) async {
    if (_typing) return;
    _controller.text = prompt;
    _controller.selection = TextSelection.collapsed(offset: prompt.length);
    _composerFocus.requestFocus();
    await _send();
  }

  _AssistantAction? _detectAction(String text) {
    final lower = text.trim().toLowerCase();
    if (_startsWithAny(lower, <String>[
      'create a task',
      'please create a task',
      'please create task',
      'could you create a task',
      'create task',
      'add a task',
      'please add a task',
      'add task',
      'make a task',
      'new task',
      'remind me to',
      'i need to ',
      'i have to ',
      'remember to ',
      'schedule ',
    ])) {
      return _AssistantAction(kind: _ActionKind.create, preview: _parse(text));
    }

    if (_startsWithAny(lower, <String>[
      'update task ',
      'update the task ',
      'edit task ',
      'edit the task ',
      'change task ',
      'rename task ',
    ])) {
      final rest = _stripPrefix(lower, <String>[
        'update task ',
        'update the task ',
        'edit task ',
        'edit the task ',
        'change task ',
        'rename task ',
      ]);
      final task = _resolveTaskMatch(_taskLookupQuery(rest), action: 'update');
      if (task == null) return null;
      return _AssistantAction(
        kind: _ActionKind.update,
        task: task,
        preview: _parse(rest.isEmpty ? task.title : rest),
      );
    }

    if (_startsWithAny(lower, <String>[
      'delete task ',
      'delete the task ',
      'remove task ',
      'remove the task ',
    ])) {
      final rest = _stripPrefix(lower, <String>[
        'delete task ',
        'delete the task ',
        'remove task ',
        'remove the task ',
      ]);
      final task = _resolveTaskMatch(_taskLookupQuery(rest), action: 'delete');
      if (task == null) return null;
      return _AssistantAction(
        kind: _ActionKind.delete,
        task: task,
        preview: _parse(task.title),
      );
    }

    return null;
  }

  bool _startsWithAny(String text, List<String> prefixes) {
    for (final prefix in prefixes) {
      if (text.startsWith(prefix)) return true;
    }
    return false;
  }

  String _stripPrefix(String text, List<String> prefixes) {
    for (final prefix in prefixes) {
      if (text.startsWith(prefix)) {
        return text.substring(prefix.length).trim();
      }
    }
    return text.trim();
  }

  Task? _resolveTaskMatch(String query, {required String action}) {
    final candidates = _findTaskCandidates(query);
    if (candidates.isEmpty) {
      _addAssistantMessage(
        'I could not find a task matching that title. Try using the exact '
        'task title, or $action it from the Tasks tab.',
      );
      return null;
    }

    final normalized = _normalize(query);
    final exact = candidates
        .where((task) => _normalize(task.title) == normalized)
        .toList(growable: false);
    if (exact.length == 1) return exact.single;

    if (candidates.length > 1) {
      final preview = candidates
          .take(3)
          .map((task) => '"${task.title}"')
          .join(', ');
      _addAssistantMessage(
        'I found several matching tasks: $preview. '
        'Please use the exact task title so I do not $action the wrong one.',
      );
      return null;
    }

    return candidates.single;
  }

  List<Task> _findTaskCandidates(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return const <Task>[];

    final matches = <Task>[];
    for (final task in _store.tasks) {
      final title = _normalize(task.title);
      if (title.isEmpty) continue;
      if (title == normalized ||
          normalized.contains(title) ||
          title.contains(normalized)) {
        matches.add(task);
      }
    }
    matches.sort((a, b) => b.title.length.compareTo(a.title.length));
    return List<Task>.unmodifiable(matches);
  }

  String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _taskLookupQuery(String text) => _parse(text).title;

  TaskQuickAddData _parse(String text) {
    final projects = <String>{
      for (final task in _store.tasks)
        if (task.course.trim().isNotEmpty) task.course.trim(),
    }.toList();
    final preview = _parser(text, projects: projects);
    return TaskQuickAddData(
      title: _capitalise(preview.title),
      notes: '',
      priority: preview.priority,
      priorityExplicit: RegExp(
        r'\b(low|medium|high|urgent|critical)\s+priority\b|\bpriority\s+(low|medium|high|urgent|critical)\b|\b(asap|urgent|critical)\b',
        caseSensitive: false,
      ).hasMatch(text),
      dueDate: preview.dueDate,
      project: preview.project,
      dueLabel: preview.dueLabel,
    );
  }

  String _capitalise(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  void _showAction(_AssistantAction action) {
    final String message = switch (action.kind) {
      _ActionKind.create =>
        'I prepared this task. Review it, then confirm to add it to your list.',
      _ActionKind.update =>
        'I found “${action.task?.title ?? action.preview.title}”. Review the '
            'changes before applying them.',
      _ActionKind.delete =>
        'I found “${action.task?.title ?? action.preview.title}”. Deleting it '
            'cannot be undone from this conversation.',
    };
    setState(() {
      _entries.add(
        _MessageEntry(
          ChatMessage(role: ChatRole.assistant, text: message),
          timestamp: DateTime.now(),
        ),
      );
      _entries.add(_ActionEntry(action));
    });
    _scrollToBottom();
  }

  Future<void> _editAction(_AssistantAction action) async {
    final edited = await showDialog<TaskQuickAddData>(
      context: context,
      builder: (_) => _EditTaskDialog(initial: action.preview),
    );
    if (edited != null && mounted) setState(() => action.preview = edited);
  }

  Future<void> _confirmAction(_AssistantAction action) async {
    if (action.status != _ActionStatus.pending) return;
    setState(() => action.status = _ActionStatus.working);

    bool saved = false;
    String success = 'Action applied.';
    try {
      switch (action.kind) {
        case _ActionKind.create:
          saved = await _store.addTask(
            TaskDraft(
              title: action.preview.title,
              notes: action.preview.notes,
              priority: action.preview.priority,
              dueDate: action.preview.dueDate,
              course: action.preview.project ?? '',
            ),
          );
          success = 'Task created: ${action.preview.title}.';
        case _ActionKind.update:
          final task = action.task;
          if (task == null) break;
          saved = await _store.updateTask(
            task.id,
            TaskDraft(
              title: action.preview.title.trim().isEmpty
                  ? task.title
                  : action.preview.title,
              notes: task.notes,
              course: action.preview.project ?? task.course,
              priority: action.preview.priorityExplicit
                  ? action.preview.priority
                  : task.priority,
              dueDate: action.preview.dueDate ?? task.dueDate,
              reminderAt: task.reminderAt,
            ),
          );
          success = 'Task updated: ${action.preview.title}.';
        case _ActionKind.delete:
          final task = action.task;
          if (task == null) break;
          saved = await _store.deleteTask(task.id);
          success = 'Task deleted: ${task.title}.';
      }
    } finally {
      if (mounted) {
        setState(() {
          action.status = saved ? _ActionStatus.done : _ActionStatus.pending;
        });
        if (saved) {
          _addAssistantMessage(success);
          if (action.kind == _ActionKind.delete && action.task != null) {
            final deleted = action.task!;
            AppSnackBar.show(
              context,
              'Task deleted.',
              type: AppSnackType.success,
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  final restored = await _store.restoreTask(deleted);
                  if (!mounted) return;
                  AppSnackBar.show(
                    context,
                    restored ? 'Task restored.' : 'Could not restore the task.',
                    type: restored ? AppSnackType.success : AppSnackType.error,
                  );
                },
              ),
            );
          }
        } else {
          _addAssistantMessage(
            _store.error ?? 'The action could not be saved. Please try again.',
            isError: true,
          );
        }
      }
    }
  }

  void _cancelAction(_AssistantAction action) {
    if (action.status != _ActionStatus.pending) return;
    setState(() => action.status = _ActionStatus.cancelled);
    _addAssistantMessage('Cancelled. Nothing was changed.');
  }

  Future<void> _breakDownProject() async {
    final candidates = _store.tasks
        .where((task) => !task.isCompleted)
        .toList(growable: false);
    if (candidates.isEmpty) {
      _addAssistantMessage(
        'There are no open tasks to break down yet. Add a task first, then ask '
        'me to plan its steps.',
      );
      return;
    }

    final sorted = List<Task>.of(candidates);
    sorted.sort((a, b) {
      final courseA = a.course.trim().isEmpty ? 1 : 0;
      final courseB = b.course.trim().isEmpty ? 1 : 0;
      if (courseA != courseB) return courseA.compareTo(courseB);
      final dueA = a.dueDate;
      final dueB = b.dueDate;
      if (dueA != null && dueB != null) return dueA.compareTo(dueB);
      if (dueA != null) return -1;
      if (dueB != null) return 1;
      return 0;
    });
    final task = sorted.first;

    setState(() => _typing = false);
    var created = 0;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskBreakdownSheet(
        taskTitle: task.title,
        project: task.course.trim().isEmpty ? null : task.course.trim(),
        onApprove: (subtasks) async {
          created = await _addSubtasks(task, subtasks);
          return created;
        },
      ),
    );
    if (!mounted) return;
    if (created > 0) {
      _addAssistantMessage(
        'Added $created planning ${created == 1 ? 'step' : 'steps'} to '
        '“${task.title}”.',
      );
    }
  }

  Future<int> _addSubtasks(
    Task parent,
    List<SubtaskSuggestion> subtasks,
  ) async {
    var created = 0;
    for (final subtask in subtasks) {
      final saved = await _store.addTask(
        TaskDraft(
          title: subtask.title,
          notes: '${subtask.description}\n\nPart of: ${parent.title}',
          course: parent.course,
          priority: parent.priority,
          dueDate: DateTime.now().add(Duration(days: subtask.order)),
        ),
      );
      if (saved) created += 1;
    }
    return created;
  }

  String _focusAdvice() {
    final pending = _store.tasks
        .where((task) => !task.isCompleted)
        .toList(growable: false);
    if (pending.isEmpty) {
      return _store.tasks.isEmpty
          ? 'You have no tasks yet. Create your first task and I will help you '
                'decide what to work on next.'
          : 'Everything on your list is complete. Take a moment to review the '
                'week in Reports, or add the next piece of work.';
    }

    final sorted = List<Task>.of(pending);
    sorted.sort((a, b) {
      if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
      final dueA = a.dueDate;
      final dueB = b.dueDate;
      if (dueA != null && dueB != null) return dueA.compareTo(dueB);
      if (dueA != null) return -1;
      if (dueB != null) return 1;
      return b.priority.index.compareTo(a.priority.index);
    });

    final top = sorted.take(3).toList(growable: false);
    final buffer = StringBuffer('Start with these, in order:\n');
    for (var index = 0; index < top.length; index++) {
      final task = top[index];
      final due = task.dueDate == null
          ? 'no due date'
          : task.isOverdue
          ? 'overdue since ${formatDateOnly(task.dueDate!)}'
          : 'due ${formatTaskDate(task.dueDate!)}';
      buffer.write(
        '\n${index + 1}. ${task.title} · ${task.priority.label} priority, $due',
      );
    }
    if (sorted.length > top.length) {
      buffer.write(
        '\n\n${sorted.length - top.length} more '
        '${sorted.length - top.length == 1 ? 'task is' : 'tasks are'} waiting.',
      );
    }
    return buffer.toString();
  }

  String _progressSummary() {
    if (_store.tasks.isEmpty) {
      return 'You have no tasks yet. Add a task or use Reports once work is '
          'underway to see completion trends.';
    }
    final total = _store.tasks.length;
    final completed = _store.completedCount;
    final rate = (completed / total * 100).round();
    final String overdue = _store.overdueCount == 0
        ? 'nothing is overdue'
        : '${_store.overdueCount} '
              '${_store.overdueCount == 1 ? 'task is' : 'tasks are'} overdue';
    final String dueToday = _store.dueTodayCount == 0
        ? ''
        : '\nDue today: ${_store.dueTodayCount}.';
    final String week = _store.completedThisWeek == 0
        ? ''
        : '\nCompleted this week: ${_store.completedThisWeek}.';

    return 'You have completed $completed of $total tasks ($rate%).\n'
        'Right now $overdue.$dueToday$week\n\n'
        'Open Reports for the priority and project breakdowns.';
  }

  String _weekPlan() {
    final pending = _store.tasks
        .where((task) => !task.isCompleted)
        .toList(growable: false);
    if (pending.isEmpty) {
      return 'No open tasks to schedule. Add work first and I will help you '
          'spread it across the week.';
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final horizon = today.add(const Duration(days: 7));
    final scheduled = pending
        .where((task) {
          final due = task.dueDate;
          return due != null && !due.isBefore(today) && due.isBefore(horizon);
        })
        .toList(growable: false);
    if (scheduled.isEmpty) {
      return 'Nothing is due in the next seven days. Use the time to get ahead '
          'on the highest priority task: ${_focusAdvice()}';
    }

    scheduled.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final buffer = StringBuffer('Here is a simple plan for the next 7 days:\n');
    for (final task in scheduled.take(7)) {
      buffer.write(
        '\n• ${formatDateOnly(task.dueDate!)} — ${task.title} '
        '(${task.priority.label} priority)',
      );
    }
    return buffer.toString();
  }

  void _clearConversation() {
    setState(() {
      _entries.clear();
      _awaitingTaskDescription = false;
      _voiceChatMode = false;
    });
  }

  void _openLogin() {
    Navigator.pushNamed(context, AppRoutes.login);
  }

  void _showQuickActionMenu() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _quickPrompts
                .map(
                  (prompt) => ListTile(
                    leading: Icon(_promptIcon(prompt), color: _accentEmerald),
                    title: Text(prompt),
                    onTap: () {
                      Navigator.pop(ctx);
                      _usePrompt(prompt);
                    },
                  ),
                )
                .toList(growable: false),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = isDark ? _bgDark : _bgLight;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: <Widget>[
                _buildMinimalTopBar(context, isDark: isDark),
                if (widget.session == null && !_voiceChatMode)
                  _SignInBanner(onSignIn: _openLogin),
                Expanded(
                  child: _voiceChatMode
                      ? _buildVoiceChatView(context, isDark: isDark)
                      : _entries.isEmpty
                      ? _emptyConversation(context, isDark: isDark)
                      : _buildMessageList(context, isDark: isDark),
                ),
                if (!_voiceChatMode) ...<Widget>[
                  if (!_hasMessages) _buildQuickPromptStrip(isDark: isDark),
                  _buildFloatingComposer(context, isDark: isDark),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Minimal top bar matching Screen 1/2/3: circular back button, centered
  /// "AI Study Buddy" pill or "Voice Chat" title, and circular action button.
  Widget _buildMinimalTopBar(BuildContext context, {required bool isDark}) {
    final bool canPop = Navigator.of(context).canPop();
    final Color pillBg = isDark ? _surfaceDark : _surfaceLight;
    final Color borderColor = isDark
        ? const Color(0xFF222938)
        : Colors.black.withValues(alpha: 0.06);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: <Widget>[
          _CircleIconButton(
            icon: _voiceChatMode
                ? Icons.arrow_back_rounded
                : (canPop
                      ? Icons.arrow_back_rounded
                      : Icons.auto_awesome_rounded),
            tooltip: _voiceChatMode ? 'Exit Voice Chat' : 'Back',
            isDark: isDark,
            onTap: () {
              if (_voiceChatMode) {
                _exitVoiceChat();
              } else if (canPop) {
                Navigator.of(context).pop();
              }
            },
          ),
          const Spacer(),
          if (_voiceChatMode)
            Text(
              'Voice Chat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF1A241B),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 15,
                    color: isDark ? _accentLime : _accentEmerald,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _hasMessages ? 'Study Assistant' : 'AI Study Buddy',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF1F2A20),
                    ),
                  ),
                ],
              ),
            ),
          const Spacer(),
          _CircleIconButton(
            icon: _hasMessages && !_voiceChatMode
                ? Icons.add_comment_outlined
                : Icons.graphic_eq_rounded,
            tooltip: _hasMessages && !_voiceChatMode
                ? 'New conversation'
                : 'Voice Chat',
            isDark: isDark,
            onTap: _hasMessages && !_voiceChatMode
                ? (_typing ? null : _clearConversation)
                : _enterVoiceChat,
          ),
        ],
      ),
    );
  }

  /// Screen 1 Empty State: Concentric lime/emerald bot emblem + centered display headline
  Widget _emptyConversation(BuildContext context, {required bool isDark}) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedBuilder(
              animation: _orbController,
              builder: (context, _) {
                final double pulse = 1.0 + (_orbController.value * 0.05);
                return Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          _accentLime.withValues(alpha: isDark ? 0.25 : 0.35),
                          _accentLime.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[Color(0xFFA7F36B), _accentLime],
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: _accentLime.withValues(alpha: 0.35),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0xFF151C15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.smart_toy_rounded,
                              color: _accentLime,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            Text(
              'How can I help?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 30,
                height: 1.18,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.6,
                color: isDark ? Colors.white : const Color(0xFF1E291F),
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                'Plan coursework, create tasks, or ask questions in plain language.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark
                      ? const Color(0xFF9CA3AF)
                      : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Screen 2 Voice Chat View: Glowing lime sphere + waveform + mic/pause controls
  Widget _buildVoiceChatView(BuildContext context, {required bool isDark}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: Column(
        children: <Widget>[
          const Spacer(),
          AnimatedBuilder(
            animation: _orbController,
            builder: (context, _) {
              final double scale = _listening
                  ? 1.0 + (_orbController.value * 0.08)
                  : 1.0;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      center: Alignment(-0.25, -0.3),
                      radius: 0.85,
                      colors: <Color>[
                        Color(0xFFE7FFCF),
                        Color(0xFFA7F36B),
                        Color(0xFF6BCB3D),
                      ],
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: _accentLime.withValues(alpha: 0.45),
                        blurRadius: 36,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Spacer(),
          Text(
            _liveTranscript.isNotEmpty
                ? _liveTranscript
                : 'Talk naturally. Get instant explanations, personalized '
                      'learning, and step-by-step task planning powered by AI.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.45,
              color: _liveTranscript.isNotEmpty
                  ? (isDark ? Colors.white : const Color(0xFF1E291F))
                  : (isDark
                        ? const Color(0xFF9CA3AF)
                        : const Color(0xFF64748B)),
              fontWeight: _liveTranscript.isNotEmpty
                  ? FontWeight.w500
                  : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 28),
          // Equalizer Waveform Bar Row
          AnimatedBuilder(
            animation: _orbController,
            builder: (context, _) {
              return SizedBox(
                height: 36,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List<Widget>.generate(29, (index) {
                    final double phase =
                        (_orbController.value * math.pi * 2) + (index * 0.45);
                    final double envelope =
                        1.0 - ((index - 14).abs() / 15.0).clamp(0.0, 1.0);
                    final double barHeight = _listening
                        ? 6.0 +
                              (26.0 * envelope * (0.5 + 0.5 * math.sin(phase)))
                        : 6.0 + (10.0 * envelope);
                    return Container(
                      width: 3,
                      height: barHeight,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: envelope > 0.35
                            ? _accentEmerald
                            : _accentEmerald.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              _CircleIconButton(
                icon: Icons.keyboard_alt_outlined,
                tooltip: 'Switch to typing',
                size: 52,
                isDark: isDark,
                onTap: _exitVoiceChat,
              ),
              const SizedBox(width: 18),
              GestureDetector(
                onTap: _toggleVoiceInput,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: _accentLime,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: _accentLime.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    _listening ? Icons.pause_rounded : Icons.mic_rounded,
                    color: const Color(0xFF151C15),
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// Screen 3 Conversation Stream: Sage-green user bubbles + white/obsidian AI cards with timestamps
  Widget _buildMessageList(BuildContext context, {required bool isDark}) {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: _entries.length + (_typing ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _entries.length) {
          return const _TypingIndicator();
        }
        final entry = _entries[index];
        if (entry is _MessageEntry) {
          return _StudyBuddyBubble(
            entry: entry,
            timestampText: _formatTimestamp(entry.timestamp),
            isDark: isDark,
            userBubbleColor: isDark ? _userBubbleDark : _userBubbleLight,
            assistantBubbleColor: isDark ? _surfaceDark : _surfaceLight,
          );
        }
        if (entry is _ActionEntry) {
          return _ActionCard(
            action: entry.action,
            onEdit: () => _editAction(entry.action),
            onConfirm: () => _confirmAction(entry.action),
            onCancel: () => _cancelAction(entry.action),
          );
        }
        if (entry is _ExecutedEntry) {
          return _ExecutedActionCard(result: entry.result);
        }
        if (entry is _PendingConfirmationEntry) {
          return _PendingConfirmationCard(
            entry: entry,
            onConfirm: () => _confirmBackendPending(entry),
            onCancel: () => _cancelBackendPending(entry),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// Prompt chips right above the composer. A Wrap keeps every prompt visible
  /// and tappable, including chips a horizontal strip would leave off-screen.
  Widget _buildQuickPromptStrip({required bool isDark}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          for (final prompt in _quickPrompts)
            ActionChip(
              backgroundColor: isDark ? _surfaceDark : _surfaceLight,
              side: BorderSide(
                color: isDark
                    ? const Color(0xFF222938)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              avatar: Icon(
                _promptIcon(prompt),
                size: 15,
                color: isDark ? _accentLime : _accentEmerald,
              ),
              label: Text(
                prompt,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF1F2A20),
                ),
              ),
              onPressed: _typing ? null : () => _usePrompt(prompt),
            ),
        ],
      ),
    );
  }

  /// Floating two-row composer card matching Screen 1 & Screen 3
  Widget _buildFloatingComposer(BuildContext context, {required bool isDark}) {
    final Color cardBg = isDark ? _surfaceDark : _surfaceLight;
    final Color borderColor = isDark
        ? const Color(0xFF222938)
        : Colors.black.withValues(alpha: 0.06);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.auto_awesome_outlined,
                size: 16,
                color: isDark
                    ? const Color(0xFF9CA3AF)
                    : const Color(0xFF6B7280),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _composerFocus,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: TextStyle(
                    fontSize: 14.5,
                    color: isDark ? Colors.white : const Color(0xFF1F2A20),
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: _listening
                        ? 'Listening...'
                        : 'Ask a question or create a task...',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: isDark
                          ? const Color(0xFF6B7280)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              // "+" quick action trigger
              InkWell(
                onTap: _showQuickActionMenu,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // "Deep Think" pill toggle
              InkWell(
                onTap: () => setState(() => _deepThink = !_deepThink),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _deepThink
                        ? _accentLime.withValues(alpha: isDark ? 0.14 : 0.22)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _deepThink ? 'Deep Think' : 'Quick Reply',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1F2A20),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 15,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF475569),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              // Microphone dictation button
              IconButton(
                tooltip: _listening ? 'Stop voice input' : 'Start voice input',
                onPressed: _toggleVoiceInput,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                  size: 20,
                  color: _listening
                      ? _accentEmerald
                      : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
              const SizedBox(width: 4),
              // Circular Lime/Emerald Send Button
              Tooltip(
                message: 'Send message',
                child: GestureDetector(
                  onTap: _typing ? null : () => _send(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _typing
                          ? _accentLime.withValues(alpha: 0.4)
                          : _accentLime,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      size: 17,
                      color: Color(0xFF151C15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _promptIcon(String prompt) {
    return switch (prompt) {
      'What should I work on today?' => Icons.bolt_outlined,
      'Create a task' => Icons.add_task_rounded,
      'Plan my week' => Icons.event_note_outlined,
      'Summarise my progress' => Icons.insights_outlined,
      'Break down a project' => Icons.account_tree_outlined,
      _ => Icons.chat_bubble_outline_rounded,
    };
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    this.onTap,
    this.size = 38,
  });

  final IconData icon;
  final String tooltip;
  final bool isDark;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF12161F) : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark
                  ? const Color(0xFF222938)
                  : Colors.black.withValues(alpha: 0.06),
            ),
          ),
          child: Icon(
            icon,
            size: size * 0.48,
            color: isDark ? Colors.white : const Color(0xFF1F2A20),
          ),
        ),
      ),
    );
  }
}

class _StudyBuddyBubble extends StatelessWidget {
  const _StudyBuddyBubble({
    required this.entry,
    required this.timestampText,
    required this.isDark,
    required this.userBubbleColor,
    required this.assistantBubbleColor,
  });

  final _MessageEntry entry;
  final String timestampText;
  final bool isDark;
  final Color userBubbleColor;
  final Color assistantBubbleColor;

  @override
  Widget build(BuildContext context) {
    final bool isUser = entry.message.isUser;
    final bool isError = entry.message.isError;

    if (isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14, left: 48),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: userBubbleColor,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(4),
                      ),
                    ),
                    child: Text(
                      entry.message.text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: isDark ? Colors.white : const Color(0xFF1A241B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    timestampText,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark
                          ? const Color(0xFF6B7280)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xFF8BE24A).withValues(alpha: 0.25),
              child: Icon(
                Icons.person_rounded,
                size: 16,
                color: isDark ? Colors.white : const Color(0xFF1F2A20),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 36),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(top: 2),
            decoration: const BoxDecoration(
              color: Color(0xFF8BE24A),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              size: 15,
              color: Color(0xFF151C15),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isError
                        ? Theme.of(context).colorScheme.errorContainer
                        : assistantBubbleColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(16),
                      bottomLeft: Radius.circular(16),
                      bottomRight: Radius.circular(16),
                    ),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF222938)
                          : Colors.black.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Text(
                    entry.message.text,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: isError
                          ? Theme.of(context).colorScheme.onErrorContainer
                          : (isDark ? Colors.white : const Color(0xFF1F2A20)),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  timestampText,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark
                        ? const Color(0xFF6B7280)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignInBanner extends StatelessWidget {
  const _SignInBanner({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF8BE24A).withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFF4CAF50),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sign in for AI replies. Local task previews still work.',
              style: theme.textTheme.labelSmall,
            ),
          ),
          TextButton(onPressed: onSignIn, child: const Text('Sign in')),
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: Color(0xFF8BE24A),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              size: 15,
              color: Color(0xFF151C15),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF12161F) : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'Thinking…',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Existing Action, Executed, Confirmation, and Edit Dialog widgets ---

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.action,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
  });

  final _AssistantAction action;
  final VoidCallback onEdit;
  final Future<void> Function() onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bool pending = action.status == _ActionStatus.pending;
    final bool working = action.status == _ActionStatus.working;
    final bool done = action.status == _ActionStatus.done;
    final bool cancelled = action.status == _ActionStatus.cancelled;
    final Color accent = action.kind == _ActionKind.delete
        ? scheme.error
        : done
        ? AppColors.successGreen
        : const Color(0xFF4CAF50);

    return Padding(
      padding: const EdgeInsets.only(left: 36, bottom: AppSpacing.lg),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: pending || working
                ? accent.withValues(alpha: 0.45)
                : scheme.outlineVariant,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _kindIcon(action.kind),
                    size: AppSizes.iconSm,
                    color: accent,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _kindLabel(action.kind),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _kindCaption(action.kind),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: cancelled
                      ? 'Cancelled'
                      : done
                      ? 'Applied'
                      : working
                      ? 'Saving'
                      : 'Review',
                  color: cancelled
                      ? scheme.onSurfaceVariant
                      : done
                      ? AppColors.successGreen
                      : accent,
                  icon: cancelled
                      ? Icons.close_rounded
                      : done
                      ? Icons.check_rounded
                      : Icons.pending_outlined,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (action.kind == _ActionKind.create && pending)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit draft'),
                ),
              ),
            if (action.kind == _ActionKind.delete && action.task != null)
              Text(
                action.task!.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.lineThrough,
                ),
              )
            else
              Text(
                action.preview.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (action.kind == _ActionKind.update && action.task != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Current title: ${action.task!.title}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                PriorityBadge(
                  label: action.preview.priorityExplicit
                      ? '${action.preview.priority.label} priority'
                      : 'Default · ${action.preview.priority.label}',
                  color: switch (action.preview.priority) {
                    TaskPriority.high => scheme.error,
                    TaskPriority.medium => AppColors.warningAmber,
                    TaskPriority.low => const Color(0xFF4CAF50),
                  },
                ),
                StatusBadge(
                  label: action.preview.dueDate == null
                      ? 'No due date'
                      : 'Due ${action.preview.dueLabel}',
                  color: action.preview.dueDate == null
                      ? scheme.onSurfaceVariant
                      : const Color(0xFF4CAF50),
                  icon: Icons.event_outlined,
                ),
              ],
            ),
            if (pending || working) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  AppButton(
                    label: 'Cancel',
                    variant: AppButtonVariant.ghost,
                    onPressed: working ? null : onCancel,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: 'Confirm',
                    icon: Icons.check_rounded,
                    variant: action.kind == _ActionKind.delete
                        ? AppButtonVariant.danger
                        : AppButtonVariant.primary,
                    isLoading: working,
                    onPressed: working ? null : onConfirm,
                  ),
                ],
              ),
            ] else if (cancelled || done) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                cancelled
                    ? 'No changes were made.'
                    : 'This change has been applied.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cancelled
                      ? scheme.onSurfaceVariant
                      : AppColors.successGreen,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _kindIcon(_ActionKind kind) => switch (kind) {
    _ActionKind.create => Icons.add_task_rounded,
    _ActionKind.update => Icons.edit_outlined,
    _ActionKind.delete => Icons.delete_outline_rounded,
  };

  String _kindLabel(_ActionKind kind) => switch (kind) {
    _ActionKind.create => 'Create task',
    _ActionKind.update => 'Update task',
    _ActionKind.delete => 'Delete task',
  };

  String _kindCaption(_ActionKind kind) => switch (kind) {
    _ActionKind.create => 'AI-assisted · Review before adding',
    _ActionKind.update => 'AI-assisted · Review before saving',
    _ActionKind.delete => 'AI-assisted · Review before removing',
  };
}

class _ExecutedActionCard extends StatelessWidget {
  const _ExecutedActionCard({required this.result});

  final AssistantActResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final task = result.task;
    final (IconData icon, String label, Color accent) = switch (result.intent) {
      'create_task' => (
        Icons.add_task_rounded,
        'Task created',
        AppColors.successGreen,
      ),
      'update_task' => (Icons.edit_outlined, 'Task updated', scheme.primary),
      'complete_task' => (
        Icons.check_circle_outline_rounded,
        'Task completed',
        AppColors.successGreen,
      ),
      'delete_task' => (
        Icons.delete_outline_rounded,
        'Task deleted',
        scheme.error,
      ),
      _ => (
        Icons.check_circle_outline_rounded,
        'Action applied',
        AppColors.successGreen,
      ),
    };

    return Padding(
      padding: const EdgeInsets.only(left: 36, bottom: AppSpacing.lg),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: AppSizes.iconSm, color: accent),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                const StatusBadge(
                  label: 'Applied',
                  color: AppColors.successGreen,
                  icon: Icons.check_rounded,
                ),
              ],
            ),
            if (task != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                task.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PendingConfirmationCard extends StatelessWidget {
  const _PendingConfirmationCard({
    required this.entry,
    required this.onConfirm,
    required this.onCancel,
  });

  final _PendingConfirmationEntry entry;
  final Future<void> Function() onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pending = entry.status == _PendingStatus.pending;
    final working = entry.status == _PendingStatus.working;
    final done = entry.status == _PendingStatus.done;
    final cancelled = entry.status == _PendingStatus.cancelled;
    final failed = entry.status == _PendingStatus.failed;
    final task = entry.confirmation.task;

    return Padding(
      padding: const EdgeInsets.only(left: 36, bottom: AppSpacing.lg),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.error.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.warning_amber_rounded,
                  size: AppSizes.iconSm,
                  color: scheme.error,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    'Confirmation required',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.error,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusBadge(
                  label: cancelled
                      ? 'Cancelled'
                      : done
                      ? 'Applied'
                      : failed
                      ? 'Failed'
                      : working
                      ? 'Working'
                      : 'Review',
                  color: cancelled || failed
                      ? scheme.onSurfaceVariant
                      : done
                      ? AppColors.successGreen
                      : scheme.error,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              entry.confirmation.summary,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (task != null) ...[
              const SizedBox(height: 2),
              Text(
                'Task: ${task.title}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Nothing has been changed yet. '
              'This cannot be undone from this conversation.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (pending || working) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  AppButton(
                    label: 'Cancel',
                    variant: AppButtonVariant.ghost,
                    onPressed: working ? null : onCancel,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: 'Confirm',
                    icon: Icons.check_rounded,
                    variant: AppButtonVariant.danger,
                    isLoading: working,
                    onPressed: working ? null : onConfirm,
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                cancelled
                    ? 'Cancelled. Nothing was changed.'
                    : done
                    ? 'This change has been applied.'
                    : 'The action could not be completed.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cancelled || failed
                      ? scheme.onSurfaceVariant
                      : AppColors.successGreen,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageEntry {
  const _MessageEntry(this.message, {required this.timestamp});

  final ChatMessage message;
  final DateTime timestamp;
}

class _ActionEntry {
  const _ActionEntry(this.action);

  final _AssistantAction action;
}

class _ExecutedEntry {
  const _ExecutedEntry(this.result);

  final AssistantActResult result;
}

class _PendingConfirmationEntry {
  _PendingConfirmationEntry(this.confirmation, this.session);

  final AssistantPendingConfirmation confirmation;
  final Session session;
  _PendingStatus status = _PendingStatus.pending;
}

enum _PendingStatus { pending, working, done, failed, cancelled }

class _AssistantAction {
  _AssistantAction({required this.kind, required this.preview, this.task});

  final _ActionKind kind;
  TaskQuickAddData preview;
  final Task? task;
  _ActionStatus status = _ActionStatus.pending;
}

enum _ActionKind { create, update, delete }

enum _ActionStatus { pending, working, done, cancelled }

class TaskQuickAddData {
  const TaskQuickAddData({
    required this.title,
    this.notes = '',
    required this.priority,
    this.priorityExplicit = true,
    required this.dueDate,
    required this.project,
    required this.dueLabel,
  });

  final String title;
  final String notes;
  final TaskPriority priority;
  final bool priorityExplicit;
  final DateTime? dueDate;
  final String? project;
  final String dueLabel;
}

class _EditTaskDialog extends StatefulWidget {
  const _EditTaskDialog({required this.initial});

  final TaskQuickAddData initial;

  @override
  State<_EditTaskDialog> createState() => _EditTaskDialogState();
}

class _EditTaskDialogState extends State<_EditTaskDialog> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _course;
  late DateTime? _dueDate;
  late TaskPriority _priority;
  String? _error;

  @override
  void initState() {
    super.initState();
    final old = widget.initial;
    _title = TextEditingController(text: old.title);
    _notes = TextEditingController(text: old.notes);
    _course = TextEditingController(text: old.project ?? '');
    _dueDate = old.dueDate;
    _priority = old.priority;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _course.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 7)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      helpText: 'Select due date',
    );
    if (date != null && mounted) setState(() => _dueDate = date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return AlertDialog(
      insetPadding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl + viewInsets.bottom,
      ),
      title: Text(
        'Edit task draft',
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppTextField(
                controller: _title,
                autofocus: true,
                labelText: 'Title',
                hintText: 'What needs to be done?',
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _notes,
                maxLines: 3,
                minLines: 2,
                labelText: 'Description (optional)',
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _course,
                labelText: 'Course or project (optional)',
              ),
              const SizedBox(height: AppSpacing.lg),
              SegmentedButton<TaskPriority>(
                segments: TaskPriority.values
                    .map(
                      (value) => ButtonSegment<TaskPriority>(
                        value: value,
                        label: Text(value.label),
                      ),
                    )
                    .toList(growable: false),
                selected: <TaskPriority>{_priority},
                showSelectedIcon: false,
                onSelectionChanged: (selection) {
                  setState(() => _priority = selection.first);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _dueDate == null
                          ? 'No due date'
                          : 'Due ${_dueLabel(_dueDate!)}',
                    ),
                  ),
                  TextButton(
                    onPressed: _pickDueDate,
                    child: Text(_dueDate == null ? 'Set date' : 'Change'),
                  ),
                ],
              ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: scheme.error)),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save draft')),
      ],
    );
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a task title.');
      return;
    }
    final dueDate = _dueDate == null
        ? null
        : DateTime(_dueDate!.year, _dueDate!.month, _dueDate!.day, 23, 59);
    Navigator.pop(
      context,
      TaskQuickAddData(
        title: title,
        notes: _notes.text.trim(),
        priority: _priority,
        priorityExplicit: true,
        dueDate: dueDate,
        project: _course.text.trim().isEmpty ? null : _course.text.trim(),
        dueLabel: dueDate == null ? 'No due date' : _dueLabel(dueDate),
      ),
    );
  }
}
