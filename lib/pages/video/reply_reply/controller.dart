import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, DetailListReply, Mode;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/common/reply_controller.dart';
import 'package:PiliPlus/pages/video/reply_new/view.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyController extends ReplyController
    with GetSingleTickerProviderStateMixin, ReplyLocateMixin {
  VideoReplyReplyController({
    this.initialRequest,
    required this.hasRoot,
    required this.id,
    required this.oid,
    required this.rpid,
    required this.dialog,
    required this.replyType,
  });
  // Start only on activation, never while VoiceOver is reading past rows.
  // The future belongs to this panel and is consumed once, never on refresh.
  Future<LoadingState>? initialRequest;

  static Future<LoadingState> startThread(ReplyInfo root, int type) async {
    try {
      return await ReplyGrpc.detailList(
        type: type,
        oid: root.oid.toInt(),
        root: root.id.toInt(),
        rpid: 0,
        mode: Pref.reply2SortType == ReplySortType.time
            ? Mode.MAIN_LIST_TIME
            : Mode.MAIN_LIST_HOT,
        offset: null,
      );
    } catch (error) {
      return Error(error.toString());
    }
  }

  final int? dialog;
  int? id;
  // 视频aid 请求时使用的oid
  int oid;
  // rpid 请求楼中楼回复
  int rpid;
  int replyType;

  bool hasRoot = false;
  final firstFloor = Rxn<ReplyInfo>();

  final index = RxnInt();

  final listController = ListController();

  late final horizontalPreview = Pref.horizontalPreview;

  @override
  dynamic get sourceId => replyType == 1 ? IdUtils.av2bv(oid) : oid;

  @override
  ReplySortType get prefSortType => Pref.reply2SortType;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<ReplyInfo>? getDataList(response) {
    return dialog != null ? response.replies : response.root.replies;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    final data = response.response;

    subjectControl = data.subjectControl;
    upMid ??= data.subjectControl.upMid;
    paginationReply = data.paginationReply;
    isEnd = data.cursor.isEnd;

    if (data is DetailListReply) {
      count.value = data.root.count.toInt();
      // Always retain the root comment returned by the detail endpoint.
      // This is required by the reply composer even when the thread has only
      // a small number of child replies or is entered through a dialogue.
      if (isRefresh) {
        firstFloor.value ??= data.root;
      }
      if (id != null) {
        setIndexById(Int64(id!), data.root.replies);
        id = null;
      }
    }

    return false;
  }

  bool setIndexById(Int64 id64, [List<ReplyInfo>? replies]) {
    final index = (replies ?? loadingState.value.data!).indexWhere(
      (item) => item.id == id64,
    );
    if (index != -1) {
      this.index.value = index;
      jumpToItem(index);
      return true;
    }
    return false;
  }

  ExtendedNestedScrollController? nestedController;

  @pragma('vm:notify-debugger-on-exception')
  void jumpToItem(int index) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      colorAnimController.forward(from: 0);
      try {
        // ignore: invalid_use_of_visible_for_testing_member
        final offset = listController.getOffsetToReveal(index, 0.25);
        if (offset.isFinite) {
          if (nestedController case final nestedController?) {
            nestedController.nestedPositions.last.localJumpTo(offset);
          } else {
            scrollController.jumpTo(offset);
          }
        }
      } catch (_) {}
    });
  }

  @override
  Future<LoadingState> customGetData() {
    final first = initialRequest;
    initialRequest = null;
    if (first != null && dialog == null && id == null && paginationReply == null) {
      return first;
    }
    return dialog != null
      ? ReplyGrpc.dialogList(
          type: replyType,
          oid: oid,
          root: rpid,
          dialog: dialog!,
          offset: paginationReply?.nextOffset,
        )
      : ReplyGrpc.detailList(
          type: replyType,
          oid: oid,
          root: rpid,
          rpid: id ?? 0,
          mode: mode,
          offset: paginationReply?.nextOffset,
        );
  }

  @override
  Future<void> onReload() {
    if (loadingState.value.isSuccess) {
      index.value = null;
    }
    return super.onReload();
  }

  @override
  void onReply(
    ReplyInfo? replyItem, {
    int? oid,
    int? replyType,
    int? index,
    MentionItem? mentionItem,
  }) {
    assert(replyItem != null && index != null);

    final (bool inputDisable, String? hint) = replyHint;
    if (inputDisable) {
      return;
    }

    final reply = replyItem!;
    final replyOid = reply.oid.toInt();

    // YouTube-style thread semantics:
    // rpid always remains the root comment of this thread.
    // parent is the concrete comment/reply being answered.
    // A nested reply must never become a new root thread.
    final root = rpid;
    final parent = reply.id.toInt();
    final key = replyOid + root;

    Get.key.currentState!
        .push(
          PublishRoute(
            pageBuilder: (buildContext, animation, secondaryAnimation) {
              return ReplyPage(
                hint: hint,
                oid: replyOid,
                root: root,
                parent: parent,
                replyType: this.replyType,
                replyItem: reply,
                items: savedReplies[key],
                onSave: (items) {
                  if (items.isEmpty) {
                    savedReplies.remove(key);
                  } else {
                    savedReplies[key] = items.toList();
                  }
                },
              );
            },
          ),
        )
        .then((replyInfo) {
          if (replyInfo is ReplyInfo) {
            savedReplies.remove(key);
            count.value += 1;

            final data = loadingState.value.dataOrNull;
            if (data != null) {
              // This controller displays only replies inside the current root
              // thread, so insert the new child into this list only.
              data.insert(index! + 1, replyInfo);
              loadingState.refresh();
            }
            if (enableCommAntifraud) {
              onCheckReply(replyInfo, isManual: false);
            }
          }
        });
  }
}
