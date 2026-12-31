import 'package:PiliPlus/common/a11y/reply_return_focus.dart';
import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show voiceOverReplyCacheExtent;
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:PiliPlus/common/a11y/composer_dock.dart';
import 'package:PiliPlus/common/a11y/reply_semantics.dart';
import 'package:PiliPlus/pages/common/a11y/reply_pagination.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/common/skeleton/video_reply.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/simple_colored_box.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/pages/video/reply_reply/controller.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/widget_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyPanel extends CommonSlidePage {
  const VideoReplyReplyPanel({
    super.key,
    super.enableSlide,
    this.id,
    required this.oid,
    required this.rpid,
    this.dialog,
    this.restoreFocus,
    this.initialRequest,
    this.firstFloor,
    required this.isVideoDetail,
    required this.replyType,
    this.isNested = false,
    this.upMid,
    this.videoController,
  });
  final int? id;
  final int oid;
  final int rpid;
  final int? dialog;
  final VoidCallback? restoreFocus;
  final Future<LoadingState>? initialRequest;

  static Future<LoadingState>? beginThread(
    BuildContext context, ReplyInfo root, int type, int? target,
  ) => target == null && useIosReplyReading(context)
      ? VideoReplyReplyController.startThread(root, type)
      : null;
  final ReplyInfo? firstFloor;
  final bool isVideoDetail;
  final int replyType;
  final bool isNested;
  final Int64? upMid;
  final VideoDetailController? videoController;

  static Future<void>? toReply({
    required int oid,
    required int rootId,
    int? rpId,
    required int type,
    Uri? uri,
  }) {
    return Get.to(
      arguments: {
        'oid': oid,
        'rpid': rootId,
        'id': ?rpId,
        'type': type,
        'enterUri': ?uri?.toString(), // save panel
      },
      () => SimpleScaffold(
        appBar: AppBar(
          title: const Text('评论详情'),
          actions: [
            IconButton(
              tooltip: '前往',
              onPressed: uri == null
                  ? null
                  : () => PiliScheme.routePush(uri, businessId: type),
              icon: const Icon(Icons.open_in_browser),
            ),
          ],
        ),
        body: ViewSafeArea(
          child: VideoReplyReplyPanel(
            enableSlide: false,
            oid: oid,
            rpid: rootId,
            isVideoDetail: false,
            replyType: type,
            firstFloor: null,
            id: rpId,
          ),
        ).constraintWidth(),
      ),
    );
  }

  @override
  State<VideoReplyReplyPanel> createState() => _VideoReplyReplyPanelState();
}

class _VideoReplyReplyPanelState extends State<VideoReplyReplyPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  late VideoReplyReplyController _controller;
  late final _tag = Utils.makeHeroTag('${widget.rpid}${widget.dialog}');

  late final bool isDialogue = widget.dialog != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller
      ..didChangeDependencies(context)
      ..nestedController = null;
  }

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      VideoReplyReplyController(
        initialRequest: widget.initialRequest,
        hasRoot: widget.firstFloor != null,
        id: widget.id,
        oid: widget.oid,
        rpid: widget.rpid,
        dialog: widget.dialog,
        replyType: widget.replyType,
      ),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    widget.restoreFocus?.call();
    Get.delete<VideoReplyReplyController>(tag: _tag);
    super.dispose();
  }

  bool _initialFocusScheduled = false;

  Future<void> _nextFrame() {
    final binding = WidgetsBinding.instance;
    binding.scheduleFrame();
    return binding.endOfFrame;
  }

  Future<void> _focusFirstReply(BuildContext row) async {
    if (!row.mounted) return;
    final route = ModalRoute.of(row);
    // Wait for the incoming route to expose its semantics to VoiceOver.
    while (row.mounted &&
        route?.isCurrent == true &&
        route?.animation?.status == AnimationStatus.forward) {
      await _nextFrame();
    }
    if (!row.mounted ||
        route?.isCurrent != true ||
        !SemanticsBinding.instance.semanticsEnabled ||
        !useIosReplyReading(row)) {
      return;
    }
    final target = row.findRenderObject();
    if (target == null || !target.attached) return;
    // A long root comment can put the first reply below the viewport.
    final position = Scrollable.of(row).position;
    final before = position.pixels;
    await position.ensureVisible(
      target,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    // The post-frame callback already has a committed semantics tree.
    // Only a scroll to reveal a long root needs another layout pass.
    if (row.mounted && position.hasPixels && position.pixels != before) {
      await _nextFrame();
    }
    if (row.mounted &&
        target.attached &&
        route?.isCurrent == true &&
        SemanticsBinding.instance.semanticsEnabled) {
      target.sendSemanticsEvent(const FocusSemanticEvent());
    }
  }

  Widget _firstReply(BuildContext context, Widget child) {
    if (widget.id != null || isDialogue || !useIosReplyReading(context)) {
      return child;
    }
    return Builder(
      builder: (row) {
        if (!_initialFocusScheduled) {
          _initialFocusScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            await _focusFirstReply(row);
          });
        }
        return child;
      },
    );
  }

  static final _replyPrefix = RegExp(
    r'^\s*(回复|回覆|回復)\s*@\s*(?=[^\s@:：][^@\r\n:：]*[:：])',
  );

  // Only replies to another child have an automatic addressee.
  String? _spokenReplyLabel(ReplyInfo item) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS ||
        item.parent == item.root || item.parent.toInt() == 0) {
      return null;
    }
    final message = item.content.message;
    final prefix = _replyPrefix.firstMatch(message);
    if (prefix == null) return null;
    final spoken = message.replaceRange(prefix.start, prefix.end, prefix.group(1)!);
    return _a11yLabel(item, message: spoken);
  }

  String _a11yLabel(ReplyInfo item, {String? message}) {
    final hasPic = item.content.pictures.isNotEmpty;
    return '${item.member.name} 說：${message ?? item.content.message}'
        '${hasPic ? '，[圖片]' : ''}'
        '${item.like > 0 ? '，${item.like} 個讚' : ''}'
        '${item.count > 0 ? '，共 ${item.count} 條回覆' : ''}';
  }

  @override
  Widget buildPage(ThemeData theme) {
    Widget child() => enableSlide ? slideList(theme) : buildList(theme);
    return SimpleColoredBox(
      color: theme.canvasColor,
      child: MiniScaffold(
        body: ScaffoldLayout(
          bottomBar: useVoiceOverComposerDock(context)
              ? VoiceOverComposerDock(onPressed: _replyToThread, reply: true)
              : null,
          body: Stack(
          children: [
            widget.isVideoDetail
                ? Column(
                    children: [
                      Container(
                        height: 45,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              width: 1,
                              color: theme.dividerColor.withValues(alpha: 0.1),
                            ),
                          ),
                        ),
                        padding: const EdgeInsets.only(left: 12, right: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(isDialogue ? '对话列表' : '评论详情'),
                            IconButton(
                              tooltip: '关闭',
                              icon: const Icon(Icons.close, size: 20),
                              onPressed: Get.back,
                            ),
                          ],
                        ),
                      ),
                      Expanded(child: child()),
                    ],
                  )
                : child(),
            if (!useVoiceOverComposerDock(context) &&
                !MediaQuery.accessibleNavigationOf(context))
              Positioned(
                right: 16,
                bottom: 16 + MediaQuery.paddingOf(context).bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Semantics(
                      excludeSemantics: true,
                      identifier: 'a11y-touch-only|publish-reply',
                      sortKey: const OrdinalSortKey(0.5),
                      button: true,
                      label: '發表回覆',
                      onTap: _replyToThread,
                      child: FloatingActionButton(
                        heroTag: 'replyReplyFab',
                        onPressed: _replyToThread,
                        tooltip: '发表回复',
                        child: const Icon(Icons.reply),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          ),
        ),
      ),
    );
  }

  ReplyInfo? get firstFloor =>
      widget.firstFloor ?? _controller.firstFloor.value;

  void _replyToThread() {
    final root = firstFloor;
    if (root == null) {
      SmartDialog.showToast('請先等待評論載入');
      return;
    }
    feedBack();
    // Replying to the root keeps this as a thread-level reply. ReplyPage only
    // adds an @mention when replyItem.root != 0, so this composer is generic
    // and does not target a specific nested commenter.
    _controller.onReply(root, index: -1);
  }

  // A reply thread must own its viewport. Reusing the parent video's
  // nested scroll position makes VoiceOver focus move independently from what
  // is actually visible on screen.
  ScrollController get scrollController => _controller.scrollController;

  @override
  Widget buildList(ThemeData theme) {
    return refreshIndicator(
      onRefresh: _controller.onRefresh,
      onA11yRefresh: _controller.onVoiceOverRefresh,
      onA11yLoadMore: _controller.onA11yReplyLoadMore,
      isClampingScrollPhysics: widget.isNested,
      child: ReplyPagedScroll(
        controller: _controller,
        child: CustomScrollView(
          key: PageStorageKey('reply-thread-${widget.rpid}-${widget.dialog ?? 0}'),
          cacheExtent: MediaQuery.accessibleNavigationOf(context)
              ? voiceOverReplyCacheExtent(context)
              : 3000,
          controller: scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (!isDialogue) ...[
              if ((widget.firstFloor ?? _controller.firstFloor.value)
                  case final firstFloor?)
                _header(theme, firstFloor)
              else
                Obx(() {
                  final firstFloor = _controller.firstFloor.value;
                  if (firstFloor == null) {
                    return const SliverToBoxAdapter();
                  }
                  return _header(theme, firstFloor);
                }),
              _sortWidget(theme.colorScheme),
            ],
            Obx(
              () => _buildBody(theme.colorScheme, _controller.loadingState.value),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, ReplyInfo firstFloor) {
    final child = ReplyItemGrpc(
      replyItem: firstFloor,
      replyLevel: 2,
      needDivider: false,
      onReply: (replyItem) => _controller.onReply(replyItem, index: -1),
      upMid: widget.upMid ?? _controller.upMid,
      onCheckReply: (item) =>
          _controller.onCheckReply(item, isManual: true),
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ReplyA11ySemantics(
            onMore: child.showMoreMenu,
            videoController: widget.videoController,
            replyItem: firstFloor,
            sortKey: const OrdinalSortKey(0),
            label: _a11yLabel(firstFloor),
            onTap: () => _controller.onReply(firstFloor, index: -1),
            onTapHint: '點兩下回覆這條評論',
            child: child,
          ),
        ),
        SliverToBoxAdapter(
          child: Divider(
            height: 20,
            color: theme.dividerColor.withValues(alpha: 0.1),
            thickness: 6,
          ),
        ),
      ],
    );
  }

  Widget _sortWidget(ColorScheme colorScheme) {
    final header = Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: const OrdinalSortKey(1),
      child: Padding(
        padding: const .fromLTRB(12, 2.5, 6, 2.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Obx(
              () {
                final count = _controller.count.value;
                return count != -1
                    ? Text(
                        '相关回复共${NumUtils.numFormat(count)}条',
                        style: const TextStyle(fontSize: 13),
                      )
                    : const SizedBox.shrink();
              },
            ),
            TextButton.icon(
              style: Style.buttonStyle,
              onPressed: _controller.queryBySort,
              icon: Icon(Icons.sort, size: 16, color: colorScheme.secondary),
              label: Obx(
                () => Text(
                  _controller.sortType.value.label,
                  style: TextStyle(fontSize: 13, color: colorScheme.secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // A pinned row remains a visible VoiceOver candidate on every page.
    // Keep its natural position in the thread when navigating with VoiceOver,
    // so reverse swipes reach preceding replies instead of the pinned controls.
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        MediaQuery.accessibleNavigationOf(context)) {
      return SliverToBoxAdapter(child: header);
    }
    return SliverPinnedHeader(
      backgroundColor: colorScheme.surface,
      child: header,
    );
  }

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<ReplyInfo>?> loadingState,
  ) {
    final jumpIndex = _controller.index.value;
    return switch (loadingState) {
      Loading() when useIosReplyReading(context) => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('正在載入回覆'),
        ),
      ),
      Loading() => const SliverPrototypeExtentList(
        prototypeItem: VideoReplySkeleton(),
        delegate: SliverSingleChildDelegate(
          count: 8,
          child: VideoReplySkeleton(),
        ),
      ),
      Success(:final response!) =>
        MediaQuery.accessibleNavigationOf(context)
            ? ReplyReadingSliver(
                controller: _controller,
                itemBuilder: (context, index) {
                  if (index == response.length) {
                    return _threadFooter(colorScheme);
                  }
                  final item = response[index];
                  final reply = _replyItem(context, item, index);
                  final child = ReplyA11ySemantics(
                    onMore: reply.showMoreMenu,
                    videoController: widget.videoController,
                    replyItem: item,
                    sortKey: OrdinalSortKey(index + 2.0),
                    onAccessibilityFocus: () {
                      if (useIosReplyReading(context)) {
                        _controller.bufferRepliesForReading(index, () => context.mounted &&
                            ModalRoute.of(context)?.isCurrent != false && useIosReplyReading(context));
                      } else if (index >= response.length - 5) {
                        _controller.retryLoadMore();
                      }
                    },
                    label: _a11yLabel(item),
                    spokenLabel: _spokenReplyLabel(item),
                    onTap: () => _controller.onReply(item, index: index),
                    onTapHint: '點兩下回覆這條評論',
                    child: reply,
                  );
                  if (jumpIndex == index) {
                    return KeyedSubtree(
                      key: ValueKey('reply-${item.id}'),
                      child: _controller.colorAnimWrapper(colorScheme, child),
                    );
                  }
                  return KeyedSubtree(
                    key: ValueKey('reply-${item.id}'),
                    child: index == 0 ? _firstReply(context, child) : child,
                  );
                },
                itemCount: response.length + 1,
              )
            : SuperSliverList.builder(
                listController: _controller.listController,
                itemBuilder: (context, index) {
                  if (index == response.length) {
                    return _threadFooter(colorScheme);
                  }
                  final item = response[index];
                  final reply = _replyItem(context, item, index);
                  final child = ReplyA11ySemantics(
                    onMore: reply.showMoreMenu,
                    videoController: widget.videoController,
                    replyItem: item,
                    sortKey: OrdinalSortKey(index + 2.0),
                    label: _a11yLabel(item),
                    spokenLabel: _spokenReplyLabel(item),
                    onTap: () => _controller.onReply(item, index: index),
                    onTapHint: '點兩下回覆這條評論',
                    child: reply,
                  );
                  if (jumpIndex == index) {
                    return KeyedSubtree(
                      key: ValueKey('reply-${item.id}'),
                      child: _controller.colorAnimWrapper(colorScheme, child),
                    );
                  }
                  return KeyedSubtree(
                    key: ValueKey('reply-${item.id}'),
                    child: child,
                  );
                },
                itemCount: response.length + 1,
              ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _threadFooter(ColorScheme colorScheme) {
    if (!useIosReplyReading(context)) _controller.onLoadMore();
    final isEnd = _controller.isEnd;
    return Semantics(
      key: const ValueKey('reply-pagination-status'),
      container: true,
      explicitChildNodes: true,
      sortKey: const OrdinalSortKey(double.maxFinite),
      child: Container(
        constraints: const BoxConstraints(minHeight: 125),
        alignment: Alignment.center,
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          20 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReplyPaginationStatus(controller: _controller),
            if (isEnd && !isDialogue && !useVoiceOverComposerDock(context)) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _replyToThread,
                icon: const Icon(Icons.reply),
                label: const Text('發表回覆'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  ReplyItemGrpc _replyItem(BuildContext context, ReplyInfo replyItem, int index) {
    return ReplyItemGrpc(
      key: ValueKey(replyItem.id),
      replyItem: replyItem,
      replyLevel: isDialogue ? 3 : 2,
      onReply: (replyItem) => _controller.onReply(replyItem, index: index),
      onDelete: (item, subIndex) => _controller.onRemove(index, item, null),
      upMid: _controller.upMid,
      showDialogue: () {
        final restore = captureReplyFocus(context, replyItem.oid, replyItem.id);
        MiniScaffold.of(context).showBottomSheet(
          constraints: BoxConstraints(
            minHeight: MediaQuery.sizeOf(context).height,
            maxHeight: MediaQuery.sizeOf(context).height,
          ),
          (context) => VideoReplyReplyPanel(
            restoreFocus: restore,
            videoController: widget.videoController,
            oid: replyItem.oid.toInt(),
            rpid: replyItem.root.toInt(),
            dialog: replyItem.dialog.toInt(),
            replyType: widget.replyType,
            isVideoDetail: true,
            isNested: widget.isNested,
          ),
        );
      },
      jumpToDialogue: () {
        if (!_controller.setIndexById(replyItem.parent)) {
          SmartDialog.showToast('评论可能已被删除');
        }
      },
      onCheckReply: _controller.onCheckReply,
    );
  }
}
