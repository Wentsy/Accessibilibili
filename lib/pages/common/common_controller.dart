import 'dart:async';
import 'package:PiliPlus/common/a11y/a11y_action_feedback.dart';

import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/widgets.dart' show ScrollController;
import 'package:get/get.dart';

mixin ScrollOrRefreshMixin {
  ScrollController get scrollController;

  void animateToTop() => scrollController.animToTop();

  Future<void> onRefresh();

  void toTopOrRefresh() {
    if (scrollController.hasClients) {
      if (scrollController.position.pixels == 0) {
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          onRefresh,
        );
      } else {
        animateToTop();
      }
    }
  }
}

abstract class CommonController<R, T> extends GetxController
    with ScrollOrRefreshMixin {
  @override
  late final ScrollController scrollController = RefreshableScrollController(onVoiceOverRefresh, loadMore: voiceOverLoadMore);

  Future<void> Function()? get voiceOverLoadMore => null;

  Future<void> onVoiceOverRefresh() async {
    if (isLoading) {
      a11yActionFeedback(message: '正在載入，請稍候');
      return;
    }
    a11yActionFeedback(message: '正在重新整理');
    try {
      await onRefresh();
      a11yActionFeedback(message: loadingState.value.isSuccess ? '重新整理完成' : '重新整理失敗');
    } catch (_) {
      a11yActionFeedback(message: '重新整理失敗');
    }
  }

  bool isLoading = false;
  Rx<LoadingState> get loadingState;

  Future<LoadingState<R>> customGetData();

  Future<void> queryData([bool isRefresh = true]);

  bool customHandleResponse(bool isRefresh, Success<R> response) {
    return false;
  }

  bool handleError(String? errMsg) {
    return false;
  }

  @override
  Future<void> onRefresh() {
    return queryData();
  }

  Future<void> onLoadMore() {
    return queryData(false);
  }

  Future<void> onReload() {
    return onRefresh();
  }

  @override
  void onClose() {
    scrollController.dispose();
    super.onClose();
  }
}
