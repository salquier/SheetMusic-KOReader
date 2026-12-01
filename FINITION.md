# Session 3 : finition du plugin "verovio"

## Contexte

Lire `RAPPORT.md` (spike) et `RAPPORT-MVP.md` (MVP). Le MVP marche de bout en bout dans l'émulateur.

Cette session corrige 4 défauts qui ne dépendent pas de la liseuse et règle les licences. **Aucune nouvelle fonction.** Le temps de gravure sur le Scribe n'est pas encore mesuré : ne rien optimiser côté performance.

Environnement : le même que la session 2 (émulateur KOReader `v2026.07` via `scripts/emu.sh`, `busted`, binaire natif x86). Les références de code restent celles de `fea6c1f`.

## 1. Historique et dossier de retour (priorité 1)

Problèmes actuels :
- après la fermeture d'une partition, le gestionnaire de fichiers s'ouvre dans le dossier de cache ;
- l'historique et "dernier document" pointent vers `score.html` du cache, et l'entrée devient invalide quand le cache est vidé.

Résultat attendu :
- à la fermeture, le gestionnaire de fichiers s'ouvre **dans le dossier du fichier source** ;
- l'historique contient le **fichier source** (`.abc`, `.musicxml`…), jamais un chemin du cache. Toucher l'entrée rouvre la partition via le plugin (cache ou regravure) ;
- même chose pour "Ouvrir le dernier document" et pour tout réglage qui mémorise le dernier fichier ou le dernier dossier ;
- bonus si c'est simple : mémoriser la dernière page lue par fichier source, et la restaurer même après une regravure ou un vidage du cache.

Méthode : identifier dans le code KOReader tous les endroits qui enregistrent le document ouvert (ReadHistory, réglages du type `lastfile` / `lastdir`, fermeture du lecteur). Préférer les événements et API existants à un monkey-patch. Si un monkey-patch est inévitable, le limiter à une fonction, le documenter et le justifier dans le rapport.

## 2. Espacement des paroles

Constat (`docs/emulateur/h1_paroles_pdf_vs_crengine.png`) : sous crengine, les mots et les syllabes des paroles sont collés.

Essayer dans cet ordre, en s'arrêtant à la première solution satisfaisante :
1. `xml:space="preserve"` ou `style="white-space:pre"` sur les éléments `<text>` du SVG ;
2. une police serif aux métriques proches de Times (par ex. Liberation Serif, sous SIL OFL). Vérifier comment crengine/LunaSVG choisit la police d'un `<text>` dans un SVG en `<img>`, et si un plugin peut fournir une police sans toucher aux réglages de l'utilisateur. Timebox 1 h pour cette piste ;
3. remplacer les espaces de fin de `<tspan>` par des espaces insécables.

Contraintes :
- le post-traitement se fait dans `lib/vrv_render.lua` uniquement ;
- incrémenter `FORMAT_VERSION`, pour invalider le cache ;
- tests busted sur la transformation ;
- capture avant / après dans `docs/emulateur/`, sur `03_paroles.abc`.

## 3. Purge du cache

- Taille maximale réglable dans le menu, **100 Mo par défaut**.
- Quand on dépasse : supprimer les entrées les moins récemment ouvertes (mettre à jour une date d'accès à chaque ouverture depuis le cache). Ne jamais supprimer l'entrée actuellement ouverte.
- Supprimer les dossiers `.tmp` orphelins (anciens de plus d'une heure) au démarrage du plugin.
- La purge ne doit pas ralentir l'ouverture de façon visible : la faire après l'affichage, ou dans le sous-processus de gravure.
- Tests busted : choix des entrées à supprimer, protection de l'entrée ouverte, `.tmp` orphelins.

## 4. Licences

Le code du plugin est publié sous **AGPL-3.0-or-later**.

- `LICENSE` à la racine du dépôt **et** dans `verovio.koplugin/` : texte complet de l'AGPL-3.0.
- En-tête `SPDX-License-Identifier: AGPL-3.0-or-later` dans chaque fichier Lua du plugin, des scripts et des specs.
- `verovio.koplugin/LICENSES/` :
  - LGPL-3.0 et GPL-3.0 (Verovio), déjà présentes ;
  - **SIL OFL 1.1 pour la police Leipzig**, à récupérer dans le dépôt GitHub de la police (RISM). Si le dépôt n'est pas accessible, prendre le texte officiel de l'OFL 1.1 et noter la source dans le rapport ;
  - vérifier aussi la licence de Bravura (`Bravura.xml` est embarqué) et ajouter son texte si elle diffère.
- `NOTICE` à jour : chaque composant tiers avec sa version, sa licence et l'URL de ses sources. Verovio : 6.4.1, commit `fbe8f46`, et mention qu'aucun patch n'est appliqué (obligation LGPL).
- `README.md` du plugin, court : ce qu'il fait, installation sur Kindle, formats pris en charge, limites connues (ABC multi-voix), licences.

## 5. Question aux mainteneurs de KOReader (rédaction seulement)

Le plugin détourne le champ `order` de `DocumentRegistry:addProvider` pour obtenir l'ouverture par appui simple.

Rédiger dans `docs/question-koreader.md`, en anglais, une question courte et précise à poster dans les Discussions GitHub de KOReader :
- le besoin (un plugin qui convertit un format puis ouvre le résultat) ;
- le mécanisme utilisé, avec les références de code ;
- la question : est-ce un usage acceptable, ou existe-t-il une API prévue pour ce cas ?

Ne rien poster.

## Hors périmètre

- Regravure automatique à la rotation, bandes blanches latérales, message de CoverBrowser.
- Toute optimisation de performance (gravure page par page, pré-gravure).
- Nouveaux formats, nouvelles cibles, nouvelles fonctions.

## Contraintes

- Branche `feat/finition`, partant de `feat/plugin-mvp`. Commits atomiques, un par section.
- Tous les tests busted existants doivent continuer à passer. `luacheck` sans avertissement.
- Réseau limité à GitHub et aux registres de paquets. Si un téléchargement est bloqué, le noter et passer à la suite sans contourner.
- Règle d'arrêt : si un point bloque après 3 approches différentes, le documenter et passer au suivant.

## Livrables

- Code et tests à jour, `dist/verovio.koplugin.zip` regénéré.
- `docs/emulateur/` : captures avant / après pour les sections 1 et 2.
- `docs/question-koreader.md`.
- `RAPPORT-FINITION.md` :
  - pour chaque section : ce qui a été fait, avec les références au code KOReader ;
  - ce qui reste ;
  - la liste des tests sur le Scribe mise à jour (fusion avec celle de `RAPPORT-MVP.md`, sans doublons).
