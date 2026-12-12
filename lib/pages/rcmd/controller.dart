import 'dart:async';
import 'dart:collection';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart';

class _CardDate extends ValueNotifier<int?> {
  _CardDate() : super(null);
  bool get inUse => hasListeners;
}

class RcmdController extends CommonListController {
  late bool enableSaveLastData = Pref.enableSaveLastData;
  final bool appRcmd = Pref.appRcmd;

  // Only mounted recommendation cards subscribe. A small cache survives
  // scrolling back without keeping the video's full detail response alive.
  final _dates = LinkedHashMap<String, _CardDate>();
  final _pendingDates = Queue<String>();
  bool _loadingDates = false;

  ValueNotifier<int?>? dateForCard(RcmdVideoItemAppModel item) {
    final id = item.bvid;
    if (!appRcmd ||
        !_accessibilityNavigationEnabled ||
        id == null ||
        id.isEmpty)
      return null;
    final existing = _dates[id];
    if (existing != null) return existing;
    if ((item.pubdate ?? 0) > 0) return null;
    final date = _CardDate();
    _dates[id] = date;
    _pendingDates.add(id);
    if (!_loadingDates) unawaited(_loadDates());
    return date;
  }

  Future<void> _loadDates() async {
    _loadingDates = true;
    try {
      // Let the initial frame and its accessibility tree reach iOS first.
      await WidgetsBinding.instance.endOfFrame;
      while (!isClosed && _pendingDates.isNotEmpty) {
        final id = _pendingDates.removeFirst();
        final date = _dates[id];
        if (date == null) continue;
        if (!date.inUse) {
          _dates.remove(id);
          continue;
        }
        try {
          final res = await VideoHttp.videoIntro(bvid: id);
          if (isClosed) return;
          if (res case Success(:final response)) {
            final value = response.pubdate;
            if (value != null && value > 0) date.value = value;
          }
        } catch (_) {
          // Optional metadata must never block navigation or playback.
        }
        if (_dates.length > 100) {
          final stale = _dates.keys
              .where(
                (key) => !_dates[key]!.inUse && !_pendingDates.contains(key),
              )
              .toList();
          for (final key in stale.take(_dates.length - 100)) {
            _dates.remove(key);
          }
        }
        if (_pendingDates.isNotEmpty) await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      _loadingDates = false;
    }
  }

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  @override
  bool get isEnd => false;

  bool get _accessibilityNavigationEnabled => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .accessibleNavigation;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  @override
  Future<LoadingState> customGetData() {
    return appRcmd
        ? VideoHttp.rcmdVideoListApp(freshIdx: page)
        : VideoHttp.rcmdVideoList(freshIdx: page, ps: 20);
  }

  @override
  bool handleError(String? errMsg) {
    return enableSaveLastData;
  }

  Object? _videoIdentity(dynamic item) {
    try {
      return item.bvid ?? item.aid;
    } catch (_) {
      return null;
    }
  }

  @override
  void handleListResponse(List dataList) {
    // Recommendation APIs may return overlapping batches. Re-adding the same
    // semantic nodes makes VoiceOver appear to loop on the same videos.
    if (page > 0) {
      if (loadingState.value case Success(:final response)) {
        final seen = <Object?>{};
        if (response != null) {
          for (final item in response) {
            seen.add(_videoIdentity(item));
          }
        }
        dataList.removeWhere((item) {
          final id = _videoIdentity(item);
          return id != null && !seen.add(id);
        });
      }
    }

    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isLoading) return Future<void>.value();
    page = 0;
    isEnd = false;
    return queryData();
  }
}
