import 'package:PiliPlus/plugin/pl_player/utils/cc_speech_rate.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

/// Keep the normal PopupMenuItem tap and merge the custom action into it.
PopupMenuItem<dynamic> ccSpeechMenuItem({
  required bool enabled,
  String? source,
  required int rate,
  required VoidCallback toggle,
  required VoidCallback adjust,
  required VoidCallback exportLog,
}) => PopupMenuItem<dynamic>(
  onTap: toggle,
  child: Builder(
    builder: (context) {
      void openRate() {
        Navigator.of(context).pop();
        adjust();
      }

      return Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: '調整語速'): openRate,
          const CustomSemanticsAction(label: '匯出診斷日誌'): () {
            Navigator.of(context).pop();
            exportLog();
          },
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onLongPress: openRate,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              '字幕朗讀：${enabled ? '開啟' : '關閉'}，語速 $rate%'
              "${enabled ? '，${source ?? '查詢中'}' : ''}",
            ),
          ),
        ),
      );
    },
  ),
);

Future<int?> showCcSpeechRateDialog(BuildContext context, int initialRate) {
  var rate = CcSpeechRate.normalize(initialRate);
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setRate) => AlertDialog(
        title: const Text('字幕朗讀語速'),
        content: Semantics(
          label: '字幕朗讀語速',
          child: Slider(
            value: rate.toDouble(),
            min: CcSpeechRate.minPercent.toDouble(),
            max: CcSpeechRate.maxPercent.toDouble(),
            divisions:
                (CcSpeechRate.maxPercent - CcSpeechRate.minPercent) ~/
                CcSpeechRate.step,
            label: '$rate%',
            semanticFormatterCallback: (value) => '${value.round()}%',
            onChanged: (value) => setRate(() {
              rate = CcSpeechRate.normalize(value.round());
            }),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(rate),
            child: const Text('完成'),
          ),
        ],
      ),
    ),
  );
}
