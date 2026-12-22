part of 'text_reader.dart';

// 小说阅读器：滚动、翻页、仿真翻页三种模式，章节预取和连续阅读。

class _NovelReader extends ConsumerStatefulWidget {
  const _NovelReader({required this.id, required this.title, this.url});
  final String? url;
  final String id, title;
  @override
  ConsumerState<_NovelReader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_NovelReader> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  Timer? _checkpoint;
  Timer? _auto;
  bool _speaking = false;
  int _script = 0, _speechId = 0;
  late final _voice = ref.read(systemBridgeProvider);
  String _convert(String value) => switch (_script) {
    1 => convertScript(value),
    2 => convertScript(value, traditional: true),
    _ => value,
  };
  void _stopSpeech() {
    if (_speaking) {
      _speechId++;
      _speaking = false;
      _voice.stopReading();
    }
  }

  void _pauseTools() {
    _stopSpeech();
    _auto?.cancel();
    _auto = null;
  }

  Future<void> _tool(int v) async {
    final speaking = _speaking;
    setState(_pauseTools);
    if (v < 0) {
      if (speaking) return;
      final token = ++_speechId;
      setState(() => _speaking = true);
      final ok = await _voice.readAloud(_convert(_body));
      if (!mounted || _speechId != token) return;
      setState(() => _speaking = false);
      if (!ok) showMessage(context, '无法朗读，请检查系统语音引擎和语言包');
    } else if (v < 3) {
      _save();
      setState(() => _script = v);
      _save();
    } else if (v > 3) {
      if (_mode != 0) {
        showMessage(context, '请先切换到滚动模式');
        return;
      }
      _auto = Timer.periodic(const Duration(milliseconds: 40), (timer) {
        if (_restoring || _advancing || _fetching) return;
        if (!_scroll.hasClients || _scroll.position.extentAfter <= 0 || ModalRoute.of(context)?.isCurrent == false) {
          setState(_pauseTools);
          return;
        }
        _scroll.jumpTo((_scroll.offset + v / 25).clamp(0, _scroll.position.maxScrollExtent));
      });
    }
  }

  late final _cache = Directory(p.join(ref.read(appPathsProvider).cache.path, 'novels'));
  Future<String> _cached(String key, Future<String> Function() download, {bool Function(String)? valid}) async {
    final file = File(p.join(_cache.path, sha256.convert(utf8.encode(key)).toString()));
    if (await file.exists()) {
      try {
        final cached = await file.readAsString();
        if (cached.isNotEmpty &&
            (valid?.call(cached) ?? true) &&
            DateTime.now().difference(await file.lastModified()) < const Duration(hours: 12)) {
          return cached;
        }
      } on FormatException catch (_) {
        await file.delete();
      } on FileSystemException catch (_) {}
    }
    String body;
    try {
      body = await download();
      if (body.isEmpty) throw const FormatException();
    } catch (_) {
      if (await file.exists()) return file.readAsString();
      rethrow;
    }
    try {
      await file.parent.create(recursive: true);
      final part = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await part.writeAsString(body);
      await part.rename(file.path);
    } on FileSystemException catch (_) {}
    return body;
  }

  void _scrolled() {
    if (!_restoring && _mode == 0 && _sections != null) {
      _advanceIfPassed();
      _checkpoint ??= Timer(const Duration(milliseconds: 400), () {
        _checkpoint = null;
        if (mounted) _save();
      });
    }
  }

  // ─── 连续阅读：读完一章直接接着读下一章 ───

  /// 预取好的下一章正文；滚动模式下接在本章后面，翻页模式翻过最后一页时直接用。
  String? _nextBody;

  /// [_nextBody] 属于第几章；-1 表示还没开始取。
  int _nextIndex = -1;

  /// 下一章取不到（要到原站看、网络错误）时的提示。
  String? _nextError;
  int _prefetchToken = 0;

  /// 滚动模式里本章正文、接在后面的部分（下一章或章末提示）、下一章标题，以及滚动视图本身。
  final _currentKey = GlobalKey();
  final _tailKey = GlobalKey();
  final _nextHeadKey = GlobalKey();
  final _viewKey = GlobalKey();
  bool _advancing = false;

  String _nameOf(int i) => _online == null ? _sections![i] : _online![i].name;

  /// 预取下一章。换章（手动或连续阅读）后都要调一次。
  Future<void> _prefetch() async {
    final sections = _sections;
    if (sections == null) return;
    final next = _chapter + 1;
    final token = ++_prefetchToken;
    setState(() {
      _nextIndex = next;
      _nextBody = null;
      _nextError = null;
    });
    if (next >= sections.length) return;
    try {
      final body = await _read(next);
      if (!mounted || token != _prefetchToken) return;
      setState(() => _nextBody = body);
    } catch (_) {
      if (!mounted || token != _prefetchToken) return;
      setState(() => _nextError = _online == null ? '下一章读取失败' : '下一章暂时不能直接读，可能要到原站看');
    }
  }

  /// 接在本章后面的部分有多高（下一章或章末提示）。
  double get _tailHeight => (_tailKey.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0;

  /// 滚动模式下「本章」能滚动的长度：总长度去掉接在后面的部分，进度和恢复位置都按它算。
  double get _chapterExtent => (_scroll.position.maxScrollExtent - _tailHeight).clamp(0, double.infinity);

  /// 滚动模式：下一章的正文滚到屏幕顶端时，把它当成当前章，去掉上面读完的这一章，
  /// 同时把滚动位置减去去掉的高度，画面不跳。
  void _advanceIfPassed() {
    final body = _nextBody;
    if (body == null || _advancing || !_scroll.hasClients) return;
    final view = _viewKey.currentContext?.findRenderObject() as RenderBox?;
    final current = _currentKey.currentContext?.findRenderObject() as RenderBox?;
    final tail = _tailKey.currentContext?.findRenderObject() as RenderBox?;
    final head = _nextHeadKey.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || current == null || tail == null || head == null) return;
    if (!current.hasSize || !head.hasSize || !tail.attached) return;
    final nextTextTop = tail.localToGlobal(Offset.zero, ancestor: view).dy + head.size.height;
    if (nextTextTop > 0) return;
    final shift = current.size.height + head.size.height;
    _advancing = true;
    // 和去掉上一章放在同一帧生效：先修正滚动位置（不打断手指正在进行的拖动），
    // 下一次布局时内容和位置一起变，画面不跳也不闪。
    _scroll.position.correctBy(-shift);
    setState(() {
      _stopSpeech();
      _chapter = _nextIndex;
      _body = body;
      _fraction = 0;
      _nextBody = null;
      _nextIndex = -1;
      _nextError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _advancing = false;
      if (mounted) _save();
    });
    _touch();
    _prefetch();
  }

  // ─── 键盘翻页 ───

  /// 正文自己的焦点范围：点过正文、关掉菜单之后，按键仍然先交给这里。Tab 可以走出去到菜单上。
  final _keys = FocusScopeNode(debugLabel: '小说正文', traversalEdgeBehavior: TraversalEdgeBehavior.parentScope);

  /// 翻页模式里由 [_Pages] 交上来的翻页方法；已经在第一页还要往前时返回 false。
  bool Function(int direction)? _turn;

  /// 滚动模式按键滚动的动画。每一帧只加上新增的距离，不设绝对位置，中途接上下一章画面也不会跳。
  late final AnimationController _glide;
  double _glideDistance = 0;
  double _glideDone = 0;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final shift = keyboard.isShiftPressed;
    // 组合键留给复制、扩选和系统，只认 Shift + 空格。
    if (keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed) return KeyEventResult.ignored;
    if (shift && key != LogicalKeyboardKey.space) return KeyEventResult.ignored;
    final (int direction, bool page) = switch (key) {
      LogicalKeyboardKey.space => (shift ? -1 : 1, true),
      LogicalKeyboardKey.pageDown || LogicalKeyboardKey.arrowRight => (1, true),
      LogicalKeyboardKey.pageUp || LogicalKeyboardKey.arrowLeft => (-1, true),
      LogicalKeyboardKey.arrowDown => (1, false),
      LogicalKeyboardKey.arrowUp => (-1, false),
      _ => (0, false),
    };
    if (direction == 0) return KeyEventResult.ignored;
    _move(direction, page: page, repeat: event is KeyRepeatEvent);
    return KeyEventResult.handled;
  }

  /// 往前（-1）或往后（1）翻一页；滚动模式下 [page] 为 false 时只滚三行。
  void _move(int direction, {required bool page, required bool repeat}) {
    if (_fetching || _restoring) return;
    // 菜单开着时第一下只收起菜单：被它盖住的正文还没读到，不能直接翻过去。
    if (_chrome) {
      setState(() => _chrome = false);
      return;
    }
    if (_mode != 0) {
      if (_turn?.call(direction) ?? true) return;
    } else {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      if (direction > 0 || !page || position.pixels > 0) {
        // 翻一屏时重叠两行，方便接着读。
        final line = MediaQuery.textScalerOf(context).scale(_size) * _line;
        final distance = page ? math.max(line, position.viewportDimension - line * 2) : line * 3;
        final rest = !repeat && _glide.isAnimating ? _glideDistance - _glideDone : 0.0;
        _glideDistance = direction * distance + rest;
        _glideDone = 0;
        _glide.forward(from: 0);
        return;
      }
    }
    // 已经在本章开头：回到上一章的末尾。按住不放时停在这里，免得一路退过好几章。
    if (!repeat && _chapter > 0) _go(_chapter - 1, 1);
  }

  void _glideTick() {
    if (!_scroll.hasClients) return;
    final done = _glideDistance * Curves.easeOut.transform(_glide.value);
    final position = _scroll.position;
    final target = (position.pixels + done - _glideDone).clamp(0.0, position.maxScrollExtent);
    _glideDone = done;
    if (target != position.pixels) position.jumpTo(target);
  }

  /// 换章也算一次阅读，「继续」和历史按最后读的时间排。
  Future<void> _touch() async {
    await _dao.write(_scope, 'recent:${widget.id}', DateTime.now().toIso8601String());
    if (mounted) ref.invalidate(novelHistoryProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pauseTools();
      _save();
    }
  }

  late final SourceKvDao _dao;
  final _scroll = ScrollController(keepScrollOffset: false);
  List<WebBook>? _online;
  bool _fetching = false;
  Future<String> _read(int i) async {
    if (_online == null) return (await _dao.read(_scope, 'section:${widget.id}:$i'))!;
    final url = _online![i].url;
    return _cached('chapter:$url', () async {
      final text = await _fetchBook(ref, url);
      return compute(publicText, (url, text));
    });
  }

  List<String>? _sections;
  String _body = '';
  int _mode = 0;
  double _line = 1.85;
  double _spacing = 0;
  String _font = 'serif';
  bool _night = false;
  int _paper = 0;
  final _marks = <int, double>{};
  int _request = 0;

  Future<void> _index({bool marks = false}) async {
    final sections = _sections!;
    var results = [
      for (int i = 0; i < sections.length; i++)
        if (!marks || _marks.containsKey(i)) i,
    ];
    var query = '';
    var busy = false;
    bool full = false;
    int generation = 0;
    final chosen = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          Future<void> filter() async {
            final token = ++generation;
            final q = query.trim().toLowerCase();
            update(() {
              busy = full && q.isNotEmpty;
            });
            final found = <int>[];
            for (int i = 0; i < sections.length; i++) {
              if (marks && !_marks.containsKey(i)) continue;
              if (sections[i].toLowerCase().contains(q) ||
                  (full && (await _dao.read(_scope, 'section:${widget.id}:$i') ?? '').toLowerCase().contains(q))) {
                found.add(i);
              }
              if (!ctx.mounted || token != generation) return;
            }
            if (ctx.mounted) {
              update(() {
                busy = false;
                results = found;
              });
            }
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: FractionallySizedBox(
              heightFactor: 0.7,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: marks
                              ? '搜索书签'
                              : _online == null
                              ? '搜索目录，按回车检索全文'
                              : '搜索目录',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search),
                            onPressed: () {
                              full = !marks && _online == null;
                              filter();
                            },
                          ),
                        ),
                        onChanged: (v) {
                          full = false;
                          query = v;
                          filter();
                        },
                        onSubmitted: (_) {
                          full = !marks && _online == null;
                          filter();
                        },
                      ),
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (!busy && results.isEmpty) const Text('暂无匹配'),
                    Expanded(
                      child: ListView.builder(
                        itemCount: results.length,
                        itemExtent: 56,
                        itemBuilder: (_, j) {
                          final i = results[j];
                          return ListTile(
                            selected: i == _chapter,
                            title: Text(sections[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: _marks.containsKey(i) ? const Icon(Icons.bookmark) : null,
                            onTap: () => Navigator.pop(ctx, i),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (chosen != null && mounted) _go(chosen, marks ? (_marks[chosen] ?? 0) : 0);
  }

  void _settings() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (_, update) {
          void change(VoidCallback edit) {
            _save();
            setState(edit);
            _restore();
            _save();
            update(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('翻页'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (i, name) in ['上下滚动', '左右翻页', '仿真翻页'].indexed)
                        ChoiceChip(label: Text(name), selected: _mode == i, onSelected: (_) => change(() => _mode = i)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text('字体'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in {'serif': '宋体', 'sans-serif': '黑体', 'monospace': '等宽'}.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _font == e.key,
                          onSelected: (_) => change(() => _font = e.key),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('行距'),
                      Expanded(
                        child: Slider(min: 1.2, max: 2.6, value: _line, onChanged: (v) => change(() => _line = v)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('段距'),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 2,
                          divisions: 2,
                          value: _spacing,
                          onChanged: (v) => change(() => _spacing = v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String? _error;
  int _chapter = 0;
  double _size = 19;
  double _fraction = 0;
  bool _restoring = true;
  String get _key => 'position:${widget.id}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_scrolled);
    _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 180))..addListener(_glideTick);
    _dao = ref.read(sourceKvDaoProvider);
    _load();
  }

  Future<void> _load() async {
    try {
      if (widget.url != null) {
        final lastKnown = await _dao.read(_scope, 'latest:${widget.url}');
        final tocData = await _cached('directory:${widget.url}', () async {
          final items = await fetchDirectory(ref, widget.url!);
          if (items.isEmpty) throw const FormatException();
          return jsonEncode([
            for (final i in items) [i.name, i.url],
          ]);
        }, valid: (data) => lastKnown == null || (jsonDecode(data) as List).last[1] == lastKnown);
        _online = [for (final item in jsonDecode(tocData) as List) (name: item[0] as String, url: item[1] as String)];
        await _dao.write(_scope, 'latest:${widget.url}', _online!.last.url);
      }
      var toc = _online == null
          ? await _dao.read(_scope, 'toc:${widget.id}')
          : jsonEncode(_online!.map((e) => e.name).toList());
      if (toc == null) {
        final text = await _dao.read(_scope, 'body:${widget.id}');
        if (text == null) throw const FormatException();
        final legacy = await compute(splitNovel, text);
        await _dao.attachedDatabase.transaction(() async {
          await storeParts(_dao, widget.id, legacy);
          await _dao.remove(_scope, 'body:${widget.id}');
        });
        toc = await _dao.read(_scope, 'toc:${widget.id}');
      }
      final parts = (jsonDecode(toc!) as List).cast<String>();
      final marks = jsonDecode(await _dao.read(_scope, 'marks:${widget.id}') ?? '{}') as Map;
      for (final e in marks.entries) {
        _marks[int.parse(e.key)] = (e.value as num).toDouble();
      }
      final position = jsonDecode(await _dao.read(_scope, _key) ?? '{}') as Map;
      if (!mounted) return;
      _chapter = ((position['chapter'] as int?) ?? 0).clamp(0, parts.length - 1);
      _size = (position['size'] as num?)?.toDouble().clamp(14, 32) ?? 19;
      _fraction = (position['fraction'] as num?)?.toDouble().clamp(0, 1) ?? 0;
      _script = position['script'] ?? 0;
      _mode = position['mode'] ?? 0;
      _line = position['line'] ?? 1.85;
      _spacing = position['spacing'] ?? 0.0;
      _night = position['night'] ?? false;
      _paper = position['paper'] ?? 0;
      _font = position['font'] ?? 'serif';
      if (_online != null) {
        final saved = _online!.indexWhere((e) => e.url == position['url']);
        if (saved >= 0) _chapter = saved;
        await _dao.write(_scope, 'web:${widget.id}', jsonEncode([widget.title, widget.url]));
        await _dao.write(_scope, 'count:${widget.id}', '${_online!.length}');
      }
      if (!mounted) return;
      _body = await _read(_chapter);
      await _dao.write(_scope, 'recent:${widget.id}', DateTime.now().toIso8601String());
      if (!mounted) return;
      ref.invalidate(novelHistoryProvider);
      setState(() => _sections = parts);
      _restore();
      _prefetch();
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取小说，请尝试重新导入');
    }
  }

  void _restore() {
    _glide.stop();
    if (_mode != 0) {
      _restoring = false;
      return;
    }
    _restoring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_chapterExtent * _fraction);
      _restoring = false;
    });
  }

  void _save() {
    _checkpoint?.cancel();
    _checkpoint = null;
    if (_sections == null) return;
    if (_mode == 0 && !_restoring && !_advancing && _scroll.hasClients) {
      final max = _chapterExtent;
      _fraction = max > 0 ? (_scroll.offset / max).clamp(0, 1) : 0;
    }
    _dao.write(
      _scope,
      _key,
      jsonEncode({
        'chapter': _chapter,
        if (_online != null) 'url': _online![_chapter].url,
        'size': _size,
        'fraction': _fraction,
        'script': _script,
        'mode': _mode,
        'night': _night,
        'paper': _paper,
        'line': _line,
        'spacing': _spacing,
        'font': _font,
      }),
    );
  }

  Future<void> _go(int i, [double offset = 0]) async {
    final token = ++_request;
    late final String body;
    setState(() => _fetching = true);
    try {
      // 预取过的下一章直接用，不再请求一次。
      final ready = i == _nextIndex ? _nextBody : null;
      body = ready ?? await _read(i);
    } catch (_) {
      if (mounted && token == _request && _online != null) await openSite(context, ref, _online![i].url, mode: 'book');
      return;
    } finally {
      if (mounted && token == _request) setState(() => _fetching = false);
    }
    if (!mounted || token != _request) return;
    _stopSpeech();
    _body = body;
    setState(() {
      _chapter = i;
      _fraction = offset;
    });
    _restore();
    _save();
    _prefetch();
    await _touch();
  }

  void _resize(double delta) {
    _save();
    setState(() => _size = (_size + delta).clamp(14, 32));
    _restore();
    _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _checkpoint?.cancel();
    _save();
    _pauseTools();
    _glide.dispose();
    _keys.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 阅读菜单是否显示。点正文切换，菜单浮在正文上，不挤动排版。
  bool _chrome = true;

  /// 拖动章节滑块时的预览位置。
  double? _seek;

  static const _papers = <({String label, Color paper, Color ink, Color bar, Color line})>[
    (label: '米白', paper: Color(0xFFF4EEE2), ink: Color(0xFF2B2620), bar: Color(0xFFFBF7EF), line: Color(0xFFE2D9C8)),
    (label: '青灰', paper: Color(0xFFE3EAE4), ink: Color(0xFF1F2A24), bar: Color(0xFFEEF3EF), line: Color(0xFFCCD8CF)),
    (label: '夜间', paper: Color(0xFF1B1B1F), ink: Color(0xFFC9C6BD), bar: Color(0xFF26262B), line: Color(0xFF3A3A40)),
  ];

  /// 当前纸张：0 跟随主题，1 米白，2 青灰；夜间单独记在 _night。
  ({String label, Color paper, Color ink, Color bar, Color line}) _look(ColorScheme scheme) {
    if (_night) return _papers[2];
    if (_paper == 1 || _paper == 2) return _papers[_paper - 1];
    return (
      label: '跟随主题',
      paper: scheme.surface,
      ink: scheme.onSurface,
      bar: scheme.surfaceContainerLow,
      line: scheme.outlineVariant,
    );
  }

  void _setPaper(int paper, bool night) {
    _save();
    setState(() {
      _paper = paper;
      _night = night;
    });
    _save();
  }

  void _toggleMark() {
    _save();
    setState(() {
      if (_marks.remove(_chapter) == null) _marks[_chapter] = _fraction;
    });
    _dao.write(_scope, 'marks:${widget.id}', jsonEncode(_marks.map((k, v) => MapEntry(k.toString(), v))));
  }

  @override
  Widget build(BuildContext context) =>
      ReadingClock(dao: _dao, kind: '小说', active: _sections != null && _body.isNotEmpty, child: _content(context));
  Widget _content(BuildContext context) {
    final sections = _sections;
    final theme = Theme.of(context);
    if (sections == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _error == null
            ? const LoadingView()
            : Center(
                child: widget.url == null
                    ? Text(_error!)
                    : TextButton(
                        onPressed: () => openSite(context, ref, _online?[_chapter].url ?? widget.url!, mode: 'book'),
                        child: const Text('暂不可直接阅读，打开原站'),
                      ),
              ),
      );
    }
    final look = _look(theme.colorScheme);
    final insets = MediaQuery.paddingOf(context);
    final style = TextStyle(fontSize: _size, height: _line, fontFamily: _font, letterSpacing: 0.5, color: look.ink);
    final content = _convert(_body).replaceAll('\n', '\n' * (1 + _spacing.round()));
    final chapterName = _online == null ? sections[_chapter] : _online![_chapter].name;
    void toggle() => setState(() => _chrome = !_chrome);
    // 电脑窗口很宽时一行塞太多字不好读：正文最宽约 40 个字，居中。
    final measure = isDesktop ? MediaQuery.textScalerOf(context).scale(_size) * 40 : double.infinity;
    final body = _mode != 0
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: toggle,
            child: _Pages(
              key: ValueKey((_chapter, _mode, _script, _size, _line, _spacing, _font)),
              text: content,
              style: style,
              padding: EdgeInsets.fromLTRB(24, insets.top + 20, 24, insets.bottom + 28),
              maxWidth: measure,
              position: _fraction,
              turn: _mode == 2,
              bind: (turn) => _turn = turn,
              changed: (v) {
                _fraction = v;
                _save();
              },
              // 最后一页后面多一页，翻过去直接进入下一章。
              next: _chapter + 1 < sections.length ? _nameOf(_chapter + 1) : null,
              onEnd: () => _go(_chapter + 1),
            ),
          )
        : NotificationListener<ScrollEndNotification>(
            onNotification: (_) {
              if (!_restoring && _auto == null && !_glide.isAnimating) _save();
              return false;
            },
            // 正文两侧的空白也能点出菜单；点在正文上时由正文自己处理。
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: toggle,
              child: SingleChildScrollView(
                key: _viewKey,
                controller: _scroll,
                // 开头留出菜单栏的高度，刚打开时第一行不被菜单挡住。
                padding: EdgeInsets.fromLTRB(24, insets.top + 72, 24, insets.bottom + 64),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: measure),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SelectableText(content, key: _currentKey, style: style, onTap: toggle),
                        // 读到本章末尾直接接着读：后面接上预取好的下一章。
                        KeyedSubtree(key: _tailKey, child: _tail(sections, style, look.ink, toggle)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
    // 菜单用纸张的配色，夜间纸张配浅色主题时图标也要跟着变浅。
    final barTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        surface: look.bar,
        onSurface: look.ink,
        onSurfaceVariant: look.ink,
        outlineVariant: look.line,
      ),
      iconTheme: IconThemeData(color: look.ink),
    );
    return Scaffold(
      backgroundColor: look.paper,
      body: Stack(
        children: [
          Positioned.fill(
            child: FocusScope(node: _keys, autofocus: true, onKeyEvent: _onKey, child: body),
          ),
          if (_chrome)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Theme(
                data: barTheme,
                child: Material(
                  color: look.bar,
                  shape: Border(bottom: BorderSide(color: look.line)),
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '返回',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink),
                                ),
                                Text(
                                  chapterName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: look.ink.withValues(alpha: 0.75)),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<int>(
                            tooltip: '阅读工具',
                            icon: Icon(Icons.more_vert, color: look.ink),
                            onSelected: _tool,
                            itemBuilder: (_) => [
                              PopupMenuItem(value: -1, child: Text(_speaking ? '停止朗读' : '朗读本章')),
                              if (_auto != null) const PopupMenuItem(value: 3, child: Text('停止滚屏')),
                              for (final speed in [20, 45, 80])
                                PopupMenuItem(value: speed, child: Text('自动滚屏  $speed 像素/秒')),
                              for (final (i, name) in ['原文', '简体', '繁體'].indexed)
                                CheckedPopupMenuItem(value: i, checked: _script == i, child: Text(name)),
                            ],
                          ),
                          if (_fetching)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                          if (widget.url != null)
                            IconButton(
                              tooltip: '原站阅读',
                              icon: const Icon(Icons.open_in_browser),
                              onPressed: () =>
                                  openSite(context, ref, _online?[_chapter].url ?? widget.url!, mode: 'book'),
                            ),
                          IconButton(
                            tooltip: _marks.containsKey(_chapter) ? '移除本章书签' : '加入书签',
                            icon: Icon(_marks.containsKey(_chapter) ? Icons.bookmark : Icons.bookmark_outline),
                            onPressed: _toggleMark,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_chrome)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Theme(data: barTheme, child: _menu(sections, look)),
            ),
        ],
      ),
    );
  }

  /// 滚动模式里接在本章后面的部分：下一章（带标题），或者正在加载、取不到、全书完的提示。
  Widget _tail(List<String> sections, TextStyle style, Color ink, VoidCallback toggle) {
    final hint = TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.6));
    if (_chapter + 1 >= sections.length) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Text('全书完', textAlign: TextAlign.center, style: hint),
      );
    }
    final next = _nextBody;
    if (next != null && _nextIndex == _chapter + 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            key: _nextHeadKey,
            padding: const EdgeInsets.only(top: 40, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(color: ink.withValues(alpha: 0.15)),
                const SizedBox(height: 16),
                Text(
                  _nameOf(_chapter + 1),
                  textAlign: TextAlign.center,
                  style: style.copyWith(fontSize: (style.fontSize ?? 19) + 2, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          SelectableText(_convert(next).replaceAll('\n', '\n' * (1 + _spacing.round())), style: style, onTap: toggle),
        ],
      );
    }
    if (_nextError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Text(_nextError!, textAlign: TextAlign.center, style: hint),
            const SizedBox(height: 8),
            TextButton(onPressed: () => _go(_chapter + 1), child: Text('打开下一章：${_nameOf(_chapter + 1)}')),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Text('正在加载下一章…', textAlign: TextAlign.center, style: hint),
    );
  }

  Widget _menu(List<String> sections, ({String label, Color paper, Color ink, Color bar, Color line}) look) {
    final scheme = Theme.of(context).colorScheme;
    final count = sections.length;
    final shown = (_seek ?? _chapter.toDouble()).round();
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: look.ink),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(fontSize: 12, color: look.ink)),
            ],
          ),
        ),
      ),
    );
    Widget sizeButton(String label, String tip, VoidCallback? onTap) => Tooltip(
      message: tip,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: EdgeInsets.zero,
          foregroundColor: look.ink,
          side: BorderSide(color: look.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(fontSize: 15)),
      ),
    );
    final papers = <({String label, Color color, bool selected, VoidCallback onTap})>[
      (
        label: '跟随主题',
        color: Theme.of(context).scaffoldBackgroundColor,
        selected: !_night && _paper == 0,
        onTap: () => _setPaper(0, false),
      ),
      (label: '米白', color: _papers[0].paper, selected: !_night && _paper == 1, onTap: () => _setPaper(1, false)),
      (label: '青灰', color: _papers[1].paper, selected: !_night && _paper == 2, onTap: () => _setPaper(2, false)),
      (label: '夜间', color: _papers[2].paper, selected: _night, onTap: () => _setPaper(_paper, true)),
    ];
    return Material(
      color: look.bar,
      shape: Border(top: BorderSide(color: look.line)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: '上一章',
                    onPressed: _chapter > 0 ? () => _go(_chapter - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: count > 1
                        ? Slider(
                            min: 0,
                            max: (count - 1).toDouble(),
                            divisions: count - 1,
                            value: (_seek ?? _chapter.toDouble()).clamp(0, (count - 1).toDouble()),
                            label: sections[shown],
                            onChanged: (v) => setState(() => _seek = v),
                            onChangeEnd: (v) {
                              setState(() => _seek = null);
                              if (v.round() != _chapter) _go(v.round());
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                  Text(
                    '${shown + 1} / $count',
                    style: TextStyle(fontSize: 13, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  IconButton(
                    tooltip: '下一章',
                    onPressed: _chapter + 1 < count ? () => _go(_chapter + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    sizeButton('A−', '缩小字号', _size > 14 ? () => _resize(-1) : null),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${_size.round()}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink),
                      ),
                    ),
                    sizeButton('A+', '放大字号', _size < 32 ? () => _resize(1) : null),
                    const Spacer(),
                    for (final paper in papers)
                      Tooltip(
                        message: paper.label,
                        child: Semantics(
                          selected: paper.selected,
                          button: true,
                          label: paper.label,
                          // 色块 32，点按区域 44。
                          child: InkResponse(
                            onTap: paper.onTap,
                            radius: 22,
                            child: SizedBox.square(
                              dimension: 44,
                              child: Center(
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: paper.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: paper.selected ? scheme.primary : look.line,
                                      width: paper.selected ? 3 : 1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  action(Icons.format_list_bulleted, '目录', () => _index()),
                  action(Icons.bookmarks_outlined, '书签', () => _index(marks: true)),
                  action(Icons.text_fields, '排版', _settings),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pages extends StatefulWidget {
  const _Pages({
    super.key,
    required this.text,
    required this.style,
    required this.padding,
    required this.maxWidth,
    required this.position,
    required this.turn,
    required this.bind,
    required this.changed,
    this.next,
    this.onEnd,
  });
  final String text;
  final TextStyle style;

  /// 每页正文四周的留白；正文再宽也不超过 [maxWidth]，多出来的平分到两侧。
  final EdgeInsets padding;
  final double maxWidth;
  final double position;
  final bool turn;

  /// 创建时把翻页方法交给阅读器，键盘翻页用：参数 1 往后、-1 往前，已经在第一页还要往前时返回 false。
  final void Function(bool Function(int direction) turn) bind;
  final ValueChanged<double> changed;

  /// 下一章的标题；有下一章时最后一页后面多一页，翻到这页就调 [onEnd] 进入下一章。
  final String? next;
  final VoidCallback? onEnd;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  PageController? controller;
  Size? size;
  List<String> pages = [];

  /// 最近翻到的那一页从第几个字开始；还没翻过页时为空。窗口大小变了要重新分页，按它回到原来的地方。
  int? _reading;

  int _pageAt(int offset) {
    var end = 0;
    for (final (i, page) in pages.indexed) {
      end += page.length;
      if (offset < end) return i;
    }
    return pages.length - 1;
  }

  // 电脑上用滚轮翻页。
  late final WheelPager _wheel = WheelPager(_turn);

  bool _turn(int direction) {
    final pager = controller;
    if (pager == null || !pager.hasClients) return true;
    if (direction < 0 && (pager.page ?? 0) <= 0) return false;
    const duration = Duration(milliseconds: 220);
    direction > 0
        ? pager.nextPage(duration: duration, curve: Curves.easeOut)
        : pager.previousPage(duration: duration, curve: Curves.easeOut);
    return true;
  }

  @override
  void initState() {
    super.initState();
    widget.bind(_turn);
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final padding = widget.padding;
      final width = math.max(1.0, math.min(c.maxWidth - padding.horizontal, widget.maxWidth));
      final height = math.max(1.0, c.maxHeight - padding.vertical);
      final area = Size(width, height);
      if (size != area) {
        size = area;
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        final lines = painter.computeLineMetrics();
        int start = 0;
        double top = 0;
        pages = [];
        for (final l in lines) {
          final bottom = l.baseline + l.descent;
          if (bottom - top > height) {
            final at = painter.getPositionForOffset(Offset(0, l.baseline - l.ascent / 2)).offset;
            if (at > start) {
              pages.add(widget.text.substring(start, at));
              start = at;
            }
            top = l.baseline - l.ascent;
          }
        }
        pages.add(widget.text.substring(start));
        painter.dispose();
        final old = controller;
        final reading = _reading;
        controller = PageController(
          initialPage: reading == null ? (widget.position * (pages.length - 1)).round() : _pageAt(reading),
        );
        if (old != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            old.dispose();
          });
        }
      }
      final next = widget.next;
      return Listener(
        onPointerSignal: isDesktop ? _wheel.handle : null,
        child: PageView.builder(
          // 换了控制器就重建，否则会沿用旧的页码，不看 initialPage。
          key: ObjectKey(controller),
          controller: controller,
          itemCount: pages.length + (next == null ? 0 : 1),
          onPageChanged: (i) {
            if (i >= pages.length) {
              widget.onEnd?.call();
              return;
            }
            _reading = pages.take(i).fold<int>(0, (length, page) => length + page.length);
            widget.changed(i / (pages.length > 1 ? pages.length - 1 : 1));
          },
          itemBuilder: (context, i) {
            if (i >= pages.length) {
              // 过渡页：停留时已经在取下一章，取到后整页换成下一章的第一页。
              return Center(
                child: Text(
                  '下一章\n\n$next',
                  textAlign: TextAlign.center,
                  style: widget.style.copyWith(color: widget.style.color?.withValues(alpha: 0.7)),
                ),
              );
            }
            Widget framed(Widget child) => Padding(
              padding: padding,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(width: width, height: height, child: child),
              ),
            );
            final text = SingleChildScrollView(child: Text(pages[i], style: widget.style));
            if (!widget.turn) return framed(text);
            return framed(
              AnimatedBuilder(
                animation: controller!,
                child: text,
                builder: (_, child) {
                  final t = controller!.hasClients ? (controller!.page ?? i.toDouble()) - i : 0.0;
                  return Transform(
                    alignment: Alignment.centerLeft,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateY(-t.clamp(0, 1) * 1.5),
                    child: child,
                  );
                },
              ),
            );
          },
        ),
      );
    },
  );
}
