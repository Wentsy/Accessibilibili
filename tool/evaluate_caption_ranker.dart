// Run with a local UD Chinese GSD .conllu file. Only use the dev split
// for threshold selection. Test SHA-256:
// 0ec6919aa6250a754f623ba4ac456879385f9f2c8a217dc40a3ae5653ac14cbb
// https://github.com/UniversalDependencies/UD_Chinese-GSD
import 'dart:io';

import '../lib/plugin/pl_player/utils/caption_shapes.dart';
import '../lib/plugin/pl_player/utils/caption_proof.dart';

void main(List<String> args) {
  final pairs = <String, List<String>>{};
  for (int i = 0; i < captionShapes.length; i++) {
    (pairs[captionShapes[i]] ??= []).add(captionShapes[i ^ 1]);
  }
  int n = 0, base = 0, delta = 0, errors = 0, oldWrong = 0;
  // Each original and single-glyph corruption is tested twice. Either one
  // can be the OCR favorite. No change of preference counts as abstention.
  for (final line in File(args.single).readAsLinesSync()) {
    if (!line.startsWith('# text = ')) continue;
    final s = line.substring(9);
    for (int i = 0; i < s.length; i++) {
      for (final alt in pairs[s[i]] ?? <String>[]) {
        final a = s.substring((i - 7).clamp(0, i), (i + 8).clamp(i, s.length));
        final j = i.clamp(0, 7);
        if (a.length < 4) continue;
        final b = a.replaceRange(j, j + 1, alt);
        final old = CaptionProof.advantage(a, b);
        final repaired = CaptionProof.choose(b, .94, a, .92, b) == a;
        final spoiled = CaptionProof.choose(a, .94, b, .92, a) == b;
        n++;
        if (old < 0) base++;
        if (old > 0) oldWrong++;
        if (old != 0 && (repaired != (old < 0) || spoiled != (old > 0)))
          throw StateError('Prior changed');
        if (old != 0) continue;
        if (spoiled) errors++;
        if (repaired) delta++;
      }
    }
  }
  print(
    'pairs=$n baseline_repairs=$base baseline_spoiled=$oldWrong extra_repairs=$delta extra_spoiled=$errors',
  );
}
