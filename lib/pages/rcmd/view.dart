import 'dart:io' show Platform;

import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show voiceOverCacheExtent;
import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/a11y/voiceover_paged_scroll.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    return Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        onRefresh: controller.onRefresh,
        onA11yRefresh: controller.onVoiceOverRefresh,
        onA11yLoadMore: controller.onA11yLoadMore,
        child: VoiceOverPagedScroll(
          controller: controller.scrollController,
          nativeFeedScroll: true,
          onScrollBackwardAtStart: () => controller.onA11yRefresh(label: '推薦'),
          onScrollForwardAtEnd: controller.onA11yLoadMore,
          child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          // Match the proven reply Read All setup: expose several screens of
          // real lazy-list semantics so the reading chain reaches its page-turn
          // boundary before VoiceOver falls through to the bottom tab bar.
          cacheExtent: MediaQuery.accessibleNavigationOf(context)
              ? voiceOverCacheExtent(context)
              : 3000,
          slivers: [
            SliverPadding(
              padding: const .only(top: Style.cardSpace, bottom: 140),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => Platform.isIOS && MediaQuery.accessibleNavigationOf(context)
          ? const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: Text('正在載入推薦影片')),
              ),
            )
          : _buildSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                findChildIndexCallback: (key) {
                  final index = response.indexWhere(
                    (item) => ValueKey(item.bvid ?? item.aid) == key,
                  );
                  if (index < 0) return null;
                  final marker = controller.lastRefreshAt;
                  return marker != null && index >= marker ? index + 1 : index;
                },
                itemBuilder: (context, index) {
                  // 🔴 無障礙：VoiceOver 逐項滑動很慢，倒數第 4 個就預載，避免滑到底還要等
                  if (index >= response.length - 4) {
                    controller.onLoadMore();
                  }
                  if (controller.lastRefreshAt != null) {
                    if (controller.lastRefreshAt == index) {
                      return GestureDetector(
                        onTap: () => controller
                          ..animateToTop()
                          ..onRefresh(),
                        child: Card(
                          child: Container(
                            alignment: Alignment.center,
                            padding: const .symmetric(horizontal: 10),
                            child: Text(
                              '上次看到这里\n点击刷新',
                              textAlign: .center,
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }
                  final marker = controller.lastRefreshAt;
                  final actualIndex = marker != null && index > marker ? index - 1 : index;
                  final item = response[actualIndex];
                  final key = ValueKey(item.bvid ?? item.aid ?? actualIndex);
                  Widget card(Key? cardKey) => VideoCardV(
                    key: cardKey,
                    videoItem: item,
                    a11yReadingIdentifier:
                        'a11y-read-reply|home-rcmd|${item.bvid ?? item.aid ?? actualIndex}',
                    onRemove: () {
                      final at = controller.lastRefreshAt;
                      if (at != null && actualIndex < at) {
                        controller.lastRefreshAt = at - 1;
                      }
                      controller.loadingState
                        ..value.data!.removeAt(actualIndex)
                        ..refresh();
                    },
                  );
                  final date = item is RcmdVideoItemAppModel
                      ? controller.dateForCard(item)
                      : null;
                  if (date == null) return card(key);
                  return ValueListenableBuilder<int?>(
                    key: key,
                    valueListenable: date,
                    builder: (_, value, _) {
                      if (value != null) item.pubdate = value;
                      return card(null);
                    },
                  );
                },
                itemCount: controller.lastRefreshAt != null
                    ? response.length + 1
                    : response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
