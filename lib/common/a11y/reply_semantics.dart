import 'ios_accessibility_actions.dart' show iosReplyNeighborStatus;
import 'reply_reading_layout.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'reply_reading_trace.dart';
import 'package:PiliPlus/pages/common/a11y/reply_pagination.dart' show useIosReplyReading;
import 'package:PiliPlus/common/a11y/text_link_rotor.dart';
import 'package:PiliPlus/utils/reply_text.dart';
import 'package:PiliPlus/common/a11y/video_text_links.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/common/a11y/a11y_action_feedback.dart';
import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class ReplyA11ySemantics extends StatelessWidget {
  const ReplyA11ySemantics({
    super.key,
    required this.replyItem,
    required this.child,
    required this.label,
    this.onTap,
    this.videoController,
    this.onTapHint,
    required this.onMore,
    this.onAccessibilityFocus,
    this.sortKey,
  });

  final ReplyInfo replyItem;
  final VideoDetailController? videoController;
  final Widget child;
  final String label;
  final VoidCallback? onTap;
  final ValueChanged<BuildContext> onMore;
  final String? onTapHint;
  final VoidCallback? onAccessibilityFocus;
  final SemanticsSortKey? sortKey;

  Future<void> _toggleLike(BuildContext context) async {
    final isLiked = replyItem.replyControl.action == Int64.ONE;
    final action = isLiked ? 0 : 1;
    final res = await ReplyHttp.likeReply(
      type: replyItem.type.toInt(),
      oid: replyItem.oid.toInt(),
      rpid: replyItem.id.toInt(),
      action: action,
    );
    if (res case Success()) {
      if (isLiked) {
        replyItem
          ..like -= Int64.ONE
          ..replyControl.action = Int64.ZERO;
      } else {
        replyItem
          ..like += Int64.ONE
          ..replyControl.action = Int64.ONE;
      }
      final message = isLiked ? '已取消赞' : '点赞成功';
      SmartDialog.showToast(message);
      a11yActionFeedback(message: message);
      (context as Element).markNeedsBuild();
    } else {
      final message = isLiked ? '取消赞失败' : '点赞失败，需要登录';
      SmartDialog.showToast(message);
      a11yActionFeedback(message: message);
    }
  }

  Future<void> _toggleDislike(BuildContext context) async {
    final isDisliked = replyItem.replyControl.action == Int64.TWO;
    final action = isDisliked ? 0 : 1;
    final wasLiked = replyItem.replyControl.action == Int64.ONE;
    final res = await ReplyHttp.hateReply(
      type: replyItem.type.toInt(),
      oid: replyItem.oid.toInt(),
      rpid: replyItem.id.toInt(),
      action: action,
    );
    if (res case Success()) {
      if (!isDisliked && wasLiked) {
        replyItem.like -= Int64.ONE;
      }
      replyItem.replyControl.action = isDisliked ? Int64.ZERO : Int64.TWO;
      final message = isDisliked ? '已取消踩' : '点踩成功';
      SmartDialog.showToast(message);
      a11yActionFeedback(message: message);
      (context as Element).markNeedsBuild();
    } else {
      final message = isDisliked ? '取消踩失败' : '点踩失败，需要登录';
      SmartDialog.showToast(message);
      a11yActionFeedback(message: message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = replyItem.replyControl.action;
    final commentTime = DateFormatUtils.a11yDateFormat(replyItem.ctime.toInt());
    final displayLabel = replyDisplayText(
      label, hasPictures: replyItem.content.pictures.isNotEmpty,
    );
    final semanticsLabel = commentTime.isEmpty
        ? displayLabel
        : '$displayLabel，$commentTime評論';
    void showMore() => onMore(context);
    final nativeReading = useIosReplyReading(context);
    final prefix = nativeReading ? 'a11y-list-reply' : 'a11y-read-reply';
    final identifier = '$prefix|${replyItem.oid}|${replyItem.id}';
    return TextLinkRotor(
      identifier: identifier,
      links: videoTextLinks(
        replyItem.content.message,
        videoController,
        titles: {
          for (final entry in replyItem.content.urls.entries)
            if (!entry.value.extra.isWordSearch) entry.key: entry.value.title,
        },
        atNameToMid: replyItem.content.atNameToMid,
      ),
      builder: (focusLinks) => Semantics(
        container: true,
        sortKey: sortKey,
        explicitChildNodes: false,
        identifier: identifier,
        label: semanticsLabel,
        hint: onTapHint,
        textDirection: TextDirection.ltr,
        onTap: onTap,
        onLongPress: showMore,
        onTapHint: onTapHint,
        onDidGainAccessibilityFocus: () {
          if (nativeReading && sortKey is OrdinalSortKey) {
            final position = Scrollable.maybeOf(context)?.position;
            if (position != null) {
              ReplyReadingTrace.of(position).record('序位 ${(sortKey as OrdinalSortKey).order.toInt()}');
            }
          }
          focusLinks();
          onAccessibilityFocus?.call();
          // Make the next lazy-list nodes available without a scroll animation
          // racing VoiceOver's read-from-current-item traversal.
          a11yEnsureVisible(
            context,
            immediate: true,
            readingReply: nativeReading,
            recoverAfterSuppression: true,
            nearestScrollableOnly: nativeReading,
            scrollOnlyWhenOutside: nativeReading,
          );
        },
        onDidLoseAccessibilityFocus: () => cancelDeferredReplyFocus(context),
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          const CustomSemanticsAction(label: '更多操作'): showMore,
          CustomSemanticsAction(
            label: action == Int64.ONE ? '取消赞' : '点赞这条评论',
          ): () =>
              _toggleLike(context),
          CustomSemanticsAction(
            label: action == Int64.TWO ? '取消踩' : '点踩这条评论',
          ): () =>
              _toggleDislike(context),
          if (nativeReading)
            const CustomSemanticsAction(label: '複製朗讀診斷'): () async {
              final position = Scrollable.maybeOf(context)?.position;
              if (position == null) return;
              try {
                final report = ReplyReadingTrace.of(position).report(position);
                String? next;
                final status = replyNeighborStatus(onNext: (id) => next = id);
                final native = next == null
                    ? '無下一則可比對'
                    : await iosReplyNeighborStatus(identifier, next!);
                await Clipboard.setData(ClipboardData(
                  text: '$report\n排版 精簡\n$status\niOS $native',
                ));
                a11yActionFeedback(message: '已複製朗讀診斷');
              } catch (_) {
                a11yActionFeedback(message: '無法複製朗讀診斷');
              }
            },
        },
        child: ExcludeSemantics(
          child: nativeReading
              ? CompactReplyPreview(
                  label: displayLabel,
                  onTap: onTap,
                  onLongPress: showMore,
                )
              : child,
        ),
      ),
    );
  }
}

