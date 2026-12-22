import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/storage/settings.dart';
import '../library/library_providers.dart';
import '../shared/desktop_input.dart';
import 'reader_page.dart';

/// 阅读设置的文字说明。
String readingModeLabel(ReadingMode mode) => switch (mode) {
  ReadingMode.leftToRight => '从左到右翻页',
  ReadingMode.rightToLeft => '从右到左翻页（日漫）',
  ReadingMode.vertical => '上下翻页',
  ReadingMode.webtoon => '连续竖向（条漫）',
  ReadingMode.continuousLeftToRight => '连续横向，从左到右',
  ReadingMode.continuousRightToLeft => '连续横向，从右到左',
};

String orientationLabel(ReaderOrientation orientation) => switch (orientation) {
  ReaderOrientation.free => '跟随系统',
  ReaderOrientation.portrait => '竖屏',
  ReaderOrientation.landscape => '横屏',
};

String webtoonWidthLabel(int width) => width <= 0 ? '不限' : '$width';

const int _webtoonUnlimited = 1700;

String scaleLabel(ReaderScaleType type) => switch (type) {
  ReaderScaleType.fitScreen => '适应屏幕',
  ReaderScaleType.fitWidth => '适应宽度',
  ReaderScaleType.original => '原始大小',
};

String tapLayoutLabel(TapZoneLayout layout) => switch (layout) {
  TapZoneLayout.lShape => 'L 形',
  TapZoneLayout.edge => '边缘',
  TapZoneLayout.leftRight => '左右',
};

String transitionLabel(PageTransition transition) => switch (transition) {
  PageTransition.none => '无',
  PageTransition.fade => '淡入',
  PageTransition.slide => '滑动',
};

/// 阅读器里的设置面板：阅读模式 / 通用 / 滤镜三页。[comicKey] 给了就能设“本作专用”。
Future<void> showReaderSettings(BuildContext context, {String? comicKey}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(heightFactor: 0.6, child: ReaderSettingsPanel(comicKey: comicKey)),
  );
}

class ReaderSettingsPanel extends ConsumerWidget {
  const ReaderSettingsPanel({super.key, this.comicKey});

  final String? comicKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: <Widget>[
          const TabBar(tabs: <Widget>[Tab(text: '阅读模式'), Tab(text: '通用'), Tab(text: '滤镜')]),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                ReaderModeSettings(comicKey: comicKey),
                const ReaderGeneralSettings(),
                const ReaderFilterSettings(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 一行“标题 + 一组选项”。
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({super.key, required this.title, required this.values, required this.selected, required this.label, required this.onSelected});

  final String title;
  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final value in values)
                ChoiceChip(label: Text(label(value)), selected: value == selected, onSelected: (_) => onSelected(value)),
            ],
          ),
        ],
      ),
    );
  }
}

class ReaderModeSettings extends ConsumerStatefulWidget {
  const ReaderModeSettings({super.key, this.comicKey});

  final String? comicKey;

  @override
  ConsumerState<ReaderModeSettings> createState() => _ReaderModeSettingsState();
}

class _ReaderModeSettingsState extends ConsumerState<ReaderModeSettings> {
  bool? _perComic;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final key = widget.comicKey;
    final comic = key == null ? null : ref.watch(libraryComicProvider(key)).value;
    final perComic = _perComic ??= comic != null && (comic.readingMode != null || comic.orientation != null);
    final mode = perComic ? effectiveMode(comic, settings) : settings.readingMode;
    final orientation = perComic ? effectiveOrientation(comic, settings) : settings.readerOrientation;
    final update = ref.read(settingsProvider.notifier).update;

    Future<void> setComic({ReadingMode? newMode, ReaderOrientation? newOrientation}) {
      return ref.read(libraryDaoProvider).setReaderPrefs(
        key!,
        readingMode: (newMode ?? mode).name,
        orientation: (newOrientation ?? orientation).name,
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (comic != null)
          SwitchListTile(
            title: const Text('仅对本作生效'),
            subtitle: const Text('阅读模式和屏幕方向单独记住，不影响其他漫画'),
            value: perComic,
            onChanged: (value) async {
              setState(() => _perComic = value);
              if (value) {
                await setComic();
              } else {
                await ref.read(libraryDaoProvider).setReaderPrefs(key!, readingMode: null, orientation: null);
              }
            },
          ),
        ChoiceRow<ReadingMode>(
          title: '阅读模式',
          values: ReadingMode.values,
          selected: mode,
          label: readingModeLabel,
          onSelected: (value) => perComic ? setComic(newMode: value) : update((s) => s.copyWith(readingMode: value)),
        ),
        ChoiceRow<ReaderOrientation>(
          title: '屏幕方向',
          values: ReaderOrientation.values,
          selected: orientation,
          label: orientationLabel,
          onSelected: (value) =>
              perComic ? setComic(newOrientation: value) : update((s) => s.copyWith(readerOrientation: value)),
        ),
        ChoiceRow<ReaderScaleType>(
          title: '缩放方式（翻页模式）',
          values: ReaderScaleType.values,
          selected: settings.readerScaleType,
          label: scaleLabel,
          onSelected: (value) => update((s) => s.copyWith(readerScaleType: value)),
        ),
        SwitchListTile(
          title: const Text('裁剪白边（翻页模式）'),
          value: settings.cropBordersPaged,
          onChanged: (value) => update((s) => s.copyWith(cropBordersPaged: value)),
        ),
        SwitchListTile(
          title: const Text('裁剪白边（连续模式）'),
          value: settings.cropBordersWebtoon,
          onChanged: (value) => update((s) => s.copyWith(cropBordersWebtoon: value)),
        ),
        ListTile(
          title: Text('条漫左右留白 ${settings.webtoonSidePadding}%'),
          subtitle: Slider(
            value: settings.webtoonSidePadding.toDouble().clamp(0, 25),
            max: 25,
            divisions: 5,
            label: '${settings.webtoonSidePadding}%',
            onChanged: (value) => update((s) => s.copyWith(webtoonSidePadding: value.round())),
          ),
        ),
        if (isDesktop)
          ListTile(
            title: Text('条漫最大宽度 ${webtoonWidthLabel(settings.webtoonMaxWidth)}'),
            subtitle: Slider(
              // 最右一格表示不限，存成 0。
              value: (settings.webtoonMaxWidth <= 0 ? _webtoonUnlimited : settings.webtoonMaxWidth)
                  .clamp(500, _webtoonUnlimited)
                  .toDouble(),
              min: 500,
              max: _webtoonUnlimited.toDouble(),
              divisions: (_webtoonUnlimited - 500) ~/ 100,
              label: webtoonWidthLabel(settings.webtoonMaxWidth),
              onChanged: (value) => update(
                (s) => s.copyWith(webtoonMaxWidth: value.round() >= _webtoonUnlimited ? 0 : value.round()),
              ),
            ),
          ),
      ],
    );
  }
}

/// 阅读器的通用设置（阅读器面板和“设置 → 阅读器”共用）。
class ReaderGeneralSettings extends ConsumerWidget {
  const ReaderGeneralSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        ChoiceRow<TapZoneLayout>(
          title: '点击翻页区域',
          values: TapZoneLayout.values,
          selected: settings.tapZoneLayout,
          label: tapLayoutLabel,
          onSelected: (value) => update((s) => s.copyWith(tapZoneLayout: value)),
        ),
        SwitchListTile(
          title: const Text('反转点击区域'),
          value: settings.invertTapping,
          onChanged: (value) => update((s) => s.copyWith(invertTapping: value)),
        ),
        ChoiceRow<PageTransition>(
          title: '翻页动画',
          values: PageTransition.values,
          selected: settings.pageTransition,
          label: transitionLabel,
          onSelected: (value) => update((s) => s.copyWith(pageTransition: value)),
        ),
        SwitchListTile(
          title: const Text('显示页码'),
          value: settings.showPageNumber,
          onChanged: (value) => update((s) => s.copyWith(showPageNumber: value)),
        ),
        SwitchListTile(
          title: const Text('保持屏幕常亮'),
          value: settings.keepScreenOn,
          onChanged: (value) => update((s) => s.copyWith(keepScreenOn: value)),
        ),
        SwitchListTile(
          title: const Text('音量键翻页'),
          value: settings.volumeKeyPaging,
          onChanged: (value) => update((s) => s.copyWith(volumeKeyPaging: value)),
        ),
        SwitchListTile(
          title: const Text('读完一话时确认'),
          subtitle: const Text('关闭后翻过最后一页直接进入下一话'),
          value: settings.confirmAtChapterEnd,
          onChanged: (value) => update((s) => s.copyWith(confirmAtChapterEnd: value)),
        ),
        SwitchListTile(
          title: const Text('跳过已读章节'),
          value: settings.skipReadChapters,
          onChanged: (value) => update((s) => s.copyWith(skipReadChapters: value)),
        ),
        ListTile(
          title: Text('预加载 ${settings.preloadPages} 页'),
          subtitle: Slider(
            value: settings.preloadPages.toDouble().clamp(0, 10),
            max: 10,
            divisions: 10,
            label: '${settings.preloadPages}',
            onChanged: (value) => update((s) => s.copyWith(preloadPages: value.round())),
          ),
        ),
      ],
    );
  }
}

/// 滤镜：亮度、对比度、饱和度、灰度、反色。
class ReaderFilterSettings extends ConsumerWidget {
  const ReaderFilterSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    Widget slider(String title, double value, double min, double max, AppSettings Function(AppSettings s, double v) apply) {
      return ListTile(
        title: Text('$title ${(value * 100).round()}%'),
        subtitle: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: (v) => update((s) => apply(s, (v * 20).round() / 20)),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        slider('亮度', settings.readerBrightness, 0.2, 1.5, (s, v) => s.copyWith(readerBrightness: v)),
        slider('对比度', settings.readerContrast, 0.5, 1.5, (s, v) => s.copyWith(readerContrast: v)),
        slider('饱和度', settings.readerSaturation, 0, 2, (s, v) => s.copyWith(readerSaturation: v)),
        SwitchListTile(
          title: const Text('灰度'),
          value: settings.readerGrayscale,
          onChanged: (value) => update((s) => s.copyWith(readerGrayscale: value)),
        ),
        SwitchListTile(
          title: const Text('夜间反色'),
          value: settings.readerInvertColors,
          onChanged: (value) => update((s) => s.copyWith(readerInvertColors: value)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: TextButton(
              onPressed: () => update(
                (s) => s.copyWith(
                  readerBrightness: 1,
                  readerContrast: 1,
                  readerSaturation: 1,
                  readerGrayscale: false,
                  readerInvertColors: false,
                ),
              ),
              child: const Text('恢复默认'),
            ),
          ),
        ),
      ],
    );
  }
}
