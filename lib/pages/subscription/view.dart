import 'package:PiliPlus/common/a11y/voiceover_paged_scroll.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/pages/subscription/controller.dart';
import 'package:PiliPlus/pages/subscription/widgets/item.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SubPage extends StatefulWidget {
  const SubPage({super.key});

  @override
  State<SubPage> createState() => _SubPageState();
}

class _SubPageState extends State<SubPage> with GridMixin {
  final SubController _subController = Get.put(SubController());

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('我的訂閱'),
        actions: [
          Obx(() {
            final newestFirst = _subController.newestFirst.value;
            return IconButton(
              tooltip: newestFirst
                  ? '訂閱排序，目前最新優先，點兩下切換為最舊優先'
                  : '訂閱排序，目前最舊優先，點兩下切換為最新優先',
              onPressed: _subController.toggleSort,
              icon: Icon(
                newestFirst
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
              ),
            );
          }),
        ],
      ),
      body: refreshIndicator(
        onRefresh: _subController.onRefresh,
        onA11yRefresh: _subController.onVoiceOverRefresh,
        onA11yLoadMore: _subController.onA11yLoadMore,
        child: VoiceOverPagedScroll(
          controller: _subController.scrollController,
          child: CustomScrollView(
            controller: _subController.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              ViewSliverSafeArea(
                sliver: Obx(
                  () => _buildBody(_subController.loadingState.value),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<SubItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _subController.onLoadMore();
                  }
                  final item = response[index];
                  return SubItem(
                    item: item,
                    cancelSub: () => _subController.cancelSub(item),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(onReload: _subController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _subController.onReload,
      ),
    };
  }
}
