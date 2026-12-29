import 'dart:math';
import '../../core/arabic.dart';
import '../../models/models.dart';

/// Historique d'animation d'un élève.
class TurnInfo {
  final int count;
  final DateTime? last;
  const TurnInfo(this.count, this.last);
}

/// Ordre équitable des prochains animateurs parmi les présents :
/// 1) tour reporté pour absence, 2) moins de passages, 3) passage le plus ancien, 4) alphabet.
List<Student> fairOrder(List<Student> students, Map<int, TurnInfo> history, Set<int> absent) {
  final list = students.where((s) => !absent.contains(s.id)).toList();
  list.sort((a, b) {
    final ha = history[a.id] ?? const TurnInfo(0, null), hb = history[b.id] ?? const TurnInfo(0, null);
    if (a.deferred != b.deferred) return a.deferred ? -1 : 1;
    if (ha.count != hb.count) return ha.count - hb.count;
    final la = ha.last?.millisecondsSinceEpoch ?? 0, lb = hb.last?.millisecondsSinceEpoch ?? 0;
    if (la != lb) return la.compareTo(lb);
    return compareAr(a.name, b.name);
  });
  return list;
}

/// Tirage au sort, limité aux élèves ayant le moins de passages : le hasard reste équitable.
Student? fairDraw(List<Student> students, Map<int, TurnInfo> history, Set<int> absent, Random rnd) {
  final order = fairOrder(students, history, absent);
  if (order.isEmpty) return null;
  final min = order.map((s) => history[s.id]?.count ?? 0).reduce((a, b) => a < b ? a : b);
  final pool = order.where((s) => (history[s.id]?.count ?? 0) == min).toList();
  return pool[rnd.nextInt(pool.length)];
}

/// Élève qui prend nettement plus la parole que les autres (≥ 4 interventions et > 35 %).
int? dominantSpeaker(Map<int, int> counts) {
  final total = counts.values.fold(0, (a, b) => a + b);
  if (total < 4) return null;
  final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
  return top.value >= 4 && top.value / total > .35 ? top.key : null;
}
