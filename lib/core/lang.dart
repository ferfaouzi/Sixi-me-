/// Langue de l'interface technique. Le contenu pédagogique reste en arabe.
class Lang {
  static bool fr = false;
}

/// Retourne le texte arabe, ou français si l'enseignante a choisi cette langue.
String t(String ar, String fr) => Lang.fr ? fr : ar;

/// Écrit « عدد + معدود » avec l'accord arabe usuel.
String countAr(int n, String one, String two, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n >= 3 && n <= 10) return '$n $few';
  return '$n $many';
}
