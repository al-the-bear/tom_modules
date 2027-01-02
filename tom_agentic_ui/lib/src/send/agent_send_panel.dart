// Section references: TomSpecs Editor specification

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';
import 'agent_reconnect_banner.dart';
import 'agent_send_controller.dart';

/// The minimal §7 send surface: a read-only streaming output area above a
/// one-line composer (text field + Send button).
///
/// Step 12's "minimal output view" — the full chat composer, queue and trail
/// arrive in step 16. The output area auto-scrolls to the tail as chunks stream
/// in; Send is disabled while a turn is in flight or no bridge is bound.
///
/// Its words are `tom_agentic_ui`'s texts, read under the scope the panel is
/// constructed in; its grade is the element `send.agentSendPanel` there:
/// `none` draws nothing, below `full` the input is read-only and Send is
/// disabled with the not-permitted text (the answer stays readable).
class AgentSendPanel extends TomStatefulWidget {
  AgentSendPanel({super.key, required this.controller});

  /// The send controller streaming the answer.
  final AgentSendController controller;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope =>
      tomAgenticUiScopeFor(super.constructionScope);

  @override
  State<AgentSendPanel> createState() => _AgentSendPanelState();
}

class _AgentSendPanelState extends TomState<AgentSendPanel> {
  /// The texts and grades outside widgets, read under the panel's scope.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // Auto-scroll the output to the tail as new chunks arrive.
    widget.controller.addListener(_autoScroll);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_autoScroll);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _autoScroll() {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _send() {
    final prompt = _input.text.trim();
    if (prompt.isEmpty || !widget.controller.canSend) return;
    if (!texts.grade('send.agentSendPanel').isInteractive) return;
    _input.clear();
    // The controller records the answer and any failure itself.
    unawaited(widget.controller.send(prompt));
  }

  @override
  Widget buildContent(BuildContext context) {
    final grade = texts.grade('send.agentSendPanel');
    if (!grade.isVisible) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => widget.constructionScope.runInScope(() {
        final controller = widget.controller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AgentReconnectBanner(controller: controller),
            Expanded(child: _output(theme, controller)),
            const Divider(height: 1),
            _composer(theme, controller, grade),
          ],
        );
      }),
    );
  }

  Widget _output(ThemeData theme, AgentSendController controller) {
    final error = controller.errorText;
    if (error != null) {
      return _centered(
        theme,
        Icons.error_outline,
        Text(
          error,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        theme.colorScheme.error,
      );
    }
    if (controller.output.isEmpty) {
      final color = theme.colorScheme.onSurfaceVariant;
      final style = theme.textTheme.bodySmall?.copyWith(color: color);
      return _centered(
        theme,
        controller.sending ? Icons.hourglass_top : Icons.bolt_outlined,
        controller.sending
            ? TomText(
                tomId: 'output.sendingText',
                textAlign: TextAlign.center,
                style: style,
              )
            : TomText(
                tomId: 'output.idleText',
                textAlign: TextAlign.center,
                style: style,
              ),
        color,
      );
    }
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.all(12),
      child: SelectableText(
        controller.output,
        style: theme.textTheme.bodyMedium,
      ),
    );
  }

  Widget _composer(
    ThemeData theme,
    AgentSendController controller,
    TomAuthState panel,
  ) {
    final notPermitted = texts.text('common.notPermittedText.label');
    final promptGrade = TomAuthorization.resolveAuth(
      texts.path('send.promptField'),
    ).narrow(panel);
    final sendGrade = texts.grade('send.sendIconButton').narrow(panel);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: promptGrade.isVisible
                ? TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    // Below full the prompt stays selectable and copyable.
                    readOnly: !promptGrade.isInteractive,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: promptGrade.isInteractive
                          ? texts.text('common.promptHintText.label')
                          : notPermitted,
                      border: const OutlineInputBorder(),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),
          controller.sending
              ? TomIconButton.filled(
                  tomId: 'send.stopIconButton',
                  icon: const Icon(Icons.stop, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  ),
                  onPressed: () => controller.cancel(),
                )
              : TomIconButton.filled(
                  tomId: 'send.sendIconButton',
                  tooltip: !sendGrade.isInteractive
                      ? notPermitted
                      : controller.canSend
                      ? null
                      : texts.text('send.noBridgeTooltip.tooltip'),
                  icon: const Icon(Icons.send, size: 18),
                  onPressed: controller.canSend && sendGrade.isInteractive
                      ? _send
                      : null,
                ),
        ],
      ),
    );
  }

  Widget _centered(ThemeData theme, IconData icon, Widget text, Color color) {
    return SingleChildScrollView(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 8),
              text,
            ],
          ),
        ),
      ),
    );
  }
}
