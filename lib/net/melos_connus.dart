/// Les deux classements d'un joueur, tels qu'on les a lus dans son profil.
///
/// Nino : « le mélo affiché durant les parties en direct n'est pas le bon »,
/// en standard, pour les deux joueurs, « à partir de la deuxième [partie du
/// match] ».
///
/// L'écran de jeu reprenait le chiffre que LA PARTIE porte — celui que le
/// serveur met dans `partie_trouvee`. Il est juste quand le match commence,
/// et il ne bouge plus : à la deuxième partie, il dit encore ce qu'il disait
/// à la première, alors que la première vient justement de déplacer les deux
/// classements.
///
/// Le profil, lui, dit ce que la base contient. On le relit au début de
/// chaque partie — c'est la requête que l'écran faisait déjà pour la photo,
/// la devise et le décor — et ce cache en garde les deux colonnes, comme les
/// autres en gardent la photo ou l'étoile.
library;

/// Les deux classements d'un joueur : le standard et celui de Random Fuga.
typedef DeuxMelos = ({int melo, int meloRandom});

class MelosConnus {
  MelosConnus._();

  static final Map<String, DeuxMelos> _cache = {};

  static String _cle(String pseudo) => pseudo.trim().toLowerCase();

  /// Ce qu'on sait, ou `null` — l'écran garde alors le chiffre de la partie.
  static DeuxMelos? connu(String pseudo) =>
      pseudo.trim().isEmpty ? null : _cache[_cle(pseudo)];

  /// Le classement du MODE joué, s'il est connu.
  static int? duMode(String pseudo, {required bool random}) {
    final deux = connu(pseudo);
    if (deux == null) return null;
    return random ? deux.meloRandom : deux.melo;
  }

  static void remember(String pseudo, DeuxMelos melos) {
    if (pseudo.trim().isEmpty) return;
    _cache[_cle(pseudo)] = melos;
  }

  /// Pour les essais, et pour la déconnexion : on oublie tout.
  static void clear() => _cache.clear();
}
