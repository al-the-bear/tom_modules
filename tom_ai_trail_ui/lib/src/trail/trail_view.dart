/// The AI trail view — the live trails of the AI sessions, as a panel docked
/// below an application's editing area on the desktop and a bottom sheet on
/// the phone.
///
/// Rendering follows the VS Code extension's trail: a run header with the
/// user's instruction; thinking, collapsed and dimmed; the answer as Markdown;
/// each tool call a card with its arguments as JSON, a status and its result
/// under it; retries, stalls and notices as lines; and per run its model,
/// duration, tokens and cost.
///
/// Every widget here is constructed under `tom_ai_trail_ui`'s scope (the
/// workspace guideline `i18n.md`): its words are the entries of
/// `tom_ai_trail_ui_en.json` and its controls are graded as
/// `tom_ai_trail_ui_auth.json` declares. The model's output, the tools'
/// arguments and results and the host's messages are shown as they are.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'docked_run.dart';
import 'trail_controller.dart';
import 'trail_words.dart';

/// How many characters of a tool result show before *Expand*.
const int tomTrailResultPreview = 600;

/// The words for each entry kind, in the filter menu: the entries
/// `filter.*` under the scope it is built in.
Widget tomTrailKindLabel(LlmTrailEntryKind kind) => switch (kind) {
  LlmTrailEntryKind.run => TomText(tomId: 'filter.runText'),
  LlmTrailEntryKind.thinking => TomText(tomId: 'filter.thinkingText'),
  LlmTrailEntryKind.text => TomText(tomId: 'filter.answerText'),
  LlmTrailEntryKind.tool => TomText(tomId: 'filter.toolText'),
  LlmTrailEntryKind.notice => TomText(tomId: 'filter.noticeText'),
  LlmTrailEntryKind.summary => TomText(tomId: 'filter.summaryText'),
};

/// The key of [entry] for its expansion state and its widget.
String tomTrailEntryKey(LlmTrailEntry entry) =>
    '${entry.sessionId}/${entry.runId}/${entry.at.microsecondsSinceEpoch}/'
    '${entry.kind.name}';

/// The trail view: tabs, header, filter and the entries.
class TomAiTrailView extends TomStatefulWidget {
  final TomAiTrailController controller;

  /// Closes the view — the panel's close button, or the sheet's. Null shows
  /// none.
  final VoidCallback? onClose;

  TomAiTrailView({super.key, required this.controller, this.onClose});

  @override
  State<TomAiTrailView> createState() => _TrailViewState();
}

class _TrailViewState extends TomState<TomAiTrailView> {
  /// The height below which a docked run's actions scroll with it.
  static const _pinnedActionsMinHeight = 120.0;

  final ScrollController _scroll = ScrollController();

  /// Whether the view follows new entries: true until the reader scrolls up,
  /// and again once they scroll back to the bottom.
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    _follow = position.pixels >= position.maxScrollExtent - 24;
  }

  void _followToEnd([int attempts = 3]) {
    if (!_follow || attempts == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_follow) return;
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      _scroll.jumpTo(position.maxScrollExtent);
      // A lazily built list learns its true extent only as the entries near
      // the end are laid out, so the end moves once more after the jump.
      _followToEnd(attempts - 1);
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    // The builder runs outside the build, so it re-enters the scope the
    // view was constructed in.
    builder: (context, _) => widget.constructionScope.runInScope(() {
      final c = widget.controller;
      final entries = c.entries;
      final selected = c.selected;
      final docked = selected == null ? null : c.dockedRun(selected);
      final overview = selected == null
          ? c.dockedRuns
          : const <TomDockedAiRun>[];
      _followToEnd();
      return Column(
        key: const Key('tom-ai-trail'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Tabs(controller: c, onClose: widget.onClose),
          _Header(controller: c),
          const Divider(height: 1),
          // The run started from the application in this session: its preview
          // and decision, above the trail it writes. Loose,
          // so a short run leaves the trail its room and a long one
          // scrolls within three fifths of the view.
          if (docked != null) ...[
            Flexible(
              flex: 3,
              child: LayoutBuilder(
                // In a short view (a low bottom panel) the actions scroll
                // with the run instead of being pinned below it, so nothing
                // overflows.
                builder: (context, constraints) =>
                    constraints.maxHeight < _pinnedActionsMinHeight
                    ? SingleChildScrollView(
                        key: Key('tom-ai-trail-dock-${docked.sessionId}'),
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            docked.buildView(context),
                            docked.buildActions(context),
                          ],
                        ),
                      )
                    : Column(
                        key: Key('tom-ai-trail-dock-${docked.sessionId}'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                              child: docked.buildView(context),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                            child: docked.buildActions(context),
                          ),
                        ],
                      ),
              ),
            ),
            const Divider(height: 1),
          ] else if (overview.isNotEmpty) ...[
            _RunsOverview(controller: c, runs: overview),
            const Divider(height: 1),
          ],
          Expanded(
            flex: 2,
            child: entries.isEmpty && docked != null
                ? const SizedBox.shrink()
                : entries.isEmpty
                ? Center(
                    child: c.sessions.isEmpty
                        ? TomText(
                            key: const Key('tom-ai-trail-empty'),
                            tomId: 'trail.emptyText',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        : TomText(
                            key: const Key('tom-ai-trail-empty'),
                            tomId: 'trail.filteredEmptyText',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                  )
                : ListView.builder(
                    key: const Key('tom-ai-trail-list'),
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    itemCount: entries.length,
                    itemBuilder: (context, i) =>
                        widget.constructionScope.runInScope(
                          () => _Entry(
                            key: ValueKey(tomTrailEntryKey(entries[i])),
                            entry: entries[i],
                            controller: c,
                            showSession: c.selected == null,
                          ),
                        ),
                  ),
          ),
        ],
      );
    }),
  );
}

/// The tab row: **All**, one tab per session (running ones marked, each
/// closable), then the filter, *Copy all* and close.
class _Tabs extends TomStatelessWidget {
  final TomAiTrailController controller;
  final VoidCallback? onClose;

  _Tabs({required this.controller, this.onClose});

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final c = controller;
    final scope = TomScope.current;
    return Container(
      color: theme.colorScheme.surfaceContainer,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _Tab(
                    key: const Key('tom-ai-trail-tab-all'),
                    label: null,
                    selected: c.selected == null,
                    onTap: () => c.select(null),
                  ),
                  for (final id in c.sessions)
                    _Tab(
                      key: Key('tom-ai-trail-tab-$id'),
                      id: id,
                      label: c.sessionName(id),
                      selected: c.selected == id,
                      running: c.isRunning(id),
                      deciding: c.needsDecision(id),
                      onTap: () => c.select(id),
                      onClose: () => c.closeSession(id),
                      onMenu: (context) =>
                          scope.runInScope(() => _sessionMenu(context, c, id)),
                    ),
                ],
              ),
            ),
          ),
          TomIconButton(
            key: const Key('tom-ai-trail-new-session'),
            tomId: 'trail.newSessionIconButton',
            icon: const Icon(Icons.add, size: 18),
            onPressed: () => _newSession(context, c),
          ),
          TomPopupMenuButton<LlmTrailEntryKind>(
            key: const Key('tom-ai-trail-filter'),
            tomId: 'trail.filterSelect',
            icon: Icon(
              c.hidden.isEmpty ? Icons.filter_list : Icons.filter_list_alt,
              size: 18,
            ),
            onSelected: c.toggleKind,
            itemBuilder: (context) => scope.runInScope(
              () => [
                for (final kind in LlmTrailEntryKind.values)
                  CheckedPopupMenuItem(
                    key: Key('tom-ai-trail-filter-${kind.name}'),
                    value: kind,
                    checked: !c.hidden.contains(kind),
                    child: tomTrailKindLabel(kind),
                  ),
              ],
            ),
          ),
          TomIconButton(
            key: const Key('tom-ai-trail-copy-all'),
            tomId: 'trail.copyAllIconButton',
            icon: const Icon(Icons.copy_all, size: 18),
            onPressed: c.entries.isEmpty
                ? null
                : () => _copy(
                    context,
                    c,
                    c.plainText,
                    TomTexts(scope).text('trail.copiedAllMessage.text'),
                  ),
          ),
          if (onClose != null)
            TomIconButton(
              key: const Key('tom-ai-trail-close'),
              tomId: 'trail.closeIconButton',
              icon: const Icon(Icons.close, size: 18),
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}

class _Tab extends TomStatelessWidget {
  final String id;

  /// The session's name; null for the **All** tab, which is named by the
  /// entry `tabs.allText`.
  final String? label;
  final bool selected;
  final bool running;

  /// Whether the session's docked run waits for the user's decision.
  final bool deciding;
  final VoidCallback onTap;
  final VoidCallback? onClose;
  final void Function(BuildContext context)? onMenu;

  _Tab({
    super.key,
    this.id = '',
    required this.label,
    required this.selected,
    required this.onTap,
    this.running = false,
    this.deciding = false,
    this.onClose,
    this.onMenu,
  });

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(color: color);
    final name = label;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? theme.colorScheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (running) ...[
              SizedBox(
                key: Key('tom-ai-trail-running-${id.isEmpty ? 'All' : id}'),
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: color,
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (deciding) ...[
              TomTooltip(
                tomId: 'tabs.decidingTooltip',
                child: Icon(
                  Icons.pending_actions,
                  key: Key('tom-ai-trail-deciding-$id'),
                  size: 14,
                  color: theme.colorScheme.tertiary,
                ),
              ),
              const SizedBox(width: 4),
            ],
            name == null
                ? TomText(tomId: 'tabs.allText', style: labelStyle)
                : Text(name, style: labelStyle),
            if (onMenu case final menu?)
              Builder(
                builder: (context) => InkWell(
                  key: Key('tom-ai-trail-tab-menu-$id'),
                  onTap: () => menu(context),
                  child: TomTooltip(
                    tomId: 'tabs.sessionMenuTooltip',
                    child: Icon(Icons.arrow_drop_down, size: 16, color: color),
                  ),
                ),
              ),
            if (onClose != null)
              InkWell(
                key: Key('tom-ai-trail-tab-close-${id.isEmpty ? 'All' : id}'),
                onTap: onClose,
                child: TomTooltip(
                  tomId: 'tabs.closeTabTooltip',
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.close, size: 14, color: color),
                  ),
                ),
              )
            else
              const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

/// The **All** tab's overview of the runs started from the application: one line
/// each, saying where it is; selecting one shows its session's tab.
class _RunsOverview extends StatelessWidget {
  final TomAiTrailController controller;
  final List<TomDockedAiRun> runs;

  const _RunsOverview({required this.controller, required this.runs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        key: const Key('tom-ai-trail-runs'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final run in runs)
            InkWell(
              key: Key('tom-ai-trail-run-${run.sessionId}'),
              onTap: () => controller.select(run.sessionId),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    Icon(
                      run.needsDecision
                          ? Icons.pending_actions
                          : run.isWorking
                          ? Icons.hourglass_top
                          : Icons.check,
                      size: 14,
                      color: run.needsDecision
                          ? theme.colorScheme.tertiary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      controller.sessionName(run.sessionId),
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        run.statusLine,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where the selected session's trail is written, and why.
class _Header extends TomStatelessWidget {
  final TomAiTrailController controller;

  _Header({required this.controller});

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final selected = controller.selected;
    final status = controller.fileStatus;
    final Widget body;
    if (selected == null) {
      body = TomText(tomId: 'header.everySessionText', style: style);
    } else if (status == null) {
      body = TomText(
        key: const Key('tom-ai-trail-memory'),
        tomId: 'header.memoryText',
        style: style,
      );
    } else if (status.memoryOnly) {
      body = Row(
        children: [
          Icon(Icons.lock_outline, size: 14, color: theme.colorScheme.tertiary),
          const SizedBox(width: 4),
          Expanded(
            child: TomText(
              key: const Key('tom-ai-trail-memory'),
              tomId: 'header.memoryOnlyText',
              params: {'reason': status.reason},
              style: style,
            ),
          ),
          if (status.keepOnDisk case final keep?)
            TomTextButton(
              key: const Key('tom-ai-trail-keep-on-disk'),
              tomId: 'header.keepOnDiskButton',
              onPressed: () => _confirmKeep(context, status.path, keep),
            ),
        ],
      );
    } else {
      body = TomText(
        key: const Key('tom-ai-trail-file'),
        tomId: 'header.writtenToText',
        params: {'path': status.path, 'reason': status.reason},
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: body,
    );
  }

  Future<void> _confirmKeep(
    BuildContext context,
    String path,
    Future<void> Function() keep,
  ) async {
    final scope = TomScope.current;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => scope.runInScope(
        () => TomAlertDialog(
          key: const Key('tom-ai-trail-keep-confirm'),
          tomId: 'keep.keepDialog',
          content: TomText(
            tomId: 'keep.explanationText',
            params: {'path': path},
          ),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.pop(context, false),
            ),
            TomFilledButton(
              key: const Key('tom-ai-trail-keep-confirm-ok'),
              tomId: 'keep.writeButton',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await controller.keepOnDisk(keep);
  }
}

Future<void> _copy(
  BuildContext context,
  TomAiTrailController controller,
  String text,
  String done,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  _notice(context, controller, kind: 'trail-copied', message: done);
}

/// Shows a notice of the view through the host's surface
/// ([TomAiTrailController.showNotice]), or as a plain snack bar.
void _notice(
  BuildContext context,
  TomAiTrailController controller, {
  required String kind,
  required String message,
}) {
  final show = controller.showNotice;
  if (show != null) {
    show(context, kind: kind, message: message);
    return;
  }
  tomShowNotice(
    ScaffoldMessenger.maybeOf(context),
    kind: kind,
    message: message,
  );
}

/// One entry, with its session badge on the **All** tab and its *Copy*.
class _Entry extends TomStatelessWidget {
  final LlmTrailEntry entry;
  final TomAiTrailController controller;
  final bool showSession;

  _Entry({
    super.key,
    required this.entry,
    required this.controller,
    required this.showSession,
  });

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final key = tomTrailEntryKey(entry);
    final texts = TomTexts(TomScope.current);
    final body = switch (entry) {
      final LlmTrailRunEntry e => _RunHeader(entry: e),
      final LlmTrailThinkingEntry e => _Thinking(
        entry: e,
        expanded: controller.isExpanded(key),
        onToggle: () => controller.toggleExpanded(key),
      ),
      final LlmTrailTextEntry e => SelectionArea(
        // tom_file_editors' renderer, made in its package's scope, where the hosts
        // mount its words.
        child: TomFileEditorTexts.atRoot(
          () => TomMarkdownBody(markdown: e.text, compact: true),
        ),
      ),
      final LlmTrailToolEntry e => _ToolCard(
        entry: e,
        expanded: controller.isExpanded(key),
        onToggle: () => controller.toggleExpanded(key),
      ),
      final LlmTrailNoticeEntry e => _Notice(entry: e),
      final LlmTrailSummaryEntry e => _Summary(entry: e),
    };
    return Padding(
      padding: EdgeInsets.only(
        top: entry is LlmTrailRunEntry ? 10 : 3,
        bottom: 3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showSession)
            Container(
              margin: const EdgeInsets.only(right: 6, top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                entry.sessionId,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          Expanded(child: body),
          TomIconButton(
            key: Key('tom-ai-trail-copy-$key'),
            tomId: 'trail.copyEntryIconButton',
            visualDensity: VisualDensity.compact,
            iconSize: 14,
            icon: Icon(Icons.copy, color: theme.colorScheme.onSurfaceVariant),
            onPressed: () => _copy(
              context,
              controller,
              tomAiTrailCopyText(entry, texts),
              texts.text('trail.copiedMessage.text'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RunHeader extends TomStatelessWidget {
  final LlmTrailRunEntry entry;

  _RunHeader({required this.entry});

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasContext =
        entry.contextSectionIds.isNotEmpty || entry.contextLength != 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.play_arrow, size: 16, color: scheme.primary),
            const SizedBox(width: 4),
            Expanded(
              // The time in the reader's zone (`TomResourceContext`).
              child: TomText(
                tomId: 'entry.runHeaderText',
                params: {
                  'purpose': entry.purpose,
                  'provider': entry.providerId,
                  'model': entry.model,
                  'at': entry.at,
                },
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ),
        if (entry.instruction case final instruction?)
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(4),
            ),
            child: SelectableText(
              instruction,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        if (hasContext)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: TomText(
              tomId: 'entry.contextText',
              params: {
                'sections': entry.contextSectionIds.length,
                'characters': entry.contextLength,
                'cut': entry.elidedCount > 0 ? entry.elidedCount : null,
                'excluded': entry.excludedCount > 0
                    ? entry.excludedCount
                    : null,
              },
              style: theme.textTheme.labelSmall,
            ),
          ),
      ],
    );
  }
}

class _Thinking extends TomStatelessWidget {
  final LlmTrailThinkingEntry entry;
  final bool expanded;
  final VoidCallback onToggle;

  _Thinking({
    required this.entry,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );
    final firstLine = entry.text.trim().split('\n').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const Key('tom-ai-trail-thinking-toggle'),
          onTap: onToggle,
          child: Row(
            children: [
              Icon(
                expanded ? Icons.expand_more : Icons.chevron_right,
                size: 16,
                color: dim?.color,
              ),
              TomText(
                tomId: 'entry.thinkingText',
                style: dim?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (!expanded) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    firstLine,
                    style: dim,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 2),
            child: SelectableText(
              entry.text,
              key: const Key('tom-ai-trail-thinking-text'),
              style: dim,
            ),
          ),
      ],
    );
  }
}

class _ToolCard extends TomStatelessWidget {
  final LlmTrailToolEntry entry;
  final bool expanded;
  final VoidCallback onToggle;

  _ToolCard({
    required this.entry,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final result = entry.result;
    final statusKey = Key('tom-ai-trail-tool-status-${entry.callId}');
    TextStyle? statusStyle(Color color) =>
        theme.textTheme.labelSmall?.copyWith(color: color);
    final (statusIcon, statusLabel) = switch (entry.status) {
      LlmToolStatus.running => (
        const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
        TomText(
          key: statusKey,
          tomId: 'entry.toolRunningText',
          style: statusStyle(scheme.onSurfaceVariant),
        ),
      ),
      LlmToolStatus.done => (
        Icon(Icons.check_circle_outline, size: 14, color: scheme.primary),
        TomText(
          key: statusKey,
          tomId: 'entry.toolDoneText',
          style: statusStyle(scheme.primary),
        ),
      ),
      LlmToolStatus.failed => (
        Icon(Icons.error_outline, size: 14, color: scheme.error),
        TomText(
          key: statusKey,
          tomId: 'entry.toolErrorText',
          style: statusStyle(scheme.error),
        ),
      ),
    };
    final text = result?.text ?? '';
    final long = text.length > tomTrailResultPreview;
    final shown = long && !expanded
        ? '${text.substring(0, tomTrailResultPreview)}…'
        : text;
    return Card(
      key: Key('tom-ai-trail-tool-${entry.callId}'),
      margin: const EdgeInsets.symmetric(vertical: 2),
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: entry.status == LlmToolStatus.failed
              ? scheme.error
              : scheme.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.build_outlined, size: 14, color: scheme.secondary),
                const SizedBox(width: 6),
                Expanded(
                  // A result whose call was trimmed away has no name.
                  child: entry.name.isEmpty
                      ? TomText(
                          tomId: 'entry.unknownToolText',
                          style: theme.textTheme.labelLarge,
                          overflow: TextOverflow.ellipsis,
                        )
                      : Text(
                          entry.name,
                          style: theme.textTheme.labelLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                statusIcon,
                const SizedBox(width: 4),
                statusLabel,
              ],
            ),
            if (entry.arguments.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(6),
                color: scheme.surfaceContainerHighest,
                child: SelectableText(entry.argumentsJson, style: mono),
              ),
            if (result != null) ...[
              const SizedBox(height: 6),
              result.isError
                  ? TomText(
                      tomId: 'entry.errorText',
                      style: statusStyle(scheme.error),
                    )
                  : TomText(
                      tomId: 'entry.resultText',
                      style: statusStyle(scheme.onSurfaceVariant),
                    ),
              SelectableText(
                shown,
                key: Key('tom-ai-trail-tool-result-${entry.callId}'),
                style: mono?.copyWith(
                  color: result.isError ? scheme.error : null,
                ),
              ),
              if (result.fullLength > text.length)
                TomText(
                  tomId: 'entry.truncatedText',
                  params: {'full': result.fullLength, 'passed': text.length},
                  style: theme.textTheme.labelSmall,
                ),
              if (long)
                Align(
                  alignment: Alignment.centerLeft,
                  child: expanded
                      ? TomTextButton(
                          key: Key('tom-ai-trail-tool-expand-${entry.callId}'),
                          tomId: 'entry.collapseButton',
                          onPressed: onToggle,
                        )
                      : TomTextButton(
                          key: Key('tom-ai-trail-tool-expand-${entry.callId}'),
                          tomId: 'entry.expandButton',
                          params: {'length': text.length},
                          onPressed: onToggle,
                        ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Notice extends TomStatelessWidget {
  final LlmTrailNoticeEntry entry;

  _Notice({required this.entry});

  /// The line in the reader's words ([tomAiTrailNoticeLine]).
  String _line(TomTexts texts) => tomAiTrailNoticeLine(entry, texts);

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomTexts(TomScope.current);
    final color = entry.isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    final icon = switch (entry.noticeKind) {
      LlmTrailNoticeKind.session => Icons.circle_outlined,
      LlmTrailNoticeKind.retry => Icons.replay,
      LlmTrailNoticeKind.stall => Icons.hourglass_bottom,
      LlmTrailNoticeKind.notice => Icons.info_outline,
      LlmTrailNoticeKind.error => Icons.warning_amber_outlined,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: SelectableText(
            _line(texts),
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _Summary extends TomStatelessWidget {
  final LlmTrailSummaryEntry entry;

  _Summary({required this.entry});

  @override
  Widget buildContent(BuildContext context) {
    final usage = entry.usage;
    final theme = Theme.of(context);
    final failed =
        entry.outcome == LlmRunOutcome.failed ||
        entry.outcome == LlmRunOutcome.timeout;
    final color = failed
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(
          switch (entry.outcome) {
            LlmRunOutcome.completed => Icons.check,
            LlmRunOutcome.cancelled => Icons.stop_circle_outlined,
            LlmRunOutcome.failed => Icons.error_outline,
            LlmRunOutcome.timeout => Icons.timer_off_outlined,
          },
          size: 14,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          // The model's name is the far end's; the words and the numbers'
          // formats are the reader's.
          child: TomText(
            key: const Key('tom-ai-trail-summary'),
            tomId: 'entry.summaryText',
            params: {
              'outcome': entry.outcome.name,
              'seconds': entry.duration.inMilliseconds / 1000,
              'toolCalls': entry.toolCalls,
              'rounds': entry.rounds,
              'model': entry.model,
              'input': usage?.inputTokens,
              'output': usage?.outputTokens,
              'cached': (usage?.cacheReadTokens ?? 0) > 0
                  ? usage!.cacheReadTokens
                  : null,
              'cost': usage?.costUsd,
            },
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// The splitter above the docked panel: dragging it sets the panel's height,
/// written once the drag ends.
class TomAiTrailSplitter extends StatelessWidget {
  final TomAiTrailController controller;

  /// The tallest the panel may be — the space the editing area can give up.
  final double maxHeight;

  const TomAiTrailSplitter({
    super.key,
    required this.controller,
    required this.maxHeight,
  });

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeRow,
    child: GestureDetector(
      key: const Key('tom-ai-trail-splitter'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) {
        final next = controller.height - details.delta.dy;
        controller.dragHeight(next > maxHeight ? maxHeight : next);
      },
      onVerticalDragEnd: (_) => controller.commitHeight(),
      child: SizedBox(
        height: 6,
        child: Center(
          child: Container(height: 1, color: Theme.of(context).dividerColor),
        ),
      ),
    ),
  );
}

/// The panel docked below the editing area: the splitter and the
/// view, at the stored height — never more than [available] leaves the
/// editing area room for.
class TomAiTrailPanel extends TomStatelessWidget {
  final TomAiTrailController controller;

  /// The height the editing area and the panel share.
  final double available;

  TomAiTrailPanel({
    super.key,
    required this.controller,
    required this.available,
  });

  /// The panel's drawn height: the stored one, but at most two thirds of
  /// [available], so a height dragged out on a tall screen does not bury the
  /// editor on a short one.
  static double _drawnHeight(double stored, double available) {
    final cap = available * 2 / 3;
    final floor = TomAiTrailController.minHeight;
    final max = cap < floor ? floor : cap;
    return stored > max ? max : stored;
  }

  @override
  Widget buildContent(BuildContext context) {
    final max = _drawnHeight(double.infinity, available);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TomAiTrailSplitter(controller: controller, maxHeight: max),
        SizedBox(
          key: const Key('tom-ai-trail-panel'),
          height: _drawnHeight(controller.height, available),
          child: TomAiTrailView(
            controller: controller,
            onClose: () => controller.setOpen(false),
          ),
        ),
      ],
    );
  }
}

/// Opens the trail as a bottom sheet — the phone layout. The view reads its
/// words under the scope the sheet is opened from.
Future<void> showTomAiTrailSheet(
  BuildContext context,
  TomAiTrailController controller,
) {
  final scope = TomScope.current;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => scope.runInScope(
      () => SizedBox(
        key: const Key('tom-ai-trail-sheet'),
        height: MediaQuery.sizeOf(sheetContext).height * 0.75,
        child: TomAiTrailView(
          controller: controller,
          onClose: () => Navigator.pop(sheetContext),
        ),
      ),
    ),
  );
}

/// The status-line chip: the AI trail and how many sessions are running.
/// On the desktop it opens and closes the docked panel; on the phone it opens
/// the bottom sheet. Absent on a root with no AI transport.
class TomAiTrailChip extends TomStatelessWidget {
  final TomAiTrailController controller;

  /// Whether this is the phone layout, where the trail is a bottom sheet.
  final bool phone;

  TomAiTrailChip({super.key, required this.controller, this.phone = false});

  @override
  Widget buildContent(BuildContext context) {
    if (!controller.isAvailable) return const SizedBox.shrink();
    final scope = TomScope.current;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => scope.runInScope(() {
        final theme = Theme.of(context);
        final running = controller.runningCount;
        final color = running > 0
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant;
        final chip = InkWell(
          key: const Key('tom-ai-trail-chip'),
          onTap: phone
              ? () => scope.runInScope(
                  () => showTomAiTrailSheet(context, controller),
                )
              : controller.toggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timeline, size: 14, color: color),
                if (running > 0) ...[
                  const SizedBox(width: 3),
                  Text(
                    '$running',
                    key: const Key('tom-ai-trail-chip-count'),
                    style: theme.textTheme.labelSmall?.copyWith(color: color),
                  ),
                ],
                if (!phone) ...[
                  const SizedBox(width: 4),
                  TomText(
                    tomId: 'chip.trailText',
                    style: theme.textTheme.labelSmall?.copyWith(color: color),
                  ),
                ],
              ],
            ),
          ),
        );
        return !phone && controller.isOpen
            ? TomTooltip(tomId: 'chip.hideTooltip', child: chip)
            : TomTooltip(tomId: 'chip.showTooltip', child: chip);
      }),
    );
  }
}

/// A session tab's menu: which gestures run in it, and for a
/// session the user created, rename and remove. Called in the scope the
/// tabs were built in.
Future<void> _sessionMenu(
  BuildContext context,
  TomAiTrailController c,
  String id,
) async {
  final session = c.registry.byId(id);
  if (session == null) return;
  final box = context.findRenderObject()! as RenderBox;
  final at = box.localToGlobal(Offset(0, box.size.height));
  final scope = TomScope.current;
  final choice = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
    items: [
      TomCheckedPopupMenuItem(
        key: const Key('tom-ai-trail-session-actions'),
        tomId: 'menu.actionsMenuItem',
        value: 'actions',
        checked: c.registry.actionSession == id,
        child: TomText(tomId: 'menu.actionsMenuItem'),
      ),
      TomCheckedPopupMenuItem(
        key: const Key('tom-ai-trail-session-agent'),
        tomId: 'menu.agentMenuItem',
        value: 'agent',
        checked: c.registry.agentSession == id,
        child: TomText(tomId: 'menu.agentMenuItem'),
      ),
      if (!session.isBuiltIn) ...[
        const PopupMenuDivider(),
        TomPopupMenuItem(
          key: const Key('tom-ai-trail-session-rename'),
          tomId: 'menu.renameMenuItem',
          value: 'rename',
          child: TomText(tomId: 'menu.renameMenuItem'),
        ),
        TomPopupMenuItem(
          key: const Key('tom-ai-trail-session-remove'),
          tomId: 'menu.removeMenuItem',
          value: 'remove',
          child: TomText(tomId: 'menu.removeMenuItem'),
        ),
      ],
    ],
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'actions':
      c.registry.useForActions(id);
    case 'agent':
      c.registry.useForAgent(id);
    case 'rename':
      final name = await showDialog<String>(
        context: context,
        builder: (context) =>
            scope.runInScope(() => _RenameDialog(initial: session.name)),
      );
      if (name != null) await c.renameSession(id, name);
    case 'remove':
      try {
        await c.removeSession(id);
      } on LlmSessionException catch (e) {
        if (context.mounted) {
          _notice(
            context,
            c,
            kind: 'ai-session',
            message: tomAiTrailSessionErrorText(e)!,
          );
        }
      }
  }
}

/// Creates a session: an internal one, or one bound to a quest
/// folder of a registered Workspace root. Called in the scope the tabs were
/// built in.
Future<void> _newSession(BuildContext context, TomAiTrailController c) async {
  final scope = TomScope.current;
  final folders = await c.questFolders?.call() ?? const <String>[];
  if (!context.mounted) return;
  final result = await showDialog<(String, String?)>(
    context: context,
    builder: (context) => scope.runInScope(
      () => _NewSessionDialog(
        questFolders: folders,
        questAvailable: c.questFolders != null,
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  try {
    await c.createSession(result.$1, questFolder: result.$2);
  } on LlmSessionException catch (e) {
    if (context.mounted) {
      _notice(
        context,
        c,
        kind: 'ai-session',
        message: tomAiTrailSessionErrorText(e)!,
      );
    }
  }
}

/// Asks for a session's new name.
class _RenameDialog extends TomStatefulWidget {
  _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends TomState<_RenameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) => TomAlertDialog(
    tomId: 'rename.renameDialog',
    content: TomTextField(
      key: const Key('tom-ai-session-name'),
      tomId: 'rename.nameField',
      controller: _name,
      autofocus: true,
      onSubmitted: (v) => Navigator.of(context).pop(v),
    ),
    actions: [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.of(context).pop(),
      ),
      TomFilledButton(
        key: const Key('tom-ai-session-ok'),
        tomId: 'rename.renameButton',
        onPressed: () => Navigator.of(context).pop(_name.text),
      ),
    ],
  );
}

class _NewSessionDialog extends TomStatefulWidget {
  _NewSessionDialog({required this.questFolders, required this.questAvailable});

  final List<String> questFolders;
  final bool questAvailable;

  @override
  State<_NewSessionDialog> createState() => _NewSessionDialogState();
}

class _NewSessionDialogState extends TomState<_NewSessionDialog> {
  final TextEditingController _name = TextEditingController();
  bool _quest = false;
  String? _folder;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final canCreate =
        _name.text.trim().isNotEmpty && (!_quest || _folder != null);
    return TomAlertDialog(
      key: const Key('tom-ai-new-session'),
      tomId: 'newSession.newSessionDialog',
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TomTextField(
              key: const Key('tom-ai-session-name'),
              tomId: 'newSession.nameField',
              controller: _name,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            RadioGroup<bool>(
              groupValue: _quest,
              onChanged: (v) => setState(() => _quest = v ?? false),
              child: Column(
                children: [
                  TomRadioListTile<bool>(
                    key: const Key('tom-ai-session-kind-internal'),
                    tomId: 'newSession.internalTile',
                    contentPadding: EdgeInsets.zero,
                    value: false,
                  ),
                  TomRadioListTile<bool>(
                    key: const Key('tom-ai-session-kind-quest'),
                    tomId: 'newSession.questTile',
                    contentPadding: EdgeInsets.zero,
                    value: true,
                    enabled: widget.questAvailable,
                  ),
                ],
              ),
            ),
            if (_quest)
              widget.questFolders.isEmpty
                  ? TomText(
                      key: const Key('tom-ai-session-no-quests'),
                      tomId: 'newSession.noQuestsText',
                      style: style,
                    )
                  : DropdownButton<String>(
                      key: const Key('tom-ai-session-quest-folder'),
                      isExpanded: true,
                      hint: TomText(tomId: 'newSession.questFolderText'),
                      value: _folder,
                      items: [
                        for (final folder in widget.questFolders)
                          DropdownMenuItem(
                            value: folder,
                            child: Text(
                              folder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _folder = v),
                    ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.of(context).pop(),
        ),
        TomFilledButton(
          key: const Key('tom-ai-session-create'),
          tomId: 'newSession.createButton',
          onPressed: canCreate
              ? () => Navigator.of(
                  context,
                ).pop((_name.text, _quest ? _folder : null))
              : null,
        ),
      ],
    );
  }
}
