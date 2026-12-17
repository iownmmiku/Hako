import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../../source/loader/manifest.dart';
import '../../source/loader/source_repository.dart';
import '../../source/providers.dart';
import '../shared/empty_state.dart';
import '../shared/error_view.dart';
import '../updates/app_updates.dart';
import 'source_install.dart';

/// 源仓库：填一个 index.json 地址，列出里面的源包，可以安装或更新。没填过地址时打开官方源仓库。
class SourceRepoPage extends ConsumerStatefulWidget {
  const SourceRepoPage({super.key});

  /// 仓库地址存在应用自己的键值里。
  static const String kvOwner = '_app';
  static const String kvKey = 'repoUrl';

  @override
  ConsumerState<SourceRepoPage> createState() => _SourceRepoPageState();
}

class _SourceRepoPageState extends ConsumerState<SourceRepoPage> {
  final TextEditingController _url = TextEditingController();
  List<RepoEntry>? _entries;
  Object? _error;
  bool _loading = false;
  int _generation = 0;
  final Set<String> _installing = <String>{};

  @override
  void initState() {
    super.initState();
    ref.read(sourceKvDaoProvider).read(SourceRepoPage.kvOwner, SourceRepoPage.kvKey).then((saved) {
      if (!mounted || _generation != 0) return;
      _url.text = saved == null || saved.trim().isEmpty ? officialRepoUrls.first : saved;
      _load();
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final url = _url.text.trim();
    final token = ++_generation;
    bool active() => mounted && token == _generation;
    if (url.isEmpty) return;
    setState(() {
      _entries = null;
      _loading = true;
      _error = null;
    });
    try {
      final entries = await ref.read(sourceRepositoryProvider).fetchIndex(url);
      if (!active()) return;
      await ref.read(updateHintsProvider.notifier).selectRepository(url, entries, active);
      if (active()) setState(() => _entries = entries);
    } catch (error) {
      if (active()) setState(() => _error = error);
    } finally {
      if (active()) setState(() => _loading = false);
    }
  }

  Future<void> _install(RepoEntry entry, bool updateOnly) async {
    final token = _generation;
    final url = _url.text.trim();
    bool active() => mounted && token == _generation;
    setState(() => _installing.add(entry.id));
    try {
      final bytes = await ref.read(sourceRepositoryProvider).download(entry);
      if (!mounted || !active()) return;
      final dao = ref.read(sourceKvDaoProvider);
      await installSourcePackage(
        context,
        ref,
        bytes,
        expected: entry,
        updateOnly: updateOnly,
        stillCurrent: () async => await dao.read(SourceRepoPage.kvOwner, SourceRepoPage.kvKey) == url && active(),
      );
    } on ManifestException catch (error) {
      if (mounted) await showErrorDialog(context, '安装失败', error.message);
    } catch (error) {
      if (mounted && active()) await showErrorDialog(context, '下载失败', describeError(error));
    } finally {
      if (mounted) setState(() => _installing.remove(entry.id));
    }
  }

  void _useOfficial() {
    _url.text = officialRepoUrls.first;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final official = isOfficialRepo(_url.text);
    final installed = <String, String>{
      for (final row in ref.watch(installedSourcesProvider).value ?? const []) row.id: row.version,
    };
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(title: const Text('源仓库')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {
                _generation++;
                _entries = null;
                _error = null;
                _loading = false;
              }),
              decoration: InputDecoration(
                labelText: '仓库索引地址（index.json）',
                helperText: official ? '官方源仓库：GitHub 上的源包，经 jsDelivr 读取，连不上时自动换节点' : null,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.download)),
              ),
              onSubmitted: (_) => _load(),
            ),
          ),
          if (!official)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton(onPressed: _loading ? null : _useOfficial, child: const Text('改回官方仓库')),
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _error != null
                ? ErrorView(error: _error!, onRetry: _load)
                : entries == null
                ? const EmptyState(
                    icon: Icons.storefront_outlined,
                    title: '填写源仓库地址',
                    message: '仓库是一个 index.json，列出源包的地址和 sha256。安装前会校验文件完整性。',
                  )
                : entries.isEmpty
                ? const EmptyState(icon: Icons.inbox_outlined, title: '仓库里没有源')
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final current = installed[entry.id];
                      final upgradable = current != null &&
                          Version.tryParse(current) != null &&
                          Version.parse(entry.version) > Version.parse(current);
                      final supported = entry.supportsApp(appVersion);
                      return ListTile(
                        title: Text(entry.name),
                        subtitle: Text(
                          <String>[
                            'v${entry.version}',
                            if (current != null) '已装 v$current',
                            ?entry.lang,
                            if (entry.nsfw) 'NSFW',
                            if (!supported) '需要应用 ${entry.minAppVersion}',
                            if (entry.description case final description?) '\n$description',
                          ].join(' · '),
                        ),
                        isThreeLine: entry.description != null,
                        trailing: _installing.contains(entry.id)
                            ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
                            : FilledButton.tonal(
                                onPressed: !supported || (current != null && !upgradable)
                                    ? null
                                    : () => _install(entry, current != null),
                                child: Text(
                                  current == null
                                      ? '安装'
                                      : upgradable
                                      ? '更新'
                                      : '已是最新',
                                ),
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
