import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

/// Keep the row's tap, long press and separate overflow button intact.
Widget cacheActions({
  required Widget child,
  required bool enabled,
  required VoidCallback remove,
  String label = '刪除',
}) {
  if (!enabled) return child;
  return Semantics(
    container: true,
    customSemanticsActions: {CustomSemanticsAction(label: label): remove},
    child: child,
  );
}

/// Delete only the completed entries listed when the group was confirmed.
/// In-progress items may share their parent directory.
Future<void> confirmCacheGroup(
  BuildContext context,
  DownloadService service,
  String title,
  Iterable<BiliDownloadEntryInfo> entries,
) async {
  final targets = entries.toList();
  if (targets.isEmpty) return;
  final ok = await showConfirmDialog(
    context: context,
    title: Text('刪除「$title」的全部 ${targets.length} 部已快取影片？'),
  );
  if (!ok) return;
  for (final entry in targets) {
    if (!service.downloadList.contains(entry)) continue;
    await service.deleteDownload(
      entry: entry,
      removeList: true,
      refresh: false,
    );
    await GStorage.watchProgress.delete(entry.cid.toString());
  }
  service.flagNotifier.refresh();
}
