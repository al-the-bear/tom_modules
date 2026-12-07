/// The typed resource notation of a todo's `resources` and of the leases:
/// `<type>://<server>[:<port>]/<type-specific part>`.
///
/// - `git://<server>/<owner>/<repository>[@<branch>][#<path>]`: a whole
///   repository, or a folder (a path ending in `/`) or file in it; plain
///   paths, no globs;
/// - `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`;
/// - `named://<name>`, e.g. `named://release/tom_uam@1.1`.
///
/// The TypeScript twin is the extension's `src/utils/todoResource.ts`; both
/// pass the example list `test/fixtures/resource_examples.yaml`.
library;

/// The three resource types.
enum TomTodoResourceType {
  git('git'),
  gitRelease('git-release'),
  named('named');

  const TomTodoResourceType(this.wire);
  final String wire;
}

/// Why a resource is refused.
enum TomTodoResourceError {
  /// Not the notation's shape.
  syntax,

  /// Too short to name what it stands for (a bare repository name, a server
  /// without owner and repository, an empty name).
  short,

  /// A path with a glob.
  glob,

  /// A path that is not plain: absolute, an empty, `.` or `..` segment.
  path,

  /// A type other than `git`, `git-release` and `named`.
  type,
}

/// A refused resource, with its [code].
class TomTodoResourceException extends FormatException {
  TomTodoResourceException(this.code, String message, String source)
    : super(message, source);

  final TomTodoResourceError code;
}

/// What the older forms map to: the server of `<owner>/<repository>` and
/// `github/…`, the repository `ai:…` paths lie in, and the name prefix of
/// `infra:…`.
class TomTodoResourceLegacy {
  const TomTodoResourceLegacy({
    this.server = 'github.com',
    this.aiOwner = 'al-the-bear',
    this.aiRepository = 'tom_agent_state',
    this.infraPrefix = 'infra',
  });

  final String server;
  final String aiOwner;
  final String aiRepository;
  final String infraPrefix;
}

/// One resource, in its parts. [format] gives the normal form: the server in
/// lower case, no default port, the repository without `.git`.
class TomTodoResource {
  const TomTodoResource._({
    required this.type,
    this.server,
    this.port,
    this.owner,
    this.repository,
    this.branch,
    this.path,
    this.tag,
    this.asset,
    this.name,
    this.legacy,
  });

  /// A `git://` resource.
  factory TomTodoResource.git({
    required String server,
    int? port,
    required String owner,
    required String repository,
    String? branch,
    String? path,
  }) => parse(
    _formatGit(server.toLowerCase(), port, owner, repository, branch, path),
  );

  final TomTodoResourceType type;
  final String? server;
  final int? port;
  final String? owner;
  final String? repository;
  final String? branch;

  /// A folder ends in `/`; null for the whole repository.
  final String? path;
  final String? tag;
  final String? asset;
  final String? name;

  /// The older form it was read from; null for the notation itself.
  final String? legacy;

  bool get isLegacy => legacy != null;

  /// A `git://` resource without a path.
  bool get isWholeRepository => type == TomTodoResourceType.git && path == null;

  /// A `git://` resource whose path ends in `/`.
  bool get isFolder => path?.endsWith('/') ?? false;

  /// The ports left out of the normal form.
  static const Set<int> defaultPorts = {22, 80, 443, 9418};

  static final RegExp _typed = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*)://(.*)$');
  static final RegExp _server = RegExp(r'^([A-Za-z0-9.-]+)(?::(\d+))?$');
  static final RegExp _segment = RegExp(r'^[A-Za-z0-9._~+@%-]+$');
  static final RegExp _branch = RegExp(r'^[A-Za-z0-9._/+-]+$');
  static final RegExp _globChars = RegExp(r'[*?\[\]{}]');
  static final RegExp _legacyRepo = RegExp(
    r'^([^/:#\s]+)/([^/:#@\s]+)(?:#(.*))?$',
  );

  /// Reads [text]: the notation, or an older form mapped never narrower
  /// ([legacy] says where to). Throws [TomTodoResourceException].
  static TomTodoResource parse(
    String text, {
    TomTodoResourceLegacy legacy = const TomTodoResourceLegacy(),
  }) {
    final source = text.trim();
    if (source.isEmpty) {
      throw _refuse(TomTodoResourceError.short, 'empty', text);
    }
    if (RegExp(r'\s').hasMatch(source)) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'a resource has no spaces',
        text,
      );
    }
    final typed = _typed.firstMatch(source);
    if (typed == null) return _parseLegacy(source, legacy);
    final rest = typed.group(2)!;
    return switch (typed.group(1)!) {
      'git' => _parseGit(rest, text),
      'git-release' => _parseRelease(rest, text),
      'named' => _parseNamed(rest, text),
      final other => throw _refuse(
        TomTodoResourceError.type,
        'unknown type "$other": git, git-release or named',
        text,
      ),
    };
  }

  /// [parse], or null when [text] is refused.
  static TomTodoResource? tryParse(
    String text, {
    TomTodoResourceLegacy legacy = const TomTodoResourceLegacy(),
  }) {
    try {
      return parse(text, legacy: legacy);
    } on TomTodoResourceException {
      return null;
    }
  }

  /// [text] in the normal form (an older form mapped).
  static String normalise(
    String text, {
    TomTodoResourceLegacy legacy = const TomTodoResourceLegacy(),
  }) => parse(text, legacy: legacy).format();

  /// The `git://` resource of a clone's [remote] (SSH, scp-like or HTTPS),
  /// with an optional [branch] and [path].
  static TomTodoResource fromRemote(
    String remote, {
    String? branch,
    String? path,
  }) {
    final text = remote.trim();
    String host;
    int? port;
    String rest;
    final scp = RegExp(
      r'^(?:[^@/\s]+@)?([^:/\s]+):(?!//)(.+)$',
    ).firstMatch(text);
    if (RegExp(r'^[a-z+]+://').hasMatch(text)) {
      final uri = Uri.parse(text);
      host = uri.host;
      port = uri.hasPort ? uri.port : null;
      rest = uri.path;
    } else if (scp != null) {
      host = scp.group(1)!;
      rest = scp.group(2)!;
    } else {
      throw _refuse(
        TomTodoResourceError.syntax,
        'not a remote URL (SSH or HTTPS)',
        remote,
      );
    }
    final segments = rest.split('/').where((s) => s.isNotEmpty).toList();
    if (host.isEmpty || segments.length != 2) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'a remote names <owner>/<repository> on a server',
        remote,
      );
    }
    return parse(
      _formatGit(
        host.toLowerCase(),
        port,
        segments[0],
        segments[1],
        branch,
        path,
      ),
    );
  }

  static TomTodoResource _parseLegacy(
    String source,
    TomTodoResourceLegacy legacy,
  ) {
    if (source.startsWith('ai:')) {
      return _mapped(
        _formatGit(
          legacy.server,
          null,
          legacy.aiOwner,
          legacy.aiRepository,
          null,
          _globPrefix(source.substring(3)),
        ),
        source,
      );
    }
    if (source.startsWith('infra:')) {
      final name = source.substring(6);
      if (name.isEmpty) {
        throw _refuse(
          TomTodoResourceError.short,
          'infra: names nothing',
          source,
        );
      }
      return _mapped('named://${legacy.infraPrefix}/$name', source);
    }
    final repo = _legacyRepo.firstMatch(
      source.startsWith('github/') ? source.substring(7) : source,
    );
    if (repo == null) {
      throw _refuse(
        TomTodoResourceError.short,
        'a short form: write git://<server>/<owner>/<repository>, '
        'git-release://… or named://…',
        source,
      );
    }
    final glob = repo.group(3);
    return _mapped(
      _formatGit(
        legacy.server,
        null,
        repo.group(1)!,
        repo.group(2)!,
        null,
        glob == null ? null : _globPrefix(glob),
      ),
      source,
    );
  }

  /// The path a glob stands within, never narrower: up to the last `/`
  /// before its first glob character; null (the whole repository) when the
  /// glob starts in the first segment or is empty.
  static String? _globPrefix(String glob) {
    if (glob.isEmpty) return null;
    final first = glob.indexOf(_globChars);
    if (first < 0) return glob;
    final slash = glob.lastIndexOf('/', first);
    return slash < 0 ? null : glob.substring(0, slash + 1);
  }

  static TomTodoResource _mapped(String text, String legacy) {
    final r = parse(text);
    return TomTodoResource._(
      type: r.type,
      server: r.server,
      port: r.port,
      owner: r.owner,
      repository: r.repository,
      branch: r.branch,
      path: r.path,
      tag: r.tag,
      asset: r.asset,
      name: r.name,
      legacy: legacy,
    );
  }

  static (String, int?, List<String>) _serverAndSegments(
    String rest,
    String text,
  ) {
    final slash = rest.indexOf('/');
    if (slash < 0) {
      throw _refuse(
        TomTodoResourceError.short,
        'names a server only: add /<owner>/<repository>',
        text,
      );
    }
    final server = _server.firstMatch(rest.substring(0, slash));
    if (server == null) {
      throw _refuse(TomTodoResourceError.syntax, 'not a server', text);
    }
    final port = server.group(2) == null ? null : int.parse(server.group(2)!);
    return (
      server.group(1)!.toLowerCase(),
      port == null || defaultPorts.contains(port) ? null : port,
      rest.substring(slash + 1).split('/'),
    );
  }

  static TomTodoResource _parseGit(String rest, String text) {
    final hash = rest.indexOf('#');
    final head = hash < 0 ? rest : rest.substring(0, hash);
    final path = hash < 0 ? null : rest.substring(hash + 1);
    final at = head.indexOf('@');
    final repoPart = at < 0 ? head : head.substring(0, at);
    final branch = at < 0 ? null : head.substring(at + 1);
    final (server, port, segments) = _serverAndSegments(repoPart, text);
    if (segments.where((s) => s.isNotEmpty).length < 2) {
      throw _refuse(
        TomTodoResourceError.short,
        'names no <owner>/<repository>',
        text,
      );
    }
    if (segments.length != 2 || !segments.every(_segment.hasMatch)) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'a git resource names exactly <owner>/<repository>; a path follows "#"',
        text,
      );
    }
    if (branch != null &&
        (!_branch.hasMatch(branch) ||
            branch.contains('..') ||
            branch.startsWith('/') ||
            branch.endsWith('/'))) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'not a branch: "$branch"',
        text,
      );
    }
    _checkPath(path, text);
    return TomTodoResource._(
      type: TomTodoResourceType.git,
      server: server,
      port: port,
      owner: segments[0],
      repository: _stripGit(segments[1]),
      branch: branch,
      path: path,
    );
  }

  static void _checkPath(String? path, String text) {
    if (path == null) return;
    if (path.contains(_globChars)) {
      throw _refuse(
        TomTodoResourceError.glob,
        'a path is plain: no globs (a folder ends in "/")',
        text,
      );
    }
    final segments = path.endsWith('/')
        ? path.substring(0, path.length - 1).split('/')
        : path.split('/');
    if (path.isEmpty ||
        path.startsWith('/') ||
        segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
      throw _refuse(
        TomTodoResourceError.path,
        'a path is relative to the repository, without empty, "." or ".." segments',
        text,
      );
    }
  }

  static TomTodoResource _parseRelease(String rest, String text) {
    final (server, port, segments) = _serverAndSegments(rest, text);
    if (segments.where((s) => s.isNotEmpty).length < 3) {
      throw _refuse(
        TomTodoResourceError.short,
        'names no <owner>/<repository>/releases/<tag>',
        text,
      );
    }
    if (segments.length < 4 ||
        segments.length > 5 ||
        segments[2] != 'releases' ||
        !segments.every(_segment.hasMatch)) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'a release resource reads <owner>/<repository>/releases/<tag>[/<asset>]',
        text,
      );
    }
    return TomTodoResource._(
      type: TomTodoResourceType.gitRelease,
      server: server,
      port: port,
      owner: segments[0],
      repository: _stripGit(segments[1]),
      tag: segments[3],
      asset: segments.length == 5 ? segments[4] : null,
    );
  }

  static TomTodoResource _parseNamed(String rest, String text) {
    if (rest.isEmpty) {
      throw _refuse(TomTodoResourceError.short, 'names nothing', text);
    }
    if (!rest.split('/').every(_segment.hasMatch)) {
      throw _refuse(
        TomTodoResourceError.syntax,
        'a name is segments of letters, digits and ._~+@%- joined by "/"',
        text,
      );
    }
    return TomTodoResource._(type: TomTodoResourceType.named, name: rest);
  }

  static String _stripGit(String repository) => repository.endsWith('.git')
      ? repository.substring(0, repository.length - 4)
      : repository;

  static String _formatGit(
    String server,
    int? port,
    String owner,
    String repository,
    String? branch,
    String? path,
  ) =>
      'git://$server${port == null ? '' : ':$port'}/$owner/${_stripGit(repository)}'
      '${branch == null ? '' : '@$branch'}${path == null ? '' : '#$path'}';

  static TomTodoResourceException _refuse(
    TomTodoResourceError code,
    String why,
    String text,
  ) => TomTodoResourceException(code, 'Resource "$text": $why', text);

  /// The normal form.
  String format() {
    final host = '$server${port == null ? '' : ':$port'}';
    return switch (type) {
      TomTodoResourceType.git => _formatGit(
        server!,
        port,
        owner!,
        repository!,
        branch,
        path,
      ),
      TomTodoResourceType.gitRelease =>
        'git-release://$host/$owner/$repository/releases/$tag'
            '${asset == null ? '' : '/$asset'}',
      TomTodoResourceType.named => 'named://$name',
    };
  }

  /// Whether this resource and [other] conflict:
  /// - different types never;
  /// - `git`: the same repository; a resource with a branch only with the
  ///   same branch or a whole-repository claim without one; then one path a
  ///   prefix of the other by whole segments (no path: the whole repository);
  /// - `git-release`: the same repository, then the tag and asset by the
  ///   same prefix rule;
  /// - `named`: the names by the same prefix rule.
  bool overlaps(TomTodoResource other) {
    if (type != other.type) return false;
    switch (type) {
      case TomTodoResourceType.named:
        return _prefixes(name!.split('/'), other.name!.split('/'));
      case TomTodoResourceType.gitRelease:
        return _sameRepository(other) &&
            _prefixes([tag!, ?asset], [other.tag!, ?other.asset]);
      case TomTodoResourceType.git:
        if (!_sameRepository(other)) return false;
        if (branch != other.branch) {
          final plain = branch == null ? this : other;
          return plain.path == null && (branch == null || other.branch == null);
        }
        return _prefixes(_segments(path), _segments(other.path));
    }
  }

  bool _sameRepository(TomTodoResource other) =>
      server == other.server &&
      port == other.port &&
      owner == other.owner &&
      repository == other.repository;

  static List<String> _segments(String? path) => path == null
      ? const []
      : (path.endsWith('/') ? path.substring(0, path.length - 1) : path).split(
          '/',
        );

  static bool _prefixes(List<String> a, List<String> b) {
    final n = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < n; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is TomTodoResource && other.format() == format();

  @override
  int get hashCode => format().hashCode;

  @override
  String toString() => format();
}
