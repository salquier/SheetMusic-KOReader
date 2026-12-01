# verovio.koplugin

Plugin [KOReader](https://github.com/koreader/koreader) qui grave des partitions avec
[Verovio](https://www.verovio.org) et les ouvre comme un livre, une page de partition par page d'écran.

## Ce qu'il fait

- Un appui sur une partition dans le gestionnaire de fichiers la grave (message "Gravure en cours…",
  annulable), puis l'ouvre dans le lecteur.
- Le résultat est mis en cache : la réouverture est immédiate. Le cache est purgé automatiquement
  au-delà d'une taille réglable (100 Mo par défaut), en commençant par les partitions ouvertes le
  moins récemment.
- L'historique et "Ouvrir le dernier document" pointent vers le fichier de la partition, et la
  dernière page lue est retrouvée, même après une regravure.
- Réglages (Outils > More tools > Verovio (partitions)) : échelle, transposition (demi-tons),
  marges, taille maximale du cache. Un changement pendant la lecture regrave la partition et
  reste à la même page.

## Formats

| Extension | Format |
|---|---|
| `.abc` | ABC |
| `.musicxml`, `.mxl` | MusicXML (non compressé, compressé) |
| `.mei` | MEI |
| `.krn` | Humdrum |
| `.xml` | MusicXML, par appui long > "Ouvrir avec…" > Verovio (partitions) |

## Installation sur Kindle

1. KOReader doit déjà être installé sur la liseuse (testé avec la version 2026.07, dans l'émulateur).
2. Dézipper `verovio.koplugin.zip` et copier le dossier `verovio.koplugin/` dans
   `/mnt/us/koreader/plugins/` (par USB : `koreader/plugins/`).
3. Redémarrer KOReader.
4. Vérifier : Outils > More tools > Verovio (partitions) > À propos / état doit afficher "État : OK".

Le binaire fourni (`bin/verovio`) est compilé pour les Kindle à processeur ARM "hard float"
(cible `kindlehf` de koxtoolchain, Kindle Scribe et modèles récents).

## Limites connues

- **ABC multi-voix** (`V:`) : non pris en charge par l'import ABC de Verovio. Les voix sont mises
  bout à bout sur une seule portée ; un avertissement s'affiche. Passer par MusicXML, MEI ou Humdrum.
- Pas de regravure automatique après une rotation de l'écran : rouvrir la partition.
- Avec "Commencer par : dernier fichier", KOReader ne rouvre pas la partition au démarrage
  (il s'ouvre sur le dossier de la partition) : les plugins sont chargés après cette étape.
- La gravure se fait sur la liseuse : un morceau long peut prendre plusieurs secondes.

## Licences

- Code du plugin : **AGPL-3.0-or-later** (`LICENSE`).
- `bin/verovio` : Verovio 6.4.1, **LGPL-3.0**, compilé sans modification ; bibliothèques incluses
  sous licences MIT, BSD-2-Clause et domaine public.
- Polices SMuFL Leipzig et Bravura (données dans `data/`) : **SIL Open Font License 1.1**.

Détail, versions et adresses des sources : `NOTICE`. Textes des licences : `LICENSES/`.
