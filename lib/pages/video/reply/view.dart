import 'package:PiliPlus/common/a11y/reply_return_focus.dart';
import 'package:PiliPlus/common/a11y/reply_batch_cache.dart' show replyIndexLookup;
import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show voiceOverReplyCacheExtent;
import 'package:flutter/semantics.dart';
import 'package:PiliPlus/pages/video/reply_reply/view.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/a11y/composer_dock.dart';
import 'package:PiliPlus/common/a11y/reply_semantics.dart';
import 'package:PiliPlus/pages/common/a11y/reply_pagination.dart';
import 'package:PiliPlus/common/skeleton/video_reply.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/fab_mixin.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/pages/video/reply/vote/reply_vote_item.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class VideoReplyPanel extends StatefulWidget {
  const VideoReplyPanel({
    super.key,
    this.replyLevel = 1,
    required this.heroTag,
    required this.isNested,
  });

  final int replyLevel;
  final String heroTag;
  final bool isNested;

  @override
  State<VideoReplyPanel> createState() => _VideoReplyPanelState();
}

class _VideoReplyPanelState extends State<VideoReplyPanel>
    with
        AutomaticKeepAliveClientMixin,
        SingleTickerProviderStateMixin,
        BaseFabMixin,
        FabMixin {
  late ColorScheme colorScheme;
  late VideoReplyController _videoReplyController;

  String get heroTag => widget.heroTag;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _videoReplyController = Get.find<VideoReplyController>(tag: heroTag);
    if (_videoReplyController.loadingState.value is Loading) {
      _videoReplyController.queryData();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _videoReplyController.didChangeDependencies(context);
    colorScheme = ColorScheme.of(context);
    bottom = MediaQuery.viewPaddingOf(context).bottom;
  }

  late double bottom;

  String _a11yLabel(ReplyInfo item) {
    final hasPic = item.content.pictures.isNotEmpty;
    return '${item.member.name} 說：${item.content.message}'
        '${hasPic ? '，[圖片]' : ''}'
        '${item.like > 0 ? '，${item.like} 個讚' : ''}'
        '${item.count > 0 ? '，共 ${item.count} 條回覆' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    void publishComment() {
      feedBack();
      _videoReplyController.onReply(
        null,
        oid: _videoReplyController.aid,
        replyType: _videoReplyController.videoType.replyType,
      );
    }

    return fabAnimWrapper(
      child: refreshIndicator(
        onRefresh: _videoReplyController.onRefresh,
        onA11yRefresh: _videoReplyController.onVoiceOverRefresh,
        onA11yLoadMore: _videoReplyController.onA11yReplyLoadMore,
        isClampingScrollPhysics: widget.isNested,
        child: ScaffoldLayout(
          bottomBar: useVoiceOverComposerDock(context)
              ? VoiceOverComposerDock(onPressed: publishComment)
              : null,
          body: ReplyPagedScroll(
            controller: _videoReplyController,
            allowRefresh: widget.replyLevel == 1,
            child: CustomScrollView(
              controller: _videoReplyController.scrollController,
              // Read All can consume Flutter semantic nodes beyond the visible
              // viewport, but unlike ordinary swipe navigation it does not
              // reliably move the real viewport forward. Keep a bounded larger
              // cache only while accessible navigation is active so the lazy
              // sliver exposes a longer semantic window and can naturally build
              // its load-more sentinel before VoiceOver exhausts the first
              // screenful of cached nodes. Normal scrolling is unchanged.
              cacheExtent: MediaQuery.accessibleNavigationOf(context)
                  ? voiceOverReplyCacheExtent(context)
                  : null,
              physics: const AlwaysScrollableScrollPhysics(),
              key: const PageStorageKey(_VideoReplyPanelState),
              slivers: [
              ReplySortHeader(
                backgroundColor: colorScheme.surface,
                child: Padding(
                  padding: const .fromLTRB(12, 2.5, 6, 2.5),
                  child: Obx(() {
                    final sortType = _videoReplyController.sortType.value;
                    return Semantics(
                      container: true,
                      explicitChildNodes: true,
                      sortKey: const OrdinalSortKey(1),
                      child: Row(
                      mainAxisAlignment: .spaceBetween,
                      children: [
                        Text(
                          sortType.desc,
                          style: const TextStyle(fontSize: 13),
                        ),
                        TextButton.icon(
                          style: Style.buttonStyle,
                          onPressed: _videoReplyController.queryBySort,
                          icon: Icon(
                            Icons.sort,
                            size: 16,
                            color: colorScheme.secondary,
                          ),
                          label: Text(
                            sortType.descShort,
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.secondary,
                            ),
                          ),
                        ),
                      ],
                      ),
                    );
                  }),
                ),
              ),
                Obx(() => _buildBody(_videoReplyController.loadingState.value)),
              ],
            ),
          ),
          fab: useVoiceOverComposerDock(context) ? null : SlideTransition(
            position: fabAnimation,
            child: Padding(
              padding: .only(
                right: kFloatingActionButtonMargin,
                bottom: kFloatingActionButtonMargin + bottom,
              ),
              child: Semantics(
                explicitChildNodes: true,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Semantics(
                    excludeSemantics: true,
                    identifier: 'a11y-touch-only|publish-comment',
                    sortKey: const OrdinalSortKey(0.5),
                    button: true,
                    label: '發表評論',
                    onTap: publishComment,
                    child: FloatingActionButton(
                      heroTag: null,
                      onPressed: publishComment,
                      tooltip: '发表评论',
                      child: const Icon(Icons.reply),
                    ),
                  ),
                ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<ReplyInfo>?> loadingState) {
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: VideoReplySkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 5,
            child: VideoReplySkeleton(),
          ),
        );
      case Success(:final response):
        if (response != null && response.isNotEmpty) {
          var count = response.length + 1;
          final voteCard = _videoReplyController.voteCard;
          final hasVote = voteCard != null;
          if (hasVote) {
            count++;
          }
          return ReplyReadingSliver(
            controller: _videoReplyController,
            findChildIndexCallback: replyIndexLookup(
              response,
              (item) => ValueKey('reply-${item.id}'),
              offset: hasVote ? 1 : 0,
            ),
            itemBuilder: (context, index) {
              if (hasVote) {
                if (index == 0) {
                  return Semantics(
                    key: const ValueKey('reply-vote'),
                    sortKey: const OrdinalSortKey(0),
                    child: buildVoteCard(context, colorScheme, voteCard),
                  );
                } else {
                  index--;
                }
              }
              if (index == response.length) {
                if (!useIosReplyReading(context)) {
                  _videoReplyController.onLoadMore();
                }
                return Container(
                  key: const ValueKey('reply-pagination-status'),
                  height: 125,
                  alignment: .center,
                  margin: .only(bottom: bottom),
                  child: ReplyPaginationStatus(controller: _videoReplyController),
                );
              }
              final item = response[index];
              final reply = ReplyItemGrpc(
                key: ValueKey(item.id),
                replyItem: item,
                replyLevel: widget.replyLevel,
                replyReply: replyReply,
                onReply: _videoReplyController.onReply,
                onDelete: (reply, subIndex) =>
                    _videoReplyController.onRemove(index, reply, subIndex),
                upMid: _videoReplyController.upMid,
                getTag: () => heroTag,
                onCheckReply: (reply) =>
                    _videoReplyController.onCheckReply(reply, isManual: true),
                onToggleTop: (reply) => _videoReplyController.onToggleTop(
                  reply,
                  index,
                  _videoReplyController.aid,
                  _videoReplyController.videoType.replyType,
                ),
                a11ySortKey: OrdinalSortKey((index + 1).toDouble()),
              );
              final child = ReplyA11ySemantics(
                onMore: reply.showMoreMenu,
                replyItem: item,
                sortKey: OrdinalSortKey(index + 1.0),
                videoController: _videoReplyController.videoCtr,
                onAccessibilityFocus: () {
                  if (useIosReplyReading(context)) {
                    _videoReplyController.bufferRepliesForReading(index, () => context.mounted &&
                        ModalRoute.of(context)?.isCurrent != false && useIosReplyReading(context));
                  } else if (index >= response.length - 5) {
                    _videoReplyController.retryLoadMore();
                  }
                },
                label: _a11yLabel(item),
                onTap: item.count.toInt() > 0
                    ? () => replyReply(item, null)
                    : () => _videoReplyController.onReply(item),
                onTapHint: item.count.toInt() > 0
                    ? '點兩下展開回覆'
                    : '點兩下回覆這條評論',
                child: reply,
              );
              return KeyedSubtree(
                key: ValueKey('reply-${item.id}'),
                child: item.id == _videoReplyController.targetRootRpId
                    ? _videoReplyController.colorAnimWrapper(colorScheme, child)
                    : child,
              );
            },
            itemCount: count,
          );
        }

        final child = HttpError(
          errMsg: '还没有评论',
          onReload: _videoReplyController.onReload,
        );
        if (_videoReplyController.voteCard case final voteCard?) {
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: buildVoteCard(context, colorScheme, voteCard),
              ),
              child,
            ],
          );
        }
        return child;
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _videoReplyController.onReload,
        );
    }
  }

  void replyReply(ReplyInfo replyItem, int? id) {
    final restore = captureReplyFocus(context, replyItem.oid, replyItem.id);
    hideFab();
    final oid = replyItem.oid.toInt();
    final rpid = replyItem.id.toInt();
    final bottomSheet = MiniScaffold.of(context).showBottomSheet(
      // Restore focus after disposal as before, but dismiss the sheet sooner.
      sheetAnimationStyle: restore == null
          ? null
          : const AnimationStyle(reverseDuration: Duration(milliseconds: 90)),
      constraints: BoxConstraints(
          minHeight: MediaQuery.sizeOf(context).height,
          maxHeight: MediaQuery.sizeOf(context).height,
        ),
      (context) => VideoReplyReplyPanel(
        restoreFocus: restore,
        videoController: _videoReplyController.videoCtr,
        id: id,
        oid: oid,
        rpid: rpid,
        firstFloor: replyItem.replyControl.isNote ? null : replyItem,
        replyType: _videoReplyController.videoType.replyType,
        isVideoDetail: true,
        isNested: widget.isNested,
        upMid: _videoReplyController.upMid,
      ),
    );
    bottomSheet.completer.future.whenComplete(() {
      if (mounted) showFab();
    });
  }
}
