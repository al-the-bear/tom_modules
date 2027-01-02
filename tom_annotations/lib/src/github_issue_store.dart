/// The D11 §6 GitHub-Issues annotation backend: one issue thread per annotated
/// section.
///
/// Three decisions carry this file, and each of them is a defence against a
/// specific way the correspondence can be lost:
///
/// 1. **A section is identified by a hidden body marker, not by the issue
///    number, title or label.** A number changes on transfer, a title is the
///    first thing a human edits, and GitHub *drops labels the target repository
///    does not have* when an issue is transferred. Only the body survives all
///    three verbatim. The label remains the fast query key; the marker is the
///    truth, and finding an issue by marker re-applies its missing labels.
/// 2. **The fenced `<namespace>-collaboration` block is authoritative for todos
///    and appointments; issue open/closed is a write-only projection.** Reading
///    state back from a bit would collapse a multi-todo bucket, and reading it
///    back from checkboxes would lose `estimate`, `tags` and `dependencies`
///    outright.
/// 3. **Every write merges before it patches.** GitHub offers no compare-and-
///    swap on an issue body, so the only defence against overwriting a
///    colleague is to re-read, three-way merge with the same D11 §7.2 function
///    the sidecar uses, write, and verify. That is what makes a concurrent
///    remote edit merge rather than vanish.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_basics/utilities.dart';
import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:tom_core_storage/github.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_github_api/tom_github_api.dart';
import 'package:uuid/uuid.dart';
import 'package:yaml/yaml.dart' as yaml;

import 'annotation_journal.dart';
import 'annotation_merge.dart';
import 'annotation_store.dart';
import 'package:tom_basics/diagnostics.dart';
import 'annotation.dart';
import 'internal.dart';
import 'collaboration.dart';
import 'collaboration_container.dart';
import 'comment.dart';

/// Raised when GitHub answers, but not in a way the backend can act on.
class TomGitHubAnnotationException implements Exception, TomStructuredFailure {
  final String anchor;
  final String operation;
  final Object? cause;

  const TomGitHubAnnotationException(this.anchor, this.operation, {this.cause});

  /// The section, the operation (a phrase this file writes), and GitHub's
  /// status — not GitHub's message, which is not this codebase's text.
  @override
  Map<String, Object> get diagnosticFields => {
    'section': anchor,
    'operation': operation,
    if (cause != null) 'cause': cause.runtimeType.toString(),
    if (cause case final GitHubException github) 'status': github.statusCode,
  };

  @override
  String toString() =>
      'Annotations on section $anchor: could not '
      '$operation${cause == null ? '' : ' ($cause)'}';
}

/// `TomAnnotationStore` over GitHub Issues (D11 §6).
final class TomGitHubIssueAnnotationStore extends TomAnnotationStoreBase {
  /// Put on every managed issue so one label query finds the whole
  /// family. Without it, loading a folder would mean either listing every
  /// issue in the repository or issuing one query per known anchor.
  String get familyLabel => format.familyLabel;

  /// The searchable text of the body marker.
  ///
  /// Separate from the per-anchor label prefix on purpose: the label is capped
  /// at 50 characters, the body is not, so the marker stays spelled out.
  String get _markerKey => format.markerKey;

  /// Retirement cannot delete anything on this backend — the annotations live
  /// in issue threads a team is reading — so it makes the issues
  /// *undiscoverable* instead, by rewriting the marker key
  /// ([TomIssueFormat.retireIssueBody]). Neutralising the key rather than the
  /// whole line keeps the fact legible in the body and makes un-retiring a
  /// mechanical reverse rather than a reconstruction.

  String get _commentMarkerPrefix => '<!-- ${scope.names.commentField}=';
  static const _markerSuffix = ' -->';

  /// Bounded like the D3 §2.3 CAS retries: a body race is rare, and a loop
  /// that never gives up turns a busy issue into a hang.
  static const _maxBodyAttempts = 3;

  /// The namespace a GitHub-authored comment's annotation id is derived under.
  ///
  /// Derived rather than minted so that two clones — and two runs on one
  /// clone — agree on the id of a comment this module did not write. A random id
  /// would make the same human comment a different annotation on every host.
  static final _commentIdNamespace = Namespace.url.value;

  final GitHubApiClient client;

  /// How this store writes its issues.
  TomIssueFormat get format => TomIssueFormat(scope.names);
  final String owner;
  final String repo;

  @override
  final TomAnnotationScope scope;

  /// Where mutations wait when the transport is unreachable (D11 §7.3).
  final TomAnnotationJournal journal;

  final DateTime Function() clock;

  /// Supplies the human hint an issue is titled with. A hint only — the marker
  /// is authoritative — so a caller with no headline to hand may omit it.
  final String Function(String anchor)? headlineOf;

  /// How long GitHub may take to show a newly created issue in a *list* or
  /// *search* result.
  ///
  /// Measured against a real repository rather than assumed: an issue created
  /// at t=0 was missing from the label-filtered list at 0.9 s, 2.3 s and 3.5 s
  /// and present at 4.8 s; a second run put the unfiltered list at 5.3 s and
  /// the label-filtered one at 5.7 s. `getIssue` by number, by contrast, is
  /// fresh immediately. So this is a property of GitHub's index, not of one
  /// endpoint, and querying differently does not escape it.
  ///
  /// The lag also **grows with the repository**: re-measured against the same
  /// repository once it held ~340 annotated issues, the three samples were
  /// 4.2 s, 5.1 s and 6.1 s. That is not alarming in itself, but it moved the
  /// worst case from 5.7 s to 6.1 s while the default stood still, and the
  /// direction is the one that matters — a bigger repository is the case a
  /// product meets later, not earlier.
  ///
  /// Fifteen seconds is roughly double the worst measurement *at that size*,
  /// which is the margin the design intends: the cost of being wrong is not
  /// symmetric (see [_settleIndex]). Too long costs one extra wait per flush
  /// that creates anything — five seconds, once, and never per section. Too
  /// short costs a section a **second issue**, which nothing afterwards merges
  /// and no user can see happening. Tests set it to zero to skip the settle
  /// entirely.
  @visibleForTesting
  final Duration listConsistencyWindow;

  /// The shipped default for [listConsistencyWindow], named so that a caller
  /// reasoning about the margin — a scale test, say — can compare against the
  /// value that actually ships rather than restating it.
  @visibleForTesting
  static const defaultListConsistencyWindow = Duration(seconds: 15);

  /// anchor → issue number (the D3 §3 cache D11 §6.1 calls for).
  final Map<String, int> _issueNumbers = {};

  /// anchor → prose outside the fenced block, preserved across rewrites so
  /// a human's note in the issue body is not collateral damage of a todo edit.
  final Map<String, String> _issueProse = {};

  /// anchor → the bucket as last seen on GitHub: the **merge ancestor**.
  /// Without it an item a colleague added would be indistinguishable from one
  /// we deleted.
  final Map<String, TomAnchorAnnotations> _base = {};

  /// anchor → (annotation comment id → GitHub comment id). GitHub owns comment
  /// identity; this is the only place the two id spaces meet.
  final Map<String, Map<String, int>> _commentIds = {};

  /// Sections whose native comment thread has been fetched (D11 §3
  /// `loadAnchor`).
  final Set<String> _threadsLoaded = {};

  /// anchor → the entity tag of the thread as last read, and the thread it
  /// tagged. A **cache**, deliberately apart from [_base], which is the merge
  /// ancestor: the two coincide only until a merge adopts a colleague's
  /// change, and a live measurement showed they must stay apart. A `304`
  /// hands back
  /// the cached thread; our own writes drop both, because a tag kept across
  /// `_syncComments` would answer `304` about a thread we just changed.
  final Map<String, String> _threadEtags = {};
  final Map<String, List<TomComment>> _threadCache = {};

  /// Mutations applied in memory but not yet pushed, in order — the journal's
  /// input if the push turns out to be impossible.
  final List<_RecordedMutation> _recorded = [];

  /// Whether [_enumerateByMarker] has indexed **every** marker in the
  /// repository.
  ///
  /// False until an enumeration completes, and false again whenever one could
  /// not see everything. Only `true` licenses a resolution to read "the label
  /// found nothing" as "no issue exists" (D11 §6.1.1).
  bool _markerIndexComplete = false;

  /// Whether the last enumeration indexed **every** marker in the repository.
  ///
  /// Exposed so a measurement can *report* it. An incomplete index is a cost
  /// (every resolution pays for its own search again), not a fault, and it
  /// heals itself as GitHub's index catches up — but a suite that cannot see
  /// which of the two regimes it measured is reporting a number without its
  /// units.
  @visibleForTesting
  bool get markerIndexComplete => _markerIndexComplete;

  /// What the marker search claimed to hold, against how many markered issues
  /// the load established exist. Null until a load has run.
  ///
  /// These are the two figures whose disagreement `_enumerateByMarker` refuses
  /// to ignore; see its doc for why `known` counts the enumeration's own
  /// rescues as well as the family-label walk's issues.
  @visibleForTesting
  ({int indexed, int known})? get markerIndexCoverage => _markerIndexCoverage;

  ({int indexed, int known})? _markerIndexCoverage;

  /// Sections the marker enumeration rescued — present in the repository but
  /// absent from the family-label walk, i.e. transferred or label-stripped.
  ///
  /// Healed **lazily**, when the section is actually resolved, rather than in
  /// the enumeration itself. Re-labelling everything it finds would turn a
  /// read-only load into a burst of mutative writes against the ~80/minute
  /// content-creation limit (D11 §6.1.2) — on exactly the path whose cheapness
  /// is the point.
  final Set<String> _needsLabelRestore = {};

  /// anchor → when we last failed to find an issue for it.
  ///
  /// Negative results need caching as much as positive ones: without this,
  /// every flush of a section whose annotations were all deleted would re-run
  /// the label query *and* the marker search to be told "still nothing".
  ///
  /// A *timestamp* rather than a set, because a negative expires. GitHub's
  /// issue list and search are eventually consistent (see
  /// [listConsistencyWindow]), so "not found" is only ever a statement about
  /// the index at that instant — cached forever, it would make a colleague's
  /// brand-new thread permanently invisible to this store.
  final Map<String, DateTime> _noIssueSince = {};

  /// Conflicts auto-resolved by the last [flush], for the merge view (D4).
  final List<TomAnnotationConflict> conflicts = [];

  /// The D3 §7 port. Bound by the composition root; the default discards, so
  /// forgetting to bind it changes what a build *reports* and never what it
  /// does.
  ///
  /// What the store reports here is the one fact it holds at exactly the
  /// moment it matters and that nothing else can see: a marker enumeration
  /// that could **not** complete (D11 §6.1.1). The fallback is correct and
  /// silent — every later resolution pays its own two searches — so a
  /// repository that crosses GitHub's search ceiling gets a create-flush 100×
  /// more expensive per section with nothing said, and the first sign is a bulk
  /// import drawing throttles for no visible reason.
  final TomDiagnostics diagnostics;

  TomBackoffPolicy _backoff = TomBackoffPolicy.defaults;

  /// The D3 §1.2 `sync` group's backoff, which decides how long a pause lasts
  /// when GitHub stated no instant ([pause]).
  TomBackoffPolicy get backoff => _backoff;

  @override
  void adoptBackoff(TomBackoffPolicy policy) => _backoff = policy;

  /// Samples the [backoff] jitter, in `[0, 1)`. Injectable for tests.
  @visibleForTesting
  double Function() jitterSource = _defaultJitter;

  static final _random = math.Random();

  static double _defaultJitter() => _random.nextDouble();

  TomAnnotationPause? _pause;

  /// The rate limit this store is waiting out (D11 §7.3).
  ///
  /// This is the backend that meets a content-creation block: an unpaced
  /// burst of comments earns one, and issue and comment writes are what it
  /// refuses. A client that stops at the refusal was measured to see it clear
  /// in a minute or two, so it is a wait and not a failure — the work goes to
  /// the journal, nothing more is sent until the instant has passed, and the
  /// D28 loop delivers it then. Sending on through a block is what extends it.
  @override
  TomAnnotationPause? get pause {
    final pause = _pause;
    if (pause == null || !pause.until.isAfter(clock())) return null;
    return pause;
  }

  TomGitHubIssueAnnotationStore({
    required this.client,
    required this.owner,
    required this.repo,
    required this.scope,
    TomAnnotationJournal? journal,
    DateTime Function()? clock,
    this.headlineOf,
    this.listConsistencyWindow = defaultListConsistencyWindow,
    this.diagnostics = const TomNullDiagnostics(),
  }) : journal = journal ?? TomMemoryAnnotationJournal(),
       clock = clock ?? (() => DateTime.now().toUtc());

  /// The issue number currently cached for [anchor]; for diagnostics and
  /// for a test that wants to assert the correspondence directly.
  @visibleForTesting
  int? issueNumberFor(String anchor) => _issueNumbers[anchor];

  /// Every section with an annotation issue, plus anything already in memory.
  ///
  /// The correspondence cache, not the buckets, is what this backend knows: a
  /// section whose only annotations are comments has an issue and no bucket
  /// until its thread is fetched. Falling back to the inherited
  /// `state.buckets.keys` would make such a section invisible to the D11 §5
  /// migration — which retires this store immediately afterwards.
  @override
  Iterable<String> knownAnchors() => {
    ..._issueNumbers.keys,
    ...state.buckets.keys,
  };

  // ── Loading ─────────────────────────────────────────────────────────────

  @override
  @protected
  Future<void> loadAll() async {
    // One paginated label query rather than one query per section: the family
    // label exists precisely so this is O(pages), not O(sections).
    final issues = await _guard('*', 'list the annotation issues', () {
      return client.listAllIssues(
        owner: owner,
        repo: repo,
        state: 'all',
        labels: [familyLabel],
      );
    });

    for (final issue in issues) {
      final anchor = format.anchorOf(issue.body);
      if (anchor == null) continue;
      _issueNumbers[anchor] = issue.number;
      _absorbBody(anchor, issue.body);
      // A transfer keeps the labels the target repository already defines, so
      // an issue can arrive with the family label and without its section
      // label. The walk finds it all the same; the missing label is restored
      // on its first resolution, as for an issue only the marker found.
      if (!issue.labels.any(
        (label) => label.name == format.anchorLabel(anchor),
      )) {
        _needsLabelRestore.add(anchor);
      }
    }

    // The label walk cannot see an issue that arrived by transfer into a
    // repository without the family label, because GitHub drops the labels the
    // target does not define — which is the whole reason D11 §6.1 has a marker
    // step at all. Enumerating the marker *here*, once, is what
    // lets every later resolution skip its own search.
    await _enumerateByMarker();
  }

  /// Indexes every issue in the repository carrying a section marker, in one
  /// paginated search, and records whether that enumeration was **complete**.
  ///
  /// This is the warm index D11 §6.1.1 permits a resolution to trust, and it is
  /// built from the *marker* rather than from the family label deliberately.
  /// A label-built index cannot answer the question the per-section search
  /// asks: a transferred issue arrives with its labels dropped (a live test
  /// measures exactly that), so it is absent from the label walk and present
  /// in the repository. An index that missed it would turn "the label found
  /// nothing" into "no issue exists" and create a duplicate — losing D11 §6.1's
  /// guarantee that a transfer cannot orphan a section, silently, in the
  /// **normal** case of a store that has loaded.
  ///
  /// Cost moves rather than appearing: a create-flush of *n* new sections paid
  /// 2*n* searches (D11 §6.1.1), and pays this enumeration's pages instead —
  /// one per 100 annotated sections, once.
  ///
  /// **Completeness is checked, not assumed.** GitHub's search caps at 1000
  /// results and may answer `incomplete_results` under load, so an enumeration
  /// that could not see everything leaves [_markerIndexComplete] false and
  /// every resolution goes on paying for its own search. A partial index that
  /// claimed to be whole would be worse than none: it would answer "no issue"
  /// for sections it simply never reached.
  ///
  /// **`total_count` describes the search index, not the repository**, and the
  /// two are not the same set. Measured against a real repository holding 460
  /// markered issues, the marker search answered `total_count: 283` with
  /// `incomplete_results: false` — a third of the repository missing, reported
  /// as a complete answer, because from search's point of view it *was* one.
  /// An enumeration that terminated on `seen >= total_count` alone therefore
  /// indexed 283 issues and set [_markerIndexComplete], which licenses a
  /// resolution to read "the label found nothing" as "no issue exists" — the
  /// duplicate this design exists to prevent, reintroduced by believing a
  /// figure that was never about the repository.
  ///
  /// So completeness needs a second, *local* witness, and one is available
  /// without another request: **every markered issue this load has already
  /// established exists** — the family-label walk's, plus whatever this
  /// enumeration itself rescued. If search's own `total_count` does not reach
  /// that number, search is demonstrably missing issues that are demonstrably
  /// there.
  ///
  /// The witness has to include the rescues, and the reason is not symmetry.
  /// Compare against the labelled set alone and search's rescues count toward
  /// covering it: three labelled issues search has not absorbed, plus three
  /// transferred ones it has, is `total_count: 3` against six known — which
  /// reads as complete while search holds *none* of the three it was being
  /// checked against.
  ///
  /// It is a necessary condition and not a sufficient one: an issue that is
  /// in neither index is in neither count, so nothing local can see it. What
  /// this removes is the silent failure; what survives is the honest expense
  /// of paying for a search per resolution while the index catches up.
  Future<void> _enumerateByMarker() async {
    const perPage = 100;
    // Capped where GitHub caps: past 1000 results the API stops paginating, so
    // asking for page 11 answers nothing useful and spends search budget.
    const maxPages = 10;

    var seen = 0;
    for (var page = 1; page <= maxPages; page++) {
      final result = await _guard(
        '*',
        'enumerate the section markers',
        () => client.searchIssues(
          query: 'repo:$owner/$repo is:issue "$_markerKey" in:body',
          perPage: perPage,
          page: page,
        ),
      );
      if (result.incompleteResults) {
        _markerIndexCoverage = (
          indexed: result.totalCount,
          known: _issueNumbers.length,
        );
        _markerIndexComplete = false;
        _reportIncompleteEnumeration(
          cause: markerEnumerationIncompleteResults,
          reportedTotal: result.totalCount,
          page: page,
        );
        return;
      }
      for (final issue in result.items) {
        final anchor = format.anchorOf(issue.body);
        if (anchor == null) continue;
        // `putIfAbsent`: the label walk ran first and its issues are the same
        // ones, so this only adds what the labels could not see.
        if (_issueNumbers.containsKey(anchor)) continue;
        _issueNumbers[anchor] = issue.number;
        _absorbBody(anchor, issue.body);
        // The label walk ran first and missed it, so its labels are gone.
        _needsLabelRestore.add(anchor);
      }
      seen += result.items.length;
      // Terminated on the **total**, not on "the page came back smaller than I
      // asked for". A server is free to answer with a shorter page than
      // `per_page` requested — GitHub caps it, and does so silently — so
      // reading a short page as the last one stops the walk early and calls a
      // prefix complete. `total_count` is the only figure that says how much
      // there is; an empty page is the belt-and-braces stop, so a server that
      // reported a total it cannot deliver ends the loop rather than spinning
      // it to `maxPages`.
      if (result.items.isEmpty || seen >= result.totalCount) {
        // Counted HERE, after the rescues have been absorbed, so the witness
        // is everything this load knows exists rather than the half of it the
        // labels happened to show.
        final known = _issueNumbers.length;
        _markerIndexCoverage = (indexed: result.totalCount, known: known);
        _markerIndexComplete = result.totalCount >= known;
        if (!_markerIndexComplete) {
          _reportIncompleteEnumeration(
            cause: markerEnumerationBehindWitness,
            reportedTotal: result.totalCount,
            page: page,
          );
        }
        return;
      }
    }
    // Ran out of pages with more still to come: the repository holds more
    // annotated sections than search will enumerate.
    _markerIndexCoverage = (indexed: seen, known: _issueNumbers.length);
    _markerIndexComplete = false;
    _reportIncompleteEnumeration(
      cause: markerEnumerationPageCeiling,
      reportedTotal: seen,
      page: maxPages,
    );
  }

  /// GitHub answered `incomplete_results`: the search index was under load
  /// and declined to finish. Transient; a later load may complete.
  @visibleForTesting
  static const markerEnumerationIncompleteResults = 'incomplete-results';

  /// The walk ran out of pages with more to come: the repository holds more
  /// annotated sections than search will enumerate (the 1000-result ceiling).
  /// Permanent for this repository, and the cost law changes with it.
  @visibleForTesting
  static const markerEnumerationPageCeiling = 'page-ceiling';

  /// Search's total fell short of the markered issues this load already
  /// knew of (the D11 §6.1.1 local witness): the index is behind the
  /// repository.
  @visibleForTesting
  static const markerEnumerationBehindWitness = 'behind-witness';

  /// One D3 §7 finding per enumeration that could not complete, at `warn` —
  /// worth recording, not worth interrupting anybody over. Locators and counts
  /// only; never a body.
  ///
  /// The three causes are reported apart because their remedies differ: an
  /// `incomplete-results` answer is GitHub under load and clears on its own;
  /// `behind-witness` is an index that has not caught up with a transfer or a
  /// burst of creation and will; `page-ceiling` is the repository's size and
  /// does not, so from here every new section costs two searches and a
  /// create-flush is bound at fifteen sections a minute.
  void _reportIncompleteEnumeration({
    required String cause,
    required int reportedTotal,
    required int page,
  }) {
    diagnostics.log(
      TomDiagnosticEvent(
        operation: 'annotation.marker-index.incomplete',
        level: TomDiagnosticLevel.warn,
        at: clock(),
        fields: {
          'repository': '$owner/$repo',
          'scope': scope.folder,
          'cause': cause,
          'reportedTotal': reportedTotal,
          'known': _issueNumbers.length,
          'page': page,
        },
      ),
    );
  }

  /// Fetches [anchor]'s native comment thread, once.
  ///
  /// Deferred out of [loadAll] deliberately: comments are one request per
  /// issue, so an eager fetch would make opening a folder with 300 annotated
  /// sections cost 300 requests to show a panel the user may never open.
  @override
  Future<void> loadAnchor(String anchor) async {
    await load();
    if (_threadsLoaded.contains(anchor)) return;

    final int? number;
    final List<TomComment> remote;
    try {
      number = await _resolveIssue(anchor);
      remote = number == null ? const [] : await _fetchComments(anchor, number);
    } on TomGitHubAnnotationException {
      rethrow;
    } catch (error) {
      // The request never landed. Every mutation goes through here, so a
      // strict `loadAnchor` would make "no network" mean "no annotating" —
      // exactly the case the journal (D11 §7.3) exists to survive. The section
      // is deliberately left un-loaded, so the thread is fetched for real once
      // the transport is back.
      offlineFailures[anchor] = error;
      return;
    }

    if (number == null) {
      // Deliberately *not* marked loaded. "No issue" is the one answer here
      // that can be wrong — GitHub's index lags its writes — and
      // `_threadsLoaded` never expires, so caching a lagged miss in it would
      // hide a colleague's brand-new thread from this store for its whole life.
      // The expiring negative in `_noIssueSince` is what keeps this from
      // costing a request per keystroke; it just stops costing one *forever*.
      return;
    }
    _threadsLoaded.add(anchor);

    final bucket = state.bucketFor(anchor);
    final have = bucket.comments.map((c) => c.id).toSet();
    for (final comment in remote) {
      if (!have.contains(comment.id)) bucket.comments.add(comment);
    }
    _base[anchor] = _baseOf(anchor).copy()
      ..comments.clear()
      ..comments.addAll(remote);
    state.pruneEmpty();
  }

  // ── Persisting ──────────────────────────────────────────────────────────

  @override
  @protected
  Future<void> persist(Set<String> anchors) async {
    conflicts.clear();
    offlineFailures.clear();
    try {
      await _persist(anchors);
    } finally {
      // The count is what the user reads, and the queue is what is owed: a
      // section held by an earlier flush is still owed while the pause lasts.
      if (pause != null) {
        for (final entry in await journal.pending()) {
          offlineFailures[entry.anchor] = _pause!;
        }
      }
    }
  }

  Future<void> _persist(Set<String> anchors) async {
    // Nothing is sent while a rate limit is being waited out: the writes are
    // kept, durably, for the loop to deliver once it is over.
    if (pause != null) return _holdAll(anchors);
    // The queue goes first (D11 §7.3). A flush is the moment this store next
    // talks to GitHub, so it is also the moment it finds out the transport came
    // back — and delivering the new write while last week's is still queued
    // would publish a thread out of the order it was written in.
    await _drainJournal();
    if (pause != null) return _holdAll(anchors);
    // Sorted so a failure part way through a multi-section flush resumes at a
    // predictable point and a request log reads the same twice.
    final ordered = anchors.toList()..sort();

    // Two passes. The first writes everything that already has an issue and
    // collects the sections that would need a new one; the second creates them,
    // but only after [_settleIndex] has made "not found" mean something.
    final pending = <String>[];
    for (final anchor in ordered) {
      // A section after the one that met a limit is not sent either: the
      // refusal is account-wide, and sending on is what extends it.
      if (pause != null) {
        await _hold(anchor);
        continue;
      }
      if (await _push(anchor, mayCreate: false) == _AnchorOutcome.needsIssue) {
        pending.add(anchor);
      }
    }
    if (pending.isEmpty) return;
    if (pause != null) return _holdAll(pending);

    await _settleIndex();
    for (final anchor in pending) {
      if (pause != null) {
        await _hold(anchor);
        continue;
      }
      await _push(anchor, mayCreate: true);
    }
  }

  /// Keeps [anchor]'s writes for the loop while a [pause] is in force.
  Future<void> _hold(String anchor) async {
    offlineFailures[anchor] = _pause!;
    await _journalAnchor(anchor);
  }

  Future<void> _holdAll(Iterable<String> anchors) async {
    for (final anchor in anchors.toList()..sort()) {
      await _hold(anchor);
    }
  }

  /// Whether [error] is a rate limit, recording the [pause] it calls for.
  bool _pauseFor(TomGitHubAnnotationException error) {
    final cause = error.cause;
    if (cause == null) return false;
    final wait = tomGitHubWaitOf(
      cause,
      backoff: _backoff,
      now: clock(),
      jitterSample: jitterSource(),
    );
    if (wait == null) return false;
    _pause = TomAnnotationPause(kind: wait.kind, until: wait.until);
    diagnostics.log(
      TomDiagnosticEvent(
        operation: 'annotation.paused',
        level: TomDiagnosticLevel.warn,
        at: clock(),
        fields: {
          'repository': '$owner/$repo',
          'scope': scope.folder,
          'section': error.anchor,
          'kind': wait.kind.name,
          'until': wait.until.toIso8601String(),
        },
      ),
    );
    return true;
  }

  /// Reconciles one section under the D11 §7.3 offline rule.
  Future<_AnchorOutcome> _push(String anchor, {required bool mayCreate}) async {
    try {
      if (await _reconcile(anchor, mayCreate: mayCreate)) {
        // Deliberately *not* clearing `_recorded`: the mutations have not been
        // pushed yet, and forgetting them here would leave the second pass with
        // nothing to journal if the transport dies in between.
        return _AnchorOutcome.needsIssue;
      }
    } on TomGitHubAnnotationException catch (error) {
      // GitHub answered and refused. A rate limit is a wait: the work is kept
      // for the loop, which sends it once the limit is over. Anything else —
      // auth, validation — is not an offline condition, and journalling it
      // would hide a request that will fail identically on replay.
      if (!_pauseFor(error)) rethrow;
      await _hold(anchor);
      return _AnchorOutcome.journalled;
    } catch (error) {
      // Not a GitHub answer — the request never landed. That is the offline
      // case D11 §7.3 owns: queue this section's mutations and let the flush
      // succeed, because the work is now durable in the journal rather than
      // only in memory.
      offlineFailures[anchor] = error;
      await _journalAnchor(anchor);
      return _AnchorOutcome.journalled;
    }
    _recorded.removeWhere((m) => m.anchor == anchor);
    return _AnchorOutcome.written;
  }

  /// Re-reads [anchor]'s issue, merges, and writes the difference back.
  ///
  /// Returns true when the section needs an issue that this call declined to
  /// create, which only ever happens with `mayCreate: false`.
  Future<bool> _reconcile(String anchor, {required bool mayCreate}) async {
    if (mayCreate) {
      // The negative recorded by the first pass is precisely what must not be
      // trusted, so it is dropped rather than left to age out: re-asking is the
      // entire reason for coming back here.
      _noIssueSince.remove(anchor);
    }
    // The first pass asks the label and nothing more. A section the label
    // does not find comes back as "needs an issue", and the second pass asks
    // the marker after the shared wait — so a marker search here could only
    // ever decide what the second pass decides again. It was the third search
    // per new section (see [_settleIndex]).
    final missedAt = _noIssueSince[anchor];
    final knownAbsent =
        _markerIndexComplete ||
        (missedAt != null &&
            clock().difference(missedAt) < listConsistencyWindow);
    final resolved = await _resolveIssue(anchor, searchMarker: mayCreate);

    final int number;
    if (resolved == null) {
      final local = state.buckets[anchor] ?? TomAnchorAnnotations();
      // Deferred even with nothing local to write, unless absence is already
      // established: without the marker search this pass cannot know that no
      // issue exists, and an issue the label lost (a transfer) may be owed a
      // deletion.
      if (!mayCreate) return !(local.isEmpty && knownAbsent);
      if (local.isEmpty) return false; // Nothing to say and nowhere to say it.
      await _createIssue(anchor, local);
      return false;
    } else {
      number = resolved;
    }

    for (var attempt = 1; ; attempt++) {
      // Re-read per attempt rather than once: the previous attempt adopted its
      // merge into `state`, and *that* is what this attempt has to defend.
      final local = state.buckets[anchor] ?? TomAnchorAnnotations();
      final issue = await _guard(
        anchor,
        'read issue #$number',
        () => client.getIssue(owner: owner, repo: repo, number: number),
      );
      _absorbProse(anchor, issue.body);
      final remote = format.structuredOf(issue.body)
        ..comments.addAll(await _threadOf(anchor, number));

      final result = tomMergeAnnotations(
        TomCollaboration(buckets: {anchor: local}),
        TomCollaboration(buckets: {anchor: remote}),
        base: TomCollaboration(buckets: {anchor: _baseOf(anchor)}),
      );
      conflicts.addAll(result.conflicts);
      final merged = result.merged.buckets[anchor] ?? TomAnchorAnnotations();

      await _syncComments(anchor, number, merged: merged, remote: remote);

      final wroteBody = await _syncBody(
        anchor,
        number,
        issue: issue,
        merged: merged,
      );

      // The merge is the store's new truth — including anything the remote
      // contributed — so the caller's next read sees the colleague's edit.
      // Adopted before the race check, which reads `state`.
      adoptBucket(anchor, merged.copy());

      if (wroteBody &&
          attempt < _maxBodyAttempts &&
          await _bodyRaced(anchor, number)) {
        // Somebody patched the same body between our read and our write. Loop:
        // re-read, merge their version in, write again. The ancestor stays
        // where it was on purpose — an unverified write is not something
        // GitHub is known to hold, and recording it as the ancestor would make
        // the next attempt see our own losing edit as "unchanged" and drop it.
        continue;
      }
      _base[anchor] = merged.copy();
      return false;
    }
  }

  // ── Retirement (D11 §5) ─────────────────────────────────────────────────

  /// Retires every annotation issue this folder owns: neutralise the marker,
  /// then drop the two managed labels.
  ///
  /// The other two backends retire by moving a file into `.history/`. This one
  /// cannot: the annotations are issue threads a team is reading and GitHub is
  /// the system of record for them, so "without destroying it" here means
  /// **touch nothing but the two things that make the issue ours** — the body
  /// marker and the labels. Prose, the D11 §6.2 fenced block, the comment
  /// thread and the open/closed state are left exactly as they are.
  ///
  /// **Marker first, labels second**, and the order is load-bearing in one
  /// direction only. Interrupted after the marker, the issue still carries the
  /// labels but every resolution path verifies `anchorOf` before accepting a
  /// hit, so it is already invisible; the retirement simply resumes. Interrupted
  /// the other way round, the labels are gone but the marker is intact — and
  /// [_resolveIssue]'s marker path *restores the labels* as self-healing, so
  /// the folder would put itself straight back into discovery.
  ///
  /// Stripping the labels alone would be self-undoing for exactly that reason,
  /// which is why the marker is the part that matters.
  @override
  @protected
  Future<void> retireSource() async {
    // Load first: `_issueNumbers` is what we retire, and a store retired
    // without loading would leave every issue it never resolved discoverable.
    await load();

    // Sorted so an interrupted retirement resumes at a predictable point and a
    // request log reads the same twice.
    final ordered = _issueNumbers.keys.toList()..sort();
    for (final anchor in ordered) {
      await retireIssue(anchor: anchor, number: _issueNumbers[anchor]!);
    }

    // Every cache keyed by section is now a claim about a folder this store no
    // longer serves. Left behind, `_issueNumbers` alone would let a stray
    // `flush` write annotations back into issues we just retired.
    _issueNumbers.clear();
    _issueProse.clear();
    _base.clear();
    _threadEtags.clear();
    _threadCache.clear();
    _commentIds.clear();
    _threadsLoaded.clear();
    _noIssueSince.clear();
    _recorded.clear();
    _reflectedInMemory.clear();
    _markerIndexComplete = false;
    _needsLabelRestore.clear();

    // **Wait out the consistency window before returning.**
    //
    // D11 §5 states retirement as an observable — "a freshly constructed store
    // of the source backend on the same folder loads zero buckets" — and that
    // is the sentence the retirement UI asks an operator to verify. Measured
    // against a real repository with both indexes holding every section
    // beforehand, it was **not** true at t=0: one of three sections still
    // resolved the instant `retire()` returned, and convergence took 13.7 s.
    // An operator who verified in that gap would be told the retirement had
    // failed when it had not, and the likely next act is to retire again or
    // migrate back.
    //
    // Paid **once**, after the last write, exactly as D11 §6.1's create path
    // pays its wait once per flush rather than once per section — a retirement
    // of three hundred sections waits one window, not three hundred. The
    // constant is the same one, so the standing scale check that re-validates
    // it re-validates this too.
    //
    // A poll would return a second or two sooner and cost a request per
    // section to find that out; on a large retirement that is hundreds of
    // requests to save seconds on an act that already rewrote every issue.
    //
    // The surprise the measurement removed: the **search** index cleared as
    // fast as the label list. A neutralised body propagates in seconds, where
    // a newly created one can take minutes (a measurement found search holding
    // 283 of 460 markered issues) — so a retirement does not have to outwait
    // the lag that makes creation expensive.
    if (listConsistencyWindow > Duration.zero) {
      await Future<void>.delayed(listConsistencyWindow);
    }
  }

  // ── Issue resolution ────────────────────────────────────────────────────

  /// The issue carrying [anchor]'s annotations, or null if none exists yet.
  ///
  /// [searchMarker] false asks the label alone and answers null for "the label
  /// found nothing", without recording a negative — a caller that has not
  /// searched has not learned that no issue exists.
  Future<int?> _resolveIssue(String anchor, {bool searchMarker = true}) async {
    final cached = _issueNumbers[anchor];
    if (cached != null) {
      if (_needsLabelRestore.contains(anchor)) {
        await _restoreLabels(anchor, cached);
      }
      return cached;
    }
    final missedAt = _noIssueSince[anchor];
    if (missedAt != null &&
        clock().difference(missedAt) < listConsistencyWindow) {
      return null;
    }
    _noIssueSince.remove(anchor);

    final byLabel = await _guard(
      anchor,
      'query the section label',
      () => client.listAllIssues(
        owner: owner,
        repo: repo,
        state: 'all',
        labels: [format.anchorLabel(anchor)],
      ),
    );
    for (final issue in byLabel) {
      if (format.anchorOf(issue.body) == anchor) {
        _issueNumbers[anchor] = issue.number;
        _absorbBody(anchor, issue.body);
        return issue.number;
      }
    }

    // The label found nothing. Either the issue does not exist, or it was
    // transferred here — in which case GitHub dropped the labels the target
    // repository did not already have, and the marker is all that is left.
    //
    // Unless the markers have already been enumerated whole (D11 §6.1.1). That
    // index was built from the same query this search would run, so a section
    // missing from it is a section with no issue, and searching again asks a
    // question already answered — 2 searches per new section, which is what
    // binds a create-flush to 15 sections a minute against the 30/minute
    // search budget.
    if (_markerIndexComplete) {
      _noIssueSince[anchor] = clock();
      return null;
    }
    if (!searchMarker) return null;

    final found = await _findByMarker(anchor);
    if (found == null) {
      _noIssueSince[anchor] = clock();
      return null;
    }

    _issueNumbers[anchor] = found.number;
    _absorbBody(anchor, found.body);
    await _restoreLabels(anchor, found.number);
    return found.number;
  }

  /// Puts the family and section labels back on an issue the marker found.
  ///
  /// Self-healing, so the next lookup is a cheap label query instead of a
  /// search — and so the issue rejoins the family-label walk, which is the
  /// O(pages) index D11 §6.1 credits. An issue rescued only by the marker and
  /// never re-labelled would depend on the search enumeration forever.
  Future<void> _restoreLabels(String anchor, int number) async {
    _needsLabelRestore.remove(anchor);
    await _guard(
      anchor,
      'restore the labels on issue #$number',
      () => client.addLabelsToIssue(
        owner: owner,
        repo: repo,
        issueNumber: number,
        labels: [familyLabel, format.anchorLabel(anchor)],
      ),
    );
  }

  /// Waits out [listConsistencyWindow] so that the queries which follow see
  /// every issue that already existed when this flush began.
  ///
  /// Why a create needs this at all: "the query found nothing" and "no issue
  /// exists" are indistinguishable at the moment of asking, because the index
  /// lags. The *read* path can live with the ambiguity — a colleague's
  /// brand-new thread arriving a few seconds late is a delay, and it heals
  /// itself. The *write* path cannot: creating on a stale negative gives one
  /// section **two** issues, nothing afterwards merges them, and the
  /// correspondence is split for good. The damage is asymmetric, so the rule
  /// is asymmetric.
  ///
  /// What makes a negative trustworthy is the gap, not its age. A query issued
  /// at t + window reflects every write made before t, so a second negative
  /// after the wait *proves* no issue existed when the flush started — the
  /// strongest claim available, since a genuinely simultaneous create by
  /// another clone is a real race that no amount of polling resolves.
  ///
  /// One wait serves the whole flush rather than one per section, which is the
  /// difference between importing fifty freshly annotated sections in one
  /// window and in fifty.
  ///
  /// **What a new section costs in searches**, the budget that binds (D11
  /// §6.1: 30 a minute). With a complete marker index, none: the enumeration
  /// already answered every section. With an incomplete one, exactly two —
  /// the marker search the edit makes when it loads the section, and the
  /// confirming negative after this wait. The flush's first pass asks the
  /// label only and never searches. A first pass that searched too would be
  /// the third search a 50-section import measured live (1 → 2, 10 → 20,
  /// 50 → ~150): the edit's cached negative expires after
  /// [listConsistencyWindow], fifty edits that each pay for a search outlast
  /// it, and so the first pass searched again for an answer the second pass
  /// was always going to ask for after the wait. Re-measured live on
  /// 2026-10-01 with the index behind (187 of 298 markers indexed): fifty new
  /// sections cost 102 searches on a loaded store and 104 on a cold one (the
  /// extra four are the enumeration's pages), with 2 throttled instead of 6.
  ///
  /// **Why not one enumeration after the wait instead of a search per
  /// section.** In the regime where these searches happen at all, the
  /// enumeration has just declined to vouch for itself — `incomplete_results`,
  /// a total behind the issues the load knows exist, or the 1000-result
  /// ceiling — so a section missing from it is not shown to be absent, and a
  /// create on that negative is how a section gets a second issue. A search
  /// for one marker returns a handful of results and is not subject to
  /// either limit. Where the enumeration *is* complete, the per-section
  /// searches are already skipped.
  Future<void> _settleIndex() async {
    if (listConsistencyWindow == Duration.zero) return;
    await Future<void>.delayed(listConsistencyWindow);
  }

  Future<GitHubIssue?> _findByMarker(String anchor) async {
    final result = await _guard(
      anchor,
      'search for the section marker',
      () => client.searchIssues(
        query: 'repo:$owner/$repo is:issue "$_markerKey$anchor" in:body',
        perPage: 100,
      ),
    );
    for (final issue in result.items) {
      // Verified rather than trusted: GitHub's code search is fuzzy, and a
      // near-match would attach a section's annotations to a stranger's issue.
      if (format.anchorOf(issue.body) == anchor) return issue;
    }
    return null;
  }

  Future<int> _createIssue(String anchor, TomAnchorAnnotations bucket) async {
    final headline = headlineOf?.call(anchor);
    final issue = await _guard(
      anchor,
      'create the annotation issue',
      () => client.createIssue(
        owner: owner,
        repo: repo,
        title: headline == null || headline.isEmpty
            ? 'Annotations on $anchor'
            : headline,
        body: format.encodeIssueBody(anchor, _issueProse[anchor], bucket),
        labels: [familyLabel, format.anchorLabel(anchor)],
      ),
    );
    _issueNumbers[anchor] = issue.number;
    _noIssueSince.remove(anchor);
    _threadsLoaded.add(anchor);

    // The body carried todos/appointments; comments still need their thread.
    final posted = <TomComment>[];
    for (final comment in TomComment.sorted(bucket.comments)) {
      posted.add(await _createComment(anchor, issue.number, comment));
    }
    await _project(anchor, issue.number, bucket, currentState: issue.state);

    // The ancestor is what GitHub holds, which for comments is the posted form,
    // not the one we handed over. Adopted too, so a reader of this store sees
    // the same annotation a second clone would fetch.
    final stored = bucket.copy()
      ..comments.clear()
      ..comments.addAll(posted);
    adoptBucket(anchor, stored.copy());
    _base[anchor] = stored;
    return issue.number;
  }

  // ── Comments (canonical: the native thread) ──────────────────────────────

  Future<List<TomComment>> _threadOf(String anchor, int number) {
    _threadsLoaded.add(anchor);
    return _fetchComments(anchor, number);
  }

  /// The thread, read **conditionally** (D11 §6.1.1).
  ///
  /// The request is spent either way — this is the read a live measurement
  /// showed must not be skipped — but a `304` costs no quota and carries no
  /// body, and it witnesses the thread itself rather than the issue around
  /// it.
  Future<List<TomComment>> _fetchComments(String anchor, int number) async {
    final result = await _guard(
      anchor,
      'read the comments of issue #$number',
      () => client.listAllCommentsConditional(
        owner: owner,
        repo: repo,
        issueNumber: number,
        ifNoneMatch: _threadEtags[anchor],
      ),
    );
    if (result.notModified) {
      // Unchanged since the tagged read: the cached thread is the thread.
      // Copied out, because the caller's merge mutates what it is handed.
      return [for (final c in _threadCache[anchor]!) c.copyWith()];
    }
    final ids = _commentIds.putIfAbsent(anchor, () => {})..clear();
    final comments = <TomComment>[];
    for (final gh in result.value!) {
      final comment = _decodeComment(gh);
      ids[comment.id] = gh.id;
      comments.add(comment);
    }
    final etag = result.etag;
    if (etag == null) {
      _threadEtags.remove(anchor);
      _threadCache.remove(anchor);
    } else {
      _threadEtags[anchor] = etag;
      _threadCache[anchor] = [for (final c in comments) c.copyWith()];
    }
    return comments;
  }

  /// Our own write changed the thread: the tag no longer witnesses it.
  void _threadChanged(String anchor) {
    _threadEtags.remove(anchor);
    _threadCache.remove(anchor);
  }

  Future<void> _syncComments(
    String anchor,
    int number, {
    required TomAnchorAnnotations merged,
    required TomAnchorAnnotations remote,
  }) async {
    final ids = _commentIds.putIfAbsent(anchor, () => {});
    final remoteById = {for (final c in remote.comments) c.id: c};
    final mergedIds = merged.comments.map((c) => c.id).toSet();

    // Iteration is over a fresh sorted list, so replacing entries of
    // `merged.comments` inside the loop is safe — and necessary: every write
    // has to leave `merged` holding what GitHub now holds, because `merged`
    // becomes both the adopted state and the merge ancestor.
    for (final comment in TomComment.sorted(merged.comments)) {
      final existing = remoteById[comment.id];
      if (existing == null) {
        _replaceComment(merged, await _createComment(anchor, number, comment));
        _threadChanged(anchor);
        continue;
      }
      if (existing == comment) continue;
      // Non-null by construction: `remote` came from `_fetchComments`, which
      // records a GitHub id for every comment it decoded.
      final githubId = ids[comment.id]!;
      final updated = await _guard(
        anchor,
        'edit comment $githubId',
        () => client.updateComment(
          owner: owner,
          repo: repo,
          commentId: githubId,
          body: _encodeCommentBody(comment),
        ),
      );
      _replaceComment(merged, _decodeComment(updated));
      _threadChanged(anchor);
    }

    for (final comment in remote.comments) {
      if (mergedIds.contains(comment.id)) continue;
      final githubId = ids[comment.id]!;
      await _guard(
        anchor,
        'delete comment $githubId',
        () =>
            client.deleteComment(owner: owner, repo: repo, commentId: githubId),
      );
      ids.remove(comment.id);
      _threadChanged(anchor);
    }
  }

  /// Makes one issue undiscoverable as [anchor]'s annotation source: the
  /// body marker is neutralised (so the marker search stops matching it) and
  /// the family and section labels are removed (so the label walk stops
  /// listing it). The thread and its prose survive; nothing is deleted, and
  /// the issue is not closed — that is a caller's decision, not a
  /// retirement's.
  ///
  /// Public because a **corpus** has to be brought back to size the same way
  /// a folder is retired (D11 §5): the scale suite grows its repository by
  /// ~130 issues a run and GitHub cannot delete one, so the only way down is
  /// this, per surplus issue, and a second copy of these steps would be the
  /// one that stopped agreeing with the walk and the search.
  @visibleForTesting
  Future<void> retireIssue({
    required String anchor,
    required int number,
  }) async {
    final issue = await _guard(
      anchor,
      'read issue #$number before retiring it',
      () => client.getIssue(owner: owner, repo: repo, number: number),
    );

    final body = issue.body ?? '';
    if (format.anchorOf(body) == anchor) {
      await _guard(
        anchor,
        'neutralise the section marker on issue #$number',
        () => client.updateIssue(
          owner: owner,
          repo: repo,
          number: number,
          body: format.retireIssueBody(body, anchor),
        ),
      );
    }

    // Only the labels the issue actually carries: GitHub answers 404 for a
    // label that is not on the issue, so removing blind would turn a resumed
    // retirement into a failure.
    final present = issue.labels.map((l) => l.name).toSet();
    for (final label in [familyLabel, format.anchorLabel(anchor)]) {
      if (!present.contains(label)) continue;
      await _guard(
        anchor,
        'remove the label "$label" from issue #$number',
        () => client.removeLabelFromIssue(
          owner: owner,
          repo: repo,
          issueNumber: number,
          label: label,
        ),
      );
    }
  }

  /// Swaps the entry sharing [stored]'s annotation id for [stored] itself.
  static void _replaceComment(TomAnchorAnnotations bucket, TomComment stored) {
    final index = bucket.comments.indexWhere((c) => c.id == stored.id);
    if (index < 0) {
      bucket.comments.add(stored);
    } else {
      bucket.comments[index] = stored;
    }
  }

  /// Posts [comment] and returns it **as GitHub now holds it**.
  ///
  /// The returned form matters: GitHub owns `author`, `created` and `updated`
  /// (D11 §6.2), so the comment we sent and the comment that exists differ in
  /// three fields. Recording the sent form as the merge ancestor would make the
  /// very next reconcile see a phantom remote edit — and, because GitHub's
  /// clock is the later one, resolve it against us and discard the local edit.
  Future<TomComment> _createComment(
    String anchor,
    int number,
    TomComment comment,
  ) async {
    final created = await _guard(
      anchor,
      'post a comment on issue #$number',
      () => client.addComment(
        owner: owner,
        repo: repo,
        issueNumber: number,
        body: _encodeCommentBody(comment),
      ),
    );
    _commentIds.putIfAbsent(anchor, () => {})[comment.id] = created.id;
    return _decodeComment(created);
  }

  /// The comment body as GitHub stores it: the text, then a hidden marker
  /// carrying what GitHub has no field for.
  ///
  /// `author`, `created` and `updated` are **not** in the marker — GitHub owns
  /// them, and a second copy would be a second truth to keep in step. The
  /// editor is: GitHub's REST surface names a comment's author and not who
  /// last edited it, so `editedBy` (D11 §8.1 rule 7) rides here,
  /// percent-encoded so that an id holding `;` or `-->` cannot end the marker.
  String _encodeCommentBody(TomComment comment) {
    final parts = <String>[
      '${scope.names.commentField}=${comment.id}',
      if (comment.editedBy != null)
        'edited=${Uri.encodeComponent(comment.editedBy!)}',
      if (comment.blockId != null) 'block=${comment.blockId}',
      if (comment.replyTo != null) 'reply=${comment.replyTo}',
      if (comment.resolved) 'resolved=1',
    ];
    return '${comment.body}\n\n<!-- ${parts.join(';')} -->';
  }

  /// Reads a GitHub comment back, whether or not this module wrote it.
  ///
  /// A comment authored directly in the GitHub UI has no marker; it is ingested
  /// as a plain section-level comment (D11 §6.3) under a **derived** id, so
  /// every clone calls it the same annotation.
  ///
  /// A marker whose id is not a UUID is **refused** as a marker (D11 §1.2) and
  /// the comment is read the way an unmarked one is. Refusing the comment
  /// itself, as a sidecar refuses a malformed file, is not open here: an issue
  /// thread is text anyone with access can type into, and one hand-written
  /// marker would otherwise take a whole section's thread down with it. What
  /// is refused is the identity the marker claimed, not what the person wrote.
  TomComment _decodeComment(GitHubComment gh) {
    final lines = gh.body.split('\n');
    var markerIndex = -1;
    for (var i = lines.length - 1; i >= 0; i--) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith(_commentMarkerPrefix) &&
          trimmed.endsWith(_markerSuffix)) {
        markerIndex = i;
      }
      break;
    }

    final fields = <String, String>{};
    if (markerIndex >= 0) {
      final marker = lines[markerIndex].trim();
      for (final part
          in marker
              .substring('<!-- '.length, marker.length - _markerSuffix.length)
              .split(';')) {
        final eq = part.indexOf('=');
        if (eq < 0) continue;
        fields[part.substring(0, eq).trim()] = part.substring(eq + 1).trim();
      }
      if (!isUuid(fields[scope.names.commentField] ?? '')) markerIndex = -1;
    }

    if (markerIndex < 0) {
      return TomComment(
        id: const Uuid().v5(
          _commentIdNamespace,
          '${scope.names.gitHubCommentField}:$owner/$repo#${gh.id}',
        ),
        created: gh.createdAt,
        updated: gh.updatedAt == gh.createdAt ? null : gh.updatedAt,
        author: gh.user.login,
        body: gh.body.trimRight(),
      );
    }

    final edited = fields['edited'];
    return TomComment(
      id: fields[scope.names.commentField]!.toLowerCase(),
      created: gh.createdAt,
      updated: gh.updatedAt == gh.createdAt ? null : gh.updatedAt,
      author: gh.user.login,
      editedBy: edited == null ? null : _decodeEditor(edited),
      blockId: fields['block'],
      body: lines.sublist(0, markerIndex).join('\n').trimRight(),
      replyTo: fields['reply'],
      resolved: fields['resolved'] == '1',
    );
  }

  /// The marker's `edited=` value, or null when it is not valid
  /// percent-encoding — a hand-edited marker loses its editor, not its comment.
  static String? _decodeEditor(String encoded) {
    try {
      return Uri.decodeComponent(encoded);
    } on ArgumentError {
      return null;
    }
  }

  // ── Body (canonical: the fenced block) ──────────────────────────────────

  /// Rewrites the issue body if the fenced block changed. Returns whether it
  /// issued a patch.
  Future<bool> _syncBody(
    String anchor,
    int number, {
    required GitHubIssue issue,
    required TomAnchorAnnotations merged,
  }) async {
    final wanted = format.encodeIssueBody(anchor, _issueProse[anchor], merged);
    if (wanted == (issue.body ?? '')) {
      await _project(anchor, number, merged, currentState: issue.state);
      return false;
    }
    await _guard(
      anchor,
      'rewrite the body of issue #$number',
      () => client.updateIssue(
        owner: owner,
        repo: repo,
        number: number,
        body: wanted,
      ),
    );
    await _project(anchor, number, merged, currentState: issue.state);
    return true;
  }

  /// Whether the issue moved under us between the read and the write.
  ///
  /// GitHub offers no If-Match on an issue patch, so the only honest check is
  /// to read the body back and see whether it is the one we sent.
  Future<bool> _bodyRaced(String anchor, int number) async {
    final issue = await _guard(
      anchor,
      'verify the body of issue #$number',
      () => client.getIssue(owner: owner, repo: repo, number: number),
    );
    final merged = state.buckets[anchor] ?? TomAnchorAnnotations();
    return format.encodeIssueBody(anchor, _issueProse[anchor], merged) !=
        (issue.body ?? '');
  }

  /// Issue open/closed as a projection of todo state (D11 §6.2).
  ///
  /// **Only when the bucket has todos.** A comments-only issue carries no todo
  /// obligation, so this module has no opinion about whether it is open — and a
  /// store that closed it would be overruling the human who opened it.
  Future<void> _project(
    String anchor,
    int number,
    TomAnchorAnnotations bucket, {
    required String currentState,
  }) async {
    if (bucket.todos.isEmpty) return;
    final done = bucket.todos.every((t) => t.item.isDone);
    final obligated = bucket.appointments.any(_isOutstanding);
    final wanted = done && !obligated ? 'closed' : 'open';
    if (wanted == currentState) return;
    await _guard(
      anchor,
      'set issue #$number to $wanted',
      () => client.updateIssue(
        owner: owner,
        repo: repo,
        number: number,
        state: wanted,
      ),
    );
  }

  /// A recurring appointment is outstanding unconditionally: a series with no
  /// end never stops obliging, and expanding one to prove otherwise would cost
  /// a full recurrence walk on every write.
  bool _isOutstanding(CalendarAppointment appointment) =>
      appointment.recurrence != null || appointment.end.isAfter(clock());

  void _absorbBody(String anchor, String? body) {
    _absorbProse(anchor, body);
    final bucket = format.structuredOf(body);
    final existing = state.buckets[anchor];
    if (existing == null) {
      if (bucket.isNotEmpty) state.buckets[anchor] = bucket;
    } else {
      existing.todos
        ..clear()
        ..addAll(bucket.todos);
      existing.appointments
        ..clear()
        ..addAll(bucket.appointments);
    }
    final base = _baseOf(anchor);
    base.todos
      ..clear()
      ..addAll(bucket.todos);
    base.appointments
      ..clear()
      ..addAll(bucket.appointments);
    _base[anchor] = base;
    state.pruneEmpty();
  }

  /// Keeps whatever a human wrote in the body outside the fence, so a todo
  /// edit does not silently delete their note.
  void _absorbProse(String anchor, String? body) {
    if (body == null) {
      _issueProse.remove(anchor);
      return;
    }
    final lines = body.split('\n');
    final kept = <String>[];
    var inFence = false;
    for (final line in lines) {
      final trimmed = line.trim();
      if (!inFence && trimmed == format.fenceOpen) {
        inFence = true;
        continue;
      }
      if (inFence) {
        if (trimmed == format.fenceClose) inFence = false;
        continue;
      }
      if (format.isMarkerLine(trimmed)) {
        continue;
      }
      kept.add(line);
    }
    final prose = kept.join('\n').trim();
    if (prose.isEmpty) {
      _issueProse.remove(anchor);
    } else {
      _issueProse[anchor] = prose;
    }
  }

  TomAnchorAnnotations _baseOf(String anchor) =>
      _base.putIfAbsent(anchor, TomAnchorAnnotations.new);

  // ── Offline (D11 §7.3) ──────────────────────────────────────────────────

  /// Journal entries **this instance** queued, and whose effect memory already
  /// carries.
  ///
  /// A replay applies its entries into memory, which is right when the queue
  /// outlived the process that wrote it — memory is then a fresh read of the
  /// remote and the entries are the only record of the work. It is wrong when
  /// the queue was written by *this* run, because the mutation was applied to
  /// memory when the user made it, and memory may since have moved past it.
  ///
  /// Undo is exactly that case and is not an edge of it. A delete that failed
  /// offline sits in the queue; the user presses Ctrl-Z, the store restores
  /// the comment, and the flush that follows re-applies the queued delete on
  /// top — so the store shows the comment gone while the queue's net effect is
  /// that it exists, and whichever of the two a later replay consults wins.
  /// The store and the journal must agree, and memory is the one the user is
  /// looking at.
  final Set<String> _reflectedInMemory = {};

  /// Moves [anchor]'s recorded mutations into the durable queue.
  Future<void> _journalAnchor(String anchor) async {
    for (final mutation in _recorded.where((m) => m.anchor == anchor)) {
      final entry = await journal.append(
        anchor: mutation.anchor,
        kind: mutation.kind,
        change: mutation.change,
        id: mutation.id,
        payload: mutation.payload,
      );
      _reflectedInMemory.add(entry.key);
    }
    _recorded.removeWhere((m) => m.anchor == anchor);
  }

  /// D11 §7.3's retry: deliver the queue, and stay quiet when the transport is
  /// still down.
  ///
  /// The distinction [_push] draws is drawn again here, and it has to be: a
  /// GitHub *refusal* will refuse identically on every replay, so it propagates
  /// and the user is told; a request that never landed leaves the entries
  /// pending and reports them as the same offline failure they already were.
  /// What a queue that outlived its process reports as its failure.
  ///
  /// The original transport error died with the process that saw it, and
  /// inventing one would be worse than saying so.
  @visibleForTesting
  static const queuedBeforeThisSession =
      'queued before this session and not yet delivered';

  bool _reportedQueue = false;

  /// Makes a queue that outlived its process visible again.
  ///
  /// Without this the durability is pointless. `offlineFailures` is written on
  /// the *flush* path, so after a restart the entries are pending and the
  /// status line is empty: the user has a durable queue, no way to learn it
  /// exists, and therefore no way to retry it.
  ///
  /// It **reports** rather than delivering, which is the deliberate half. A
  /// drain here would have to decide what opening a folder should do about a
  /// GitHub *refusal*, and D11 §7.3 has already answered that — a refusal is
  /// the user's to see, not the open path's to absorb into "annotations are
  /// unavailable for this folder". So the indicator appears, and the retry it
  /// offers is the path that already tells the two failure shapes apart.
  @override
  Future<void> load() async {
    await super.load();
    if (_reportedQueue) return;
    _reportedQueue = true;
    for (final entry in await journal.pending()) {
      offlineFailures.putIfAbsent(entry.anchor, () => queuedBeforeThisSession);
    }
  }

  @override
  Future<void> retryUndelivered() async {
    // Asked for, so a throttle is asked through — an instant this side chose,
    // short, and retired by an answer — and a quota or a block is not: a quota
    // refuses until its stated reset, and sending into a block is what extends
    // it. The D28 §8 "Sync now" draws the same line, so the two
    // indicators do not answer one refusal two ways.
    final waiting = pause;
    if (waiting != null && waiting.kind != TomRateLimitKind.throttle) {
      return;
    }
    _pause = null;
    // Cleared here rather than inside the drain, because [persist] has already
    // cleared it and doing it twice would discard failures the first pass of a
    // flush had just recorded. A retry that succeeds must leave the indicator
    // empty; one that does not re-fills it below.
    offlineFailures.clear();
    await _drainJournal();
  }

  Future<void> _drainJournal() async {
    if ((await journal.pending()).isEmpty) return;
    try {
      await replayJournal();
    } on TomGitHubAnnotationException catch (error) {
      if (!_pauseFor(error)) rethrow;
      for (final entry in await journal.pending()) {
        offlineFailures[entry.anchor] = _pause!;
      }
    } catch (error) {
      // Still offline. Every entry the replay did not complete is still owed,
      // and it is re-reported per section rather than once, because the status
      // line counts sections and a silent retry would empty it.
      for (final entry in await journal.pending()) {
        offlineFailures[entry.anchor] = error;
      }
    }
  }

  /// Replays everything the journal holds, then pushes it (D11 §7.3).
  ///
  /// Entries are applied into memory first and completed **only after** the
  /// section's push succeeds, so a network that drops again mid-replay costs a
  /// repeat, never a loss.
  @visibleForTesting
  Future<void> replayJournal() async {
    final entries = await journal.pending();
    if (entries.isEmpty) return;
    await load();

    final byAnchor = <String, List<TomAnnotationJournalEntry>>{};
    for (final entry in entries) {
      byAnchor.putIfAbsent(entry.anchor, () => []).add(entry);
    }

    final ordered = byAnchor.keys.toList()..sort();
    for (final anchor in ordered) {
      await loadAnchor(anchor);
      for (final entry in byAnchor[anchor]!) {
        // Skipped when memory already carries it — see [_reflectedInMemory].
        // The push below writes memory either way, so a skipped entry is still
        // delivered; what is skipped is overwriting the user's current state
        // with a snapshot of what it was when the request failed.
        if (_reflectedInMemory.contains(entry.key)) continue;
        applyJournalEntry(entry);
      }
    }

    // The same two passes [persist] uses, for the same reason: a section whose
    // *first* annotation was authored offline is exactly the one that arrives
    // here without an issue, and creating it on an unconfirmed negative is how
    // a replay would duplicate a thread a colleague created meanwhile.
    final pending = <String>[];
    for (final anchor in ordered) {
      if (await _reconcile(anchor, mayCreate: false)) {
        pending.add(anchor);
        continue;
      }
      await _completeReplay(anchor, byAnchor[anchor]!);
    }
    if (pending.isEmpty) return;

    await _settleIndex();
    for (final anchor in pending) {
      await _reconcile(anchor, mayCreate: true);
      await _completeReplay(anchor, byAnchor[anchor]!);
    }
  }

  Future<void> _completeReplay(
    String anchor,
    List<TomAnnotationJournalEntry> entries,
  ) async {
    for (final entry in entries) {
      await journal.complete(entry.key);
      _reflectedInMemory.remove(entry.key);
    }
    dirtyAnchors.remove(anchor);
  }

  @override
  void onMutation(TomAnnotationChange change) {
    // Captured now, not at flush time: if the flush turns out to be impossible
    // the state is all we have, and an entry whose payload was resolved later
    // could have been overwritten by a subsequent edit.
    _recorded.add(
      _RecordedMutation(
        anchor: change.anchor,
        kind: change.kind,
        change: change.change,
        id: change.id,
        payload: change.change == TomAnnotationChangeKind.removed
            ? null
            : payloadOf(change),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    client.close();
  }

  /// Adds the section to every GitHub failure, so a caller reading a log knows
  /// *which* section's annotations are stuck rather than only which endpoint.
  Future<T> _guard<T>(
    String anchor,
    String operation,
    Future<T> Function() body,
  ) async {
    try {
      return await body();
    } on GitHubException catch (error) {
      throw TomGitHubAnnotationException(anchor, operation, cause: error);
    }
  }
}

/// How one section fared in one pass of a flush.
enum _AnchorOutcome {
  /// Reconciled against its issue; the recorded mutations can be forgotten.
  written,

  /// It has annotations but no issue, and this pass was not allowed to create
  /// one. Its mutations stay recorded for the second pass.
  needsIssue,

  /// The transport never landed; the mutations are in the journal.
  journalled,
}

/// One mutation held for the journal, payload captured at the moment it was
/// applied.
class _RecordedMutation {
  final String anchor;
  final TomAnnotationKind kind;
  final TomAnnotationChangeKind change;
  final String id;
  final Map<String, Object?>? payload;

  const _RecordedMutation({
    required this.anchor,
    required this.kind,
    required this.change,
    required this.id,
    this.payload,
  });
}

/// How the GitHub Issues backend writes an anchor's issue under [names]: the
/// labels, the hidden marker line that names the anchor, and the fenced block
/// that holds its todos and appointments.
///
/// A value of its own rather than members of the store, so a caller that has
/// to read or produce an issue body without a store — a fixture seeding a
/// repository, a migration, a diagnostic — uses the one encoding there is.
class TomIssueFormat {
  /// The names every label and marker is built from.
  final TomCollaborationNames names;

  const TomIssueFormat(this.names);

  static const _markerSuffix = ' -->';
  static const _fenceClose = '```';

  /// Put on every managed issue so one label query finds the whole family.
  String get familyLabel => names.issueLabel;

  /// The searchable text of the body marker.
  String get markerKey => names.anchorMarkerKey;

  String get _anchorLabelPrefix => names.anchorLabelPrefix;
  String get _markerPrefix => '<!-- ${names.anchorMarkerKey}';
  String get _retiredMarkerPrefix => '<!-- ${names.retiredAnchorMarkerKey}';

  /// The opening line of the fenced block.
  String get fenceOpen => names.fenceOpen;

  /// The closing line of the fenced block.
  String get fenceClose => _fenceClose;

  /// Whether [trimmed] is the anchor's marker line.
  bool isMarkerLine(String trimmed) =>
      trimmed.startsWith(_markerPrefix) && trimmed.endsWith(_markerSuffix);

  /// The per-anchor label.
  ///
  /// Deliberately terse. **GitHub caps a label name at 50 characters**, and an
  /// anchor is commonly a 36-character UUID; a ten-character prefix keeps the
  /// *whole* anchor in the label, so a label hit is never ambiguous.
  String anchorLabel(String anchor) => '$_anchorLabelPrefix$anchor';

  /// The hidden first line that makes an issue findable after a rename, a
  /// label edit, or a transfer into another repository.
  String anchorMarker(String anchor) => '$_markerPrefix$anchor$_markerSuffix';

  /// The section a body belongs to, or null if it carries no marker.
  String? anchorOf(String? body) => _markedAnchorOf(body, _markerPrefix);

  /// The marker a retired issue carries in place of [anchorMarker].
  String _retiredAnchorMarker(String anchor) =>
      '$_retiredMarkerPrefix$anchor$_markerSuffix';

  /// The section a **retired** body once belonged to, or null.
  ///
  /// The inverse of [anchorOf] across a retirement, and the reason the
  /// retired marker keeps the id at all: without it a retirement would be
  /// indistinguishable from a human having deleted the marker line, and there
  /// would be nothing to un-retire against.
  String? retiredAnchorOf(String? body) =>
      _markedAnchorOf(body, _retiredMarkerPrefix);

  String? _markedAnchorOf(String? body, String prefix) {
    if (body == null) return null;
    for (final line in body.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith(prefix) && trimmed.endsWith(_markerSuffix)) {
        return trimmed
            .substring(prefix.length, trimmed.length - _markerSuffix.length)
            .trim();
      }
    }
    return null;
  }

  /// [body] with its live section marker replaced by the retired one.
  ///
  /// Only the marker line is touched: the prose, the D11 §6.2 fenced block and
  /// the comment thread are the annotations themselves, and retirement is
  /// required not to destroy them.
  String retireIssueBody(String body, String anchor) {
    final lines = body.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.startsWith(_markerPrefix) &&
          trimmed.endsWith(_markerSuffix)) {
        lines[i] = _retiredAnchorMarker(anchor);
        break;
      }
    }
    return lines.join('\n');
  }

  /// The issue body for [anchor]: the marker line, whatever prose a human
  /// put outside the fence, and the D11 §6.2 fenced block holding the
  /// structured half of [bucket].
  ///
  /// Public because it is the canonical section-bucket → issue-body encoding,
  /// and a caller that has to *produce* one without driving a whole flush —
  /// a fixture seeding a repository, a migration, a diagnostic — would
  /// otherwise reimplement it, and a second encoding is a second format.
  String encodeIssueBody(
    String anchor,
    String? prose,
    TomAnchorAnnotations bucket,
  ) {
    final structured = <String, Object?>{
      if (bucket.todos.isNotEmpty)
        'todos': [
          for (final t in TomAnnotatedTodo.sorted(bucket.todos)) t.toMap(),
        ],
      if (bucket.appointments.isNotEmpty)
        'appointments': [
          for (final a in sortedAppointments(bucket.appointments)) a.toMap(),
        ],
    };

    final buffer = StringBuffer(anchorMarker(anchor))..write('\n');
    final trimmed = prose?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      buffer
        ..write('\n')
        ..write(trimmed)
        ..write('\n');
    }
    if (structured.isNotEmpty) {
      buffer
        ..write('\n')
        ..write(fenceOpen)
        ..write('\n')
        ..write(tomEmitYamlDocument(structured))
        ..write(_fenceClose)
        ..write('\n');
    }
    return buffer.toString();
  }

  /// The todos and appointments the fenced block holds. A body with no fence
  /// yields an empty bucket, which is how a comments-only issue reads.
  TomAnchorAnnotations structuredOf(String? body) {
    if (body == null) return TomAnchorAnnotations();
    final lines = body.split('\n');
    final open = lines.indexWhere((l) => l.trim() == fenceOpen);
    if (open < 0) return TomAnchorAnnotations();
    var close = -1;
    for (var i = open + 1; i < lines.length; i++) {
      if (lines[i].trim() == _fenceClose) {
        close = i;
        break;
      }
    }
    if (close < 0) return TomAnchorAnnotations();
    final text = lines.sublist(open + 1, close).join('\n');
    final parsed = yaml.loadYaml(text);
    if (parsed is! Map) return TomAnchorAnnotations();
    return TomAnchorAnnotations.fromMap(parsed);
  }
}
