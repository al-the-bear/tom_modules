# Changelog

## Unreleased

- `ChatComposerPanel` and `AgentConnectionPicker` take `readOnly` and
  `readOnlyTooltip`, as `PromptQueueView` does: a host whose own grade for
  the view is lower narrows the panel's grade to `read`, so nothing queues,
  sends, picks a profile or binds, under the host's not-permitted text, while
  the answer and the servers stay readable and scrollable.

## 0.2.0

- Texts and authorization: every user-visible text is an entry of
  `lib/resources/tom_agentic_ui_en.json`, read by an id relative to the
  package under the scope a view or controller is constructed in (the
  package's own scope at the root, `tomAgenticUiScope`, when that is none of
  the package's); the protectable elements are declared in
  `lib/resources/tom_agentic_ui_auth.json`. Each view and panel honours its
  own grade: `none` draws nothing, below `full` its changing controls are
  disabled with the not-permitted text and its content stays readable. The
  controls carry grades of their own.
- The views are Tom widgets (`TomStatefulWidget` / `TomStatelessWidget`):
  their constructors are no longer `const`.
- `AgentSendController.errorText`: the last failure as the user reads it,
  the controller's own failures (no bridge bound, an aborted reconnect) in
  the package's words. The send coordinator and the queue record it.
- `ChangeEntry.summary` is a method taking the `TomTexts` to word it in.
- `PlaceholderPreview.emptyHint` is optional; by default the package's
  `preview.emptyText`.
- `PromptQueueView.readOnly` and `readOnlyTooltip`: a host that lets the
  user only read the queue disables Send next, Retry, Move up, Move down and
  Remove; `readOnlyTooltip` replaces the not-permitted text on them. The
  items stay shown.
- The example installs its assembled texts (`buildkit :tom-resources`) and
  constructs the views under the scope `tom_agentic_ui`.

## 0.1.0

- The agent and chat views and controllers over `tom_core_agentic`, taken
  out of Tom Forge's `tom_forge_agentic`, which re-exports them: the chat
  composer and placeholder preview, the send coordinator, controller, panel
  and reconnect banner, the prompt queue and trail with their controllers,
  the agent connection controller and picker, and the change log with its
  panels. Their tests moved with them.
- An example: the composer over a fake agent connection.
