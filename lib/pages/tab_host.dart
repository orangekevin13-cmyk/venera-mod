import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/utils/translations.dart';

import 'main_page.dart';

/// 每个标签页对应一个独立的 [MainPage] 实例，拥有自己的
/// Navigator 栈与导航栏选中项。
class MainTab {
  MainTab();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  final NaviObserver observer = NaviObserver();

  int pageIndex = 0;

  bool built = false;

  int get stackDepth => observer.routes.length;
}

const _kPaneLabels = ['Home', 'Favorites', 'Explore', 'Categories'];

const _kPaneIcons = [
  Icons.home_outlined,
  Icons.local_activity_outlined,
  Icons.explore_outlined,
  Icons.category_outlined,
];

const _kPaneActiveIcons = [
  Icons.home,
  Icons.local_activity,
  Icons.explore,
  Icons.category,
];

const _kMaxTabs = 16;

const _kTabBarHeight = 36.0;

/// 桌面端多标签容器。移动端直接回落到单页 [MainPage]。
class TabHost extends StatefulWidget {
  const TabHost({super.key});

  @override
  State<TabHost> createState() => _TabHostState();
}

class _TabHostState extends State<TabHost> {
  final List<MainTab> _tabs = [];

  int _active = 0;

  @override
  void initState() {
    super.initState();
    if (!App.isDesktop) {
      return;
    }
    final count = App.initialTabCount.clamp(1, _kMaxTabs);
    for (var i = 0; i < count; i++) {
      _tabs.add(MainTab()..built = true);
    }
    _syncNavigator();
  }

  void _syncNavigator() {
    if (_tabs.isEmpty) {
      return;
    }
    App.mainNavigatorKey = _tabs[_active].navigatorKey;
  }

  void _activate(int index) {
    if (index < 0 || index >= _tabs.length || index == _active) {
      return;
    }
    setState(() {
      _active = index;
      _tabs[index].built = true;
      _syncNavigator();
    });
  }

  void _newTab() {
    if (_tabs.length >= _kMaxTabs) {
      showToast(message: 'Too many tabs'.tl, context: App.rootContext);
      return;
    }
    setState(() {
      _tabs.add(MainTab()
        ..pageIndex = _tabs.isEmpty ? 0 : _tabs[_active].pageIndex
        ..built = true);
      _active = _tabs.length - 1;
      _syncNavigator();
    });
  }

  void _closeTab(int index) {
    if (_tabs.length <= 1 || index < 0 || index >= _tabs.length) {
      return;
    }
    setState(() {
      _tabs.removeAt(index);
      if (_active > index) {
        _active--;
      }
      if (_active >= _tabs.length) {
        _active = _tabs.length - 1;
      }
      _syncNavigator();
    });
  }

  void _nextTab() {
    if (_tabs.length < 2) {
      return;
    }
    _activate((_active + 1) % _tabs.length);
  }

  /// 再启动一个独立进程，得到一个真正的第二个窗口，
  /// 两个窗口可以各看一本漫画。
  Future<void> _newWindow() async {
    try {
      final exe = File(Platform.resolvedExecutable);
      await Process.start(
        Platform.resolvedExecutable,
        ['--newwin'],
        workingDirectory: exe.parent.path,
        mode: ProcessStartMode.detached,
      );
    } catch (e) {
      showToast(
        message: '${'Failed to open new window'.tl}: $e',
        context: App.rootContext,
      );
    }
  }

  String _titleOf(MainTab tab) {
    final routes = tab.observer.routes;
    if (routes.isNotEmpty) {
      final top = routes.last;
      if (top is AppPageRoute) {
        final title = top.tabTitle;
        if (title != null && title.isNotEmpty) {
          return title;
        }
      }
    }
    final index = tab.pageIndex.clamp(0, _kPaneLabels.length - 1);
    return _kPaneLabels[index].tl;
  }

  @override
  Widget build(BuildContext context) {
    if (!App.isDesktop) {
      return const MainPage();
    }
    final listenable = Listenable.merge([
      ..._tabs.map((e) => e.observer),
      App.tabTitleRevision,
    ]);
    // WindowFrame 通过 MediaQuery.padding.top 让出标题栏空间，
    // 这里先吃掉它，避免标签条绘制到标题栏上。
    final topInset = MediaQuery.of(context).padding.top;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): _newTab,
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
          _closeTab(_active);
        },
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _newTab,
        const SingleActivator(LogicalKeyboardKey.tab, control: true): _nextTab,
      },
      child: Focus(
        autofocus: true,
        child: Column(
          children: [
            SizedBox(height: topInset),
            AnimatedBuilder(
              animation: listenable,
              builder: (context, _) {
                return _buildTabBar(context);
              },
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: Stack(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Offstage(
                        offstage: i != _active,
                        child: _tabs[i].built
                            ? MainPage(
                                key: ObjectKey(_tabs[i]),
                                navigatorKey: _tabs[i].navigatorKey,
                                observer: _tabs[i].observer,
                                initialIndex: _tabs[i].pageIndex,
                                onIndexChanged: (value) {
                                  _tabs[i].pageIndex = value;
                                },
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      height: _kTabBarHeight,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              itemBuilder: (context, index) {
                final tab = _tabs[index];
                return _TabItem(
                  key: ObjectKey(tab),
                  title: _titleOf(tab),
                  icon: _kPaneIcons[
                      tab.pageIndex.clamp(0, _kPaneIcons.length - 1)],
                  activeIcon: _kPaneActiveIcons[
                      tab.pageIndex.clamp(0, _kPaneActiveIcons.length - 1)],
                  hasStackedPage: tab.stackDepth > 1,
                  selected: index == _active,
                  closable: _tabs.length > 1,
                  onTap: () => _activate(index),
                  onClose: () => _closeTab(index),
                );
              },
            ),
          ),
          Tooltip(
            message: 'New Tab'.tl,
            child: InkWell(
              onTap: _newTab,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.add, size: 18, color: colorScheme.onSurface),
              ),
            ),
          ),
          if (App.isWindows)
            Tooltip(
              message: 'New Window'.tl,
              child: InkWell(
                onTap: _newWindow,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.open_in_new,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _TabItem extends StatefulWidget {
  const _TabItem({
    required this.title,
    required this.icon,
    required this.activeIcon,
    required this.hasStackedPage,
    required this.selected,
    required this.closable,
    required this.onTap,
    required this.onClose,
    super.key,
  });

  final String title;

  final IconData icon;

  final IconData activeIcon;

  final bool hasStackedPage;

  final bool selected;

  final bool closable;

  final VoidCallback onTap;

  final VoidCallback onClose;

  @override
  State<_TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<_TabItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final selected = widget.selected;
    final background = selected
        ? colorScheme.secondaryContainer
        : (_hovering ? colorScheme.surfaceContainerHigh : Colors.transparent);
    final foreground = selected
        ? colorScheme.onSecondaryContainer
        : colorScheme.onSurfaceVariant;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTertiaryTapUp: (_) {
          if (widget.closable) {
            widget.onClose();
          }
        },
        child: Container(
          constraints: const BoxConstraints(minWidth: 96, maxWidth: 200),
          margin: const EdgeInsets.fromLTRB(4, 4, 0, 4),
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? widget.activeIcon : widget.icon,
                size: 15,
                color: foreground,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: foreground),
                ),
              ),
              if (widget.hasStackedPage)
                Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(left: 4),
                  decoration: BoxDecoration(
                    color: foreground.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 2),
              SizedBox(
                width: 20,
                height: 20,
                child: widget.closable
                    ? InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: widget.onClose,
                        child: Icon(
                          Icons.close,
                          size: 13,
                          color: foreground,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
