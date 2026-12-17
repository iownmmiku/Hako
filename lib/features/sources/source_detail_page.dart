import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../source/api/manga_source.dart';
import '../../source/api/source_spec.dart';
import '../../source/providers.dart';
import '../shared/error_view.dart';
import '../shared/section_header.dart';
import 'source_install.dart';
import '../updates/app_updates.dart';

/// 源详情页要用的东西：源本身、它的区块、当前设置值和账号。
typedef SourceState = ({MangaSource source, SourceSpec spec, Map<String, Object?> config, Map<String, Object?>? account});

final FutureProviderFamily<SourceState, String> sourceStateProvider = FutureProvider.family<SourceState, String>((
  ref,
  id,
) async {
  final source = await ref.watch(mangaSourceProvider(id).future);
  final spec = await source.spec();
  return (source: source, spec: spec, config: await source.config(), account: await source.account());
});

/// 单个源：简介、设置、登录、维护操作。
class SourceDetailPage extends ConsumerWidget {
  const SourceDetailPage({super.key, required this.sourceId});

  final String sourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(installedSourcesProvider).value;
    final row = rows?.where((row) => row.id == sourceId).firstOrNull;
    final manifest = row == null ? null : manifestOf(row);
    final theme = Theme.of(context);
    if (rows != null && row == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text('没有安装内容源 $sourceId')));
    }
    final state = row != null && row.enabled ? ref.watch(sourceStateProvider(sourceId)) : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(row?.name ?? sourceId),
        actions: <Widget>[
          IconButton(
            tooltip: '调试',
            onPressed: () => context.push(AppRoutes.debugger(sourceId: sourceId)),
            icon: const Icon(Icons.terminal),
          ),
        ],
      ),
      body: row == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: <Widget>[
                ListTile(
                  title: Text('${row.name}  v${row.version}'),
                  subtitle: Text(
                    <String>[
                      if (manifest?.author case final author?) '作者：$author',
                      if (manifest?.lang case final lang?) '语言：$lang',
                      if (row.isBuiltin) '内置源',
                      if (manifest?.nsfw ?? false) 'NSFW',
                    ].join(' · '),
                  ),
                ),
                if (manifest?.description case final description?)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(description, style: theme.textTheme.bodyMedium),
                  ),
                if (manifest?.website case final website?)
                  ListTile(
                    leading: const Icon(Icons.public),
                    title: const Text('网站'),
                    subtitle: Text(website),
                    onTap: () => ref.read(systemBridgeProvider).openUrl(website),
                  ),
                SwitchListTile(
                  title: const Text('启用'),
                  value: row.enabled,
                  onChanged: (value) async {
                    await ref.read(sourceManagerProvider).setEnabled(sourceId, value);
                    ref.invalidate(mangaSourceProvider(sourceId));
                  },
                ),
                if (state != null)
                  state.when(
                    loading: () => const Padding(padding: EdgeInsets.all(24), child: LoadingView()),
                    error: (error, _) => ErrorView(
                      error: error,
                      compact: true,
                      onRetry: () => ref.invalidate(mangaSourceProvider(sourceId)),
                    ),
                    data: (state) => _SourceForms(sourceId: sourceId, state: state),
                  ),
                const SectionHeader('维护'),
                ListTile(
                  leading: const Icon(Icons.refresh),
                  title: const Text('重新加载脚本'),
                  onTap: () async {
                    await ref.read(sourceManagerProvider).reload(sourceId);
                    ref.invalidate(mangaSourceProvider(sourceId));
                    if (context.mounted) showMessage(context, '已重新加载');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cookie_outlined),
                  title: const Text('清除 Cookie'),
                  onTap: () async {
                    await ref.read(appHttpProvider).clearCookies(sourceId);
                    if (context.mounted) showMessage(context, '已清除');
                  },
                ),
                FutureBuilder<String?>(
                  future: ref.read(sourceManagerProvider).previousVersion(sourceId),
                  builder: (context, snapshot) {
                    final version = snapshot.data;
                    if (version == null) return const SizedBox.shrink();
                    return ListTile(
                      leading: const Icon(Icons.restore),
                      title: Text('回退到 v$version'),
                      subtitle: const Text('保留源设置、登录信息和书架'),
                      onTap: () async {
                        if (!await confirm(context, title: '回退到 v$version？', action: '回退') || !context.mounted) return;
                        final updates = ref.read(updateHintsProvider.notifier);
                        try {
                          await ref.read(sourceManagerProvider).rollback(sourceId, version);
                          await updates.installedChanged(sourceId);
                          if (context.mounted) showMessage(context, '已回退到 v$version');
                        } catch (error) {
                          if (context.mounted) await showErrorDialog(context, '回退失败', describeError(error));
                        }
                      },
                    );
                  },
                ),
                if (!row.isBuiltin)
                  ListTile(
                    leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                    title: Text('卸载', style: TextStyle(color: theme.colorScheme.error)),
                    onTap: () async {
                      final ok = await confirm(
                        context,
                        title: '卸载 ${row.name}？',
                        message: '源的设置和登录信息会一起删除，书架里来自它的漫画保留。',
                        action: '卸载',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      final updates = ref.read(updateHintsProvider.notifier);
                      await ref.read(sourceManagerProvider).uninstall(sourceId);
                      await updates.installedChanged(sourceId);
                      if (context.mounted) context.pop();
                    },
                  ),
              ],
            ),
    );
  }
}

class _SourceForms extends ConsumerWidget {
  const _SourceForms({required this.sourceId, required this.state});

  final String sourceId;
  final SourceState state;

  Future<void> _save(WidgetRef ref, String key, Object? value) async {
    await state.source.saveSetting(key, value);
    ref.invalidate(sourceStateProvider(sourceId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = state.spec;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (spec.canLogin) ...<Widget>[
          const SectionHeader('账号'),
          _LoginSection(sourceId: sourceId, state: state),
        ],
        if (spec.settings.isNotEmpty) ...<Widget>[
          const SectionHeader('设置'),
          for (final setting in spec.settings)
            SettingTile(
              spec: setting,
              value: state.config[setting.key],
              onChanged: (value) => _save(ref, setting.key, value),
            ),
        ],
        const SectionHeader('能力'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final label in <String>[
                if (spec.explore.isNotEmpty) '探索 ${spec.explore.length} 页',
                if (spec.canSearch) '搜索',
                if (spec.categoryOptions != null) '分类',
                if (spec.hasCategoryRanking) '排行',
                if (spec.canLoadPages) '阅读' else '仅目录',
                if (spec.canLogin) '登录',
                if (spec.canTrack) '追踪',
              ])
                Chip(label: Text(label), visualDensity: VisualDensity.compact),
            ],
          ),
        ),
      ],
    );
  }
}

/// 源设置表单里的一项：开关、单选、多选、文本。
class SettingTile extends StatelessWidget {
  const SettingTile({super.key, required this.spec, required this.value, required this.onChanged});

  final SourceSettingSpec spec;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  List<String> get _multiValue => switch (value) {
    final List<Object?> list => <String>[for (final item in list) '$item'],
    final String text when text.isNotEmpty => text.split(','),
    _ => const <String>[],
  };

  String _textOf(String choice) => spec.choices.where((c) => c.value == choice).firstOrNull?.text ?? choice;

  @override
  Widget build(BuildContext context) {
    final subtitle = spec.description;
    switch (spec.type) {
      case 'switch':
        return SwitchListTile(
          title: Text(spec.title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: value == true,
          onChanged: onChanged,
        );
      case 'select':
        return ListTile(
          title: Text(spec.title),
          subtitle: Text(<String>[_textOf('${value ?? ''}'), ?subtitle].join('\n')),
          onTap: () async {
            final picked = await showDialog<String>(
              context: context,
              builder: (context) => SimpleDialog(
                title: Text(spec.title),
                children: <Widget>[
                  for (final choice in spec.choices)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, choice.value),
                      child: Row(
                        children: <Widget>[
                          Expanded(child: Text(choice.text)),
                          if ('$value' == choice.value) const Icon(Icons.check, size: 20),
                        ],
                      ),
                    ),
                ],
              ),
            );
            if (picked != null) onChanged(picked);
          },
        );
      case 'multi-select':
        final current = _multiValue;
        return ListTile(
          title: Text(spec.title),
          subtitle: Text(<String>[current.isEmpty ? '未选择' : current.map(_textOf).join('、'), ?subtitle].join('\n')),
          onTap: () async {
            final picked = await showDialog<List<String>>(
              context: context,
              builder: (context) => _MultiSelectDialog(spec: spec, initial: current.toSet()),
            );
            if (picked != null) onChanged(picked);
          },
        );
      default:
        final text = value == null ? '' : '$value';
        return ListTile(
          title: Text(spec.title),
          subtitle: Text(<String>[text.isEmpty ? '未填写' : text, ?subtitle].join('\n')),
          onTap: () async {
            final input = await promptText(context, title: spec.title, initial: text);
            if (input != null) onChanged(input);
          },
        );
    }
  }
}

class _MultiSelectDialog extends StatefulWidget {
  const _MultiSelectDialog({required this.spec, required this.initial});

  final SourceSettingSpec spec;
  final Set<String> initial;

  @override
  State<_MultiSelectDialog> createState() => _MultiSelectDialogState();
}

class _MultiSelectDialogState extends State<_MultiSelectDialog> {
  late final Set<String> _selected = <String>{...widget.initial};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.spec.title),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final choice in widget.spec.choices)
              CheckboxListTile(
                title: Text(choice.text),
                value: _selected.contains(choice.value),
                onChanged: (checked) => setState(() {
                  checked == true ? _selected.add(choice.value) : _selected.remove(choice.value);
                }),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
          onPressed: () => Navigator.pop(context, <String>[
            for (final choice in widget.spec.choices)
              if (_selected.contains(choice.value)) choice.value,
          ]),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

class _LoginSection extends ConsumerStatefulWidget {
  const _LoginSection({required this.sourceId, required this.state});

  final String sourceId;
  final SourceState state;

  @override
  ConsumerState<_LoginSection> createState() => _LoginSectionState();
}

class _LoginSectionState extends ConsumerState<_LoginSection> {
  late final Map<String, TextEditingController> _fields = <String, TextEditingController>{
    for (final field in widget.state.spec.cookieLoginFields ?? const <String>[]) field: TextEditingController(),
  };
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      await widget.state.source.loginWithCookies(<String, String>{
        for (final entry in _fields.entries) entry.key: entry.value.text.trim(),
      });
      ref.invalidate(sourceStateProvider(widget.sourceId));
      if (mounted) showMessage(context, '登录成功');
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    await widget.state.source.logout();
    ref.invalidate(sourceStateProvider(widget.sourceId));
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.state.account;
    if (account != null) {
      final name = account['nickname'] ?? account['username'] ?? account['name'];
      return ListTile(
        leading: const Icon(Icons.verified_user_outlined),
        title: Text(name == null ? '已登录' : '已登录：$name'),
        trailing: TextButton(onPressed: _logout, child: const Text('退出登录')),
      );
    }
    final register = widget.state.spec.registerWebsite;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final entry in _fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: entry.value,
                obscureText: _isSecret(entry.key),
                keyboardType: switch (entry.key.toLowerCase()) {
                  'server' => TextInputType.url,
                  'email' => TextInputType.emailAddress,
                  _ => null,
                },
                decoration: InputDecoration(labelText: _fieldLabel(entry.key), border: const OutlineInputBorder()),
              ),
            ),
          Row(
            children: <Widget>[
              if (register != null)
                TextButton(
                  onPressed: () => ref.read(systemBridgeProvider).openUrl(register),
                  child: const Text('获取 / 注册'),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _busy ? null : _login,
                child: _busy
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('登录'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static bool _isSecret(String key) {
    final lower = key.toLowerCase();
    return lower.contains('password') || lower == 'apikey';
  }

  static String _fieldLabel(String key) => switch (key.toLowerCase()) {
    'token' => 'Access Token',
    'cookie' || 'cookies' => 'Cookie',
    'server' => '服务器地址',
    'username' => '用户名',
    'email' => '邮箱',
    'password' => '密码',
    'apikey' => 'API Key（服务器没设可留空）',
    _ => key,
  };
}
