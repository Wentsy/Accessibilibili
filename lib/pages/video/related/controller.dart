import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:get/get.dart';

class RelatedController extends GetxController {
  RelatedController({required this.bvid, this.autoQuery = true});
  String bvid;
  final bool autoQuery;
  final loadingState = LoadingState<List<HotVideoItemModel>?>.loading().obs;
  int _request = 0;

  @override
  void onInit() {
    super.onInit();
    if (autoQuery) {
      queryData();
    }
  }

  Future<void> queryData() async {
    final request = ++_request;
    final video = bvid;
    LoadingState<List<HotVideoItemModel>?> result;
    try {
      result = await VideoHttp.relatedVideoList(bvid: video)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      result = const Error('相關影片載入失敗');
    }
    if (!isClosed && request == _request && bvid == video) {
      loadingState.value = result;
    }
  }
}
