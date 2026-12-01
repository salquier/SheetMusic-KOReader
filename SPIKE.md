# Spike : Verovio sur liseuse pour KOReader

## Contexte

Objectif à terme : un plugin KOReader qui affiche des partitions (ABC, MusicXML, MEI, Humdrum) en les gravant à la volée avec Verovio, avec une mise en page adaptée à l'écran (taille, échelle, transposition).

Ce spike ne construit PAS le plugin. Il répond à une seule question : **est-ce techniquement viable ?** Le livrable principal est un rapport go / no-go.

## Cible

À remplir avant de lancer la session :

| Paramètre | Valeur |
|---|---|
| Liseuse | Kindle Scribe (jailbreakée, KOReader installé) |
| Firmware | >= 5.16.3 (hard-float) |
| Toolchain koxtoolchain | `kindlehf` (triplet `arm-kindlehf-linux-gnueabihf`) |
| Résolution écran (px) | 1860 x 2480 en portrait, 300 ppi |
| Chemins sur l'appareil | `/mnt/us/koreader/` (KOReader), `/mnt/us/` (stockage USB) |

Rappel des toolchains koxtoolchain :
- `kobo` : liseuses Kobo (c'est celle utilisée pour KOReader)
- `kindlepw2` : Kindle PW2 et suivantes, firmware < 5.16.3
- `kindlehf` : toute Kindle en firmware >= 5.16.3

## Questions auxquelles le spike doit répondre

1. **Compilation** : Verovio (CLI) se compile-t-il avec la toolchain koxtoolchain de la cible ? Quels patches éventuels ?
2. **Poids** : taille du binaire strippé + dossier `data/` (ressources, polices). Quelles polices peut-on retirer en ne gardant que Leipzig ?
3. **Exécution** : le binaire ARM tourne-t-il sous `qemu-arm` et produit-il des SVG corrects à partir d'ABC et de MusicXML ?
4. **Mise en page adaptée** : avec `--page-width`, `--page-height`, `--scale`, `--page-margin-*`, `--footer none`, `--header none`, la sortie remplit-elle bien un écran de liseuse ? Quel rapport entre pixels écran et unités Verovio ?
5. **Affichage KOReader** : quel format de sortie a le plus de chances de s'afficher correctement ? KOReader a des problèmes connus avec les SVG utilisant des références `xlink` (glyphes via `<use>`). Préparer les variantes ci-dessous pour test manuel sur l'appareil.

## Étapes

1. **Toolchain** : télécharger la toolchain précompilée depuis les releases GitHub de `koreader/koxtoolchain` (GCC 14.x, donc C++20 OK). Ne pas compiler la toolchain soi-même (30 min+ par cible). Pas de podman/docker supposé disponible.
2. **Build natif x86** de Verovio d'abord (`cmake ../cmake && make`) pour valider le corpus et les options sans la complexité ARM.
3. **Build croisé** : fichier toolchain CMake dédié (`cmake/toolchain-<cible>.cmake`), build statique de libstdc++ si possible (`-static-libstdc++ -static-libgcc`) pour éviter les soucis de libs sur l'appareil. Stripper le binaire.
4. **Vérif** : `file` sur le binaire, `readelf -d` pour lister les dépendances dynamiques, puis exécution sous `qemu-arm` (`-L` vers le sysroot de la toolchain).
5. **Corpus de test** dans `corpus/` :
   - ABC : un air simple monophonique, un morceau à 2 voix, un avec paroles
   - MusicXML : 2 ou 3 fichiers (`.musicxml` et un `.mxl` compressé). Utiliser des exemples libres de droits (fichiers de test du dépôt Verovio s'il y en a, sinon les écrire)
6. **Génération des variantes** dans `dist/testpack/`, pour chaque fichier du corpus :
   - `a_raw.svg` : sortie Verovio par défaut
   - `b_noxlink.svg` : avec `--svg-remove-xlink`
   - `c_flat.svg` : SVG aplati, sans `<use>` ni `<defs>` (petit script Python qui inline les glyphes)
   - `d.pdf` : conversion du SVG en PDF (via `mutool` ou équivalent sur l'hôte), à titre de référence
   - Rendre chaque variante en PNG sur l'hôte (`mutool draw`) et vérifier visuellement qu'elles sont identiques
7. **Mesures** : temps de gravure sous qemu (indicatif seulement, pas représentatif de l'appareil), taille des sorties, taille binaire + ressources.
8. **Pack de test** : `dist/testpack.zip` contenant le binaire, `data/` minimal, les variantes et un script `run_on_device.sh` qui grave un fichier du corpus sur l'appareil et chronomètre (`time`). Je le copierai dans `/mnt/us/verovio-spike/` et lancerai le script depuis le terminal intégré de KOReader. Le script doit écrire ses résultats dans un fichier log (pas seulement sur stdout) et utiliser des chemins absolus.
9. **Variantes d'échelle** : pour un même morceau, générer 3 échelles (par ex. 40, 55, 70) au format 1860 x 2480, pour juger sur l'écran du Scribe la taille lisible sur un pupitre.

## Bonus (seulement si tout le reste est fait, timebox 30 min)

Squelette `verovio.koplugin/` : `_meta.lua` + `main.lua` qui, pour un fichier `.abc`, appelle le binaire via `io.popen`, écrit la sortie dans un cache et l'ouvre dans le lecteur. Vérifier les API dans le code source de KOReader (cloner `koreader/koreader`), ne pas les deviner.

## Contraintes

- Pas de plugin complet, pas d'artefacts BMAD, pas de refactor de Verovio. Patches minimaux et documentés dans `patches/`.
- Tout doit être reproductible par script : `scripts/build-native.sh`, `scripts/build-cross.sh <cible>`, `scripts/make-testpack.sh`.
- Réseau limité à GitHub et aux registres de paquets. Si un téléchargement est bloqué, le noter et passer à la suite sans contourner.
- Règle d'arrêt : si la compilation croisée échoue après 3 approches différentes, s'arrêter, documenter les erreurs et les pistes dans le rapport.
- Licence : Verovio est LGPL/GPL, le noter dans le rapport (impact sur la distribution d'un binaire avec le plugin).

## Livrables

- `RAPPORT.md` : réponse à chacune des 5 questions, mesures, problèmes rencontrés, recommandation go / no-go, et liste de ce que je dois tester à la main sur la liseuse
- `scripts/`, `cmake/`, `patches/`, `corpus/`
- `dist/testpack.zip`
- Commits atomiques sur une branche `spike/verovio`
