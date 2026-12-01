# Rapport du spike : Verovio sur Kindle Scribe (KOReader)

Date : 2026-12-01. Branche : `spike/verovio`.
Versions : Verovio **6.4.1** (tag `version-6.4.1`, fbe8f46), koxtoolchain **2026.08** `kindlehf` (GCC 14.4.0, glibc 2.20),
KOReader `fea6c1f` et koreader-base `9cd3f72` (lus pour les API et les versions des moteurs SVG).

## Verdict : GO technique, sous 3 conditions

La compilation, le poids et la gravure sont validés. L'affichage dans KOReader est faisable, mais **pas avec le SVG brut de Verovio** :
il faut un post-traitement (`c_flat`). Ce qui reste à valider sur l'appareil : le temps de gravure réel et le rendu du texte (titres, paroles) par crengine.

Conditions :
1. **Afficher un SVG aplati** (`c_flat`), ou laisser crengine/LunaSVG afficher le brut (validé sur PC, à confirmer sur l'appareil). Le SVG brut est **cassé** dans MuPDF et dans NanoSVG.
2. **Temps de gravure acceptable sur l'appareil** (inconnu : qemu n'est pas représentatif). À mesurer avec `run_on_device.sh`.
3. **Accepter que l'ABC multi-voix ne soit pas supporté** par Verovio. Pour ce cas, passer par MusicXML, MEI ou Humdrum.

## 1. Compilation

**Oui, sans aucun patch** (`patches/README.md`). Premier essai réussi, la règle d'arrêt n'a pas été approchée.

- Toolchain : `https://github.com/koreader/koxtoolchain/releases/download/2026.08/kindlehf.tar.zst` (96 Mo), téléchargée par `scripts/get-toolchain.sh`.
  Les releases ne sont pas visibles par l'API GitHub depuis cette session (403). Le nom de l'asset vient du workflow `.github/workflows/toolchain.yml` du dépôt (`${{ matrix.tc }}.tar.zst`).
- `cmake/toolchain-kindlehf.cmake` : `-march=armv7-a -mtune=cortex-a7 -mfpu=neon -mfloat-abi=hard -mthumb`,
  `-static-libstdc++ -static-libgcc -Wl,--gc-sections`, build `MinSizeRel` (`-Os`) + `-ffunction-sections -fdata-sections`.
- Seul réglage : `-Wno-psabi`, pour masquer des notes ABI de GCC sans effet sur le binaire.
- Durée : build natif 6 min 11 s, build croisé 5 min 27 s (4 cœurs).

Vérifications (`file`, `readelf`) sur `build/kindlehf/verovio.stripped` :

| | |
|---|---|
| `file` | ELF 32-bit LSB executable, ARM, EABI5, dynamically linked, interpreter `/lib/ld-linux-armhf.so.3`, for GNU/Linux 4.1.0, stripped |
| `NEEDED` | `libm.so.6`, `libc.so.6`, `ld-linux-armhf.so.3` (aucune libstdc++/libgcc_s) |
| Attributs | `Tag_CPU_arch: v7`, `VFPv3`, `NEONv1`, `Tag_ABI_VFP_args: VFP registers` (hard-float) |
| Symboles glibc | max `GLIBC_2.18` (le sysroot fournit glibc 2.20) |

**Problème rencontré : le binaire dynamique ne démarre pas sous qemu-arm 8.2.2.**
Erreur : `Inconsistency detected by ld.so: do-rel.h: 116: elf_dynamic_do_Rel: Assertion ... failed!`.
Un `hello world` dynamique compilé avec la même toolchain échoue de la même façon. La version statique (`-static`) fonctionne.
Ce n'est donc pas lié à Verovio. L'échec survient avant tout appel système `open` (vu avec `qemu-arm -strace`).
**Hypothèse non vérifiée** : le vDSO que qemu fournit aux invités ARM depuis la 8.1 n'est pas accepté par le `ld.so` de glibc 2.20.
Contournement côté hôte : `build-cross.sh` produit aussi `verovio-static` (re-link des mêmes objets en `-static`). C'est lui qui sert aux tests qemu.
**Les deux binaires sont dans le pack** : le dynamique n'a pas pu être exécuté ici, il doit être testé sur l'appareil.

## 2. Poids

| Élément | Taille |
|---|---|
| `verovio` ARM strippé (dynamique, libstdc++ statique) | **4,4 Mo** (4 584 896 octets) |
| `verovio-static` ARM strippé | 5,0 Mo (5 271 888 octets) |
| `verovio` ARM non strippé | 7,2 Mo |
| (référence) natif x86_64 non strippé | 17,4 Mo |
| `data/` complet du dépôt | 2,67 Mo réels, 12 Mo sur disque (5 polices SMuFL) |
| **`data/` minimal (Leipzig seul)** | **607 Ko réels, 665 fichiers** (376 Ko zippé) |

Contenu de `data/` minimal (testé : le rendu est identique au pixel près au `data/` complet, hormis le logo de pied de page, inutile avec `--footer none`) :
- `Leipzig/` (658 glyphes), `Leipzig.xml`, `Leipzig.css` : police par défaut.
- `Bravura.xml` : **obligatoire**. `Resources::InitFonts()` charge Bravura en dur pour construire la table code vers nom (`src/resources.cpp:66-67`). Le dossier `Bravura/` (3,5 Mo) n'est pas nécessaire.
- `text/` : métriques Times (`Times.xml` obligatoire, `src/resources.cpp:81-90`).
- Retirables : `Bravura/`, `Leland*`, `Petaluma*`, `Gootville*`, `Liberation.css`, `footer.svg`, `tuning-glyphnames.json`.
  Ce dernier sert seulement aux tablatures avec accordage personnalisé (`src/customtuning.cpp:55`).

Point d'attention : 665 petits fichiers sur la partition FAT de `/mnt/us`, c'est un cluster par fichier. L'occupation réelle peut dépasser largement 607 Ko.
Piste pour la suite (non testée) : Verovio sait charger une police depuis un zip (`Resources::LoadFont(..., ZipFileReader*)`, `src/resources.cpp:322`).

## 3. Exécution sous qemu-arm

**Oui.** Le binaire ARM (statique, sous qemu) grave tout le corpus ABC et MusicXML/MXL.
Sa sortie est **identique au pixel près** à celle du build natif x86 (comparaison rsvg).

Temps de gravure (qemu-arm sur Xeon 2,1 GHz, **indicatif seulement**, non représentatif de l'appareil) :

| Fichier | qemu (ms) | natif x86 (ms) |
|---|---|---|
| 01_air_simple.abc | 442 | ~20 |
| 01_ode_joie.musicxml | 419 | ~20 |
| 02_deux_voix.abc | 409 | ~20 |
| 02_piano_menuet.musicxml | 508 | 18 |
| 03_ode_joie_duo.mxl | 528 | ~23 |
| 03_paroles.abc | 392 | ~23 |

`--version` seul prend 96 ms sous qemu. Le reste (~300 à 400 ms) correspond au chargement des polices et à la gravure.
Le corpus est court (8 à 16 mesures). Un morceau de plusieurs pages coûtera nettement plus : à mesurer sur l'appareil.

**Limitation fonctionnelle trouvée : l'import ABC de Verovio ne gère pas le multi-voix.**
`case 'V': LogWarning("ABC import: Multi-voice music is not supported")` (`src/ioabc.cpp:1215`).
Résultat sur `02_deux_voix.abc` : les deux voix sont mises bout à bout sur une seule portée, sans erreur bloquante (voir `dist/testpack/png/02_deux_voix__c_flat_mupdf.png`).
Autres avertissements ABC : champ `R:` ignoré, tempo `Q:` partiellement supporté.
MusicXML (piano 2 portées et 2 voix, duo 2 parties, `.mxl` compressé) : correct.

## 4. Mise en page adaptée à l'écran

Avec `--page-width 1860 --page-height 2480 --scale-to-page-size --scale S --footer none --page-margin-* 60` :
le SVG produit fait exactement **1860 x 2480 px**, quelle que soit l'échelle (vérifié pour 40, 55, 70, 100 et 120).

Rapport pixels / unités Verovio (mesuré) :
- **px SVG = unités Verovio x S / 100**. Sans `--scale-to-page-size`, `--page-width 1860 --scale 55` donne un SVG de 1024 px de large.
  Il faut alors passer `--page-width = 1860 x 100 / S` : c'est exactement ce que fait `--scale-to-page-size`.
- Le `<svg class="definition-scale">` interne a un `viewBox` en dixièmes d'unité (x10).
- Interligne de portée = 2 x `--unit` (9 par défaut) = **18 unités, soit 18 x S / 100 px**. À 300 ppi, il y a 11,81 px/mm.

| `--scale` | interligne (px) | hauteur de portée (px) | hauteur de portée (mm à 300 ppi) |
|---|---|---|---|
| 40 | 7,2 | 28,8 | 2,4 |
| 55 | 9,9 | 39,6 | 3,4 |
| 70 | 12,6 | 50,4 | 4,3 |
| 100 | 18,0 | 72,0 | 6,1 |
| 120 | 21,6 | 86,4 | 7,3 |

**Avis franc** : les échelles 40/55/70 proposées dans SPIKE.md sont **trop petites** pour un pupitre sur un écran 300 ppi.
Une partie imprimée standard a une portée d'environ 7 mm (ordre de grandeur des tailles rastrales usuelles, cf. E. Gould, *Behind Bars*, 2011, section sur les tailles de portée).
J'ai donc ajouté 100 et 120 au pack. Pour un pupitre, viser **100 à 130**, à juger sur l'appareil (`docs/echelles.png`).

![échelles](docs/echelles.png)

## 5. Affichage dans KOReader

### Ce que fait KOReader (lu dans le code, pas deviné)

KOReader contient **3 moteurs SVG** différents :

| Chemin | Moteur | Source |
|---|---|---|
| Ouvrir un `.svg` comme document (défaut) | **crengine + LunaSVG v2.3.9** (patché, texte via les polices crengine) | `credocument.lua:1641` priorité 90 ; `koreader-base/thirdparty/lunasvg/CMakeLists.txt:23` |
| Ouvrir un `.svg` avec "Ouvrir avec… MuPDF", ou un `.pdf` | **MuPDF 1.28.7** | `pdfdocument.lua:412` priorité 80 ; `koreader-base/thirdparty/mupdf/CMakeLists.txt:136` |
| Visionneuse d'images (`RenderImage:renderSVGImageFile`) | **NanoSVG** ea6a6ac | `frontend/ui/renderimage.lua:349` |

Ces trois moteurs ont été compilés sur l'hôte, aux mêmes versions (`scripts/build-hostrender.sh`, `tools/hostrender/`), puis chaque variante a été rendue avec chacun d'eux.

### Résultats (03_paroles, haut de page ; tous les morceaux dans `dist/testpack/png/compare.txt`)

![moteurs](docs/moteurs_svg.png)

| Variante | MuPDF 1.28.7 | LunaSVG (crengine) | NanoSVG |
|---|---|---|---|
| `a_raw.svg` | **cassé** : page zoomée x10, seuls quelques glyphes géants | **OK** (notation) | **cassé** : pas de `<use>`, que des points |
| `b_noxlink.svg` | **cassé** (idem a) | **OK** | **cassé** (idem a) |
| `c_flat.svg` | **OK**, texte compris | **OK** (notation) | **OK sans texte** |
| `d.pdf` | **OK** | n/a | n/a |

Pourcentage de pixels différents de la référence (natif + rsvg) : `a_raw`/`b_noxlink` sous MuPDF 2,3 à 7,7 %, sous NanoSVG 2,1 à 4,2 %.
`c_flat` reste à 1,1 % maximum : l'écart résiduel vient du texte (polices différentes, ou absent).

Causes identifiées :
- **MuPDF** (1.23 comme 1.28.7) ignore le `viewBox` du `<svg>` imbriqué sans `width`/`height` que Verovio génère (`<svg class="definition-scale" viewBox="0 0 18600 24800">`).
  `--svg-view-box` ne change rien, car il n'agit que sur la racine. Ce n'est **pas** un problème de `xlink`.
- **NanoSVG** ne connaît ni `<use>` ni `<text>` (le parseur ne traite que `g`, `path`, `rect`, `circle`, etc., `nanosvg.h` vers la ligne 2790 à 2830).
  Il ignore aussi le CSS : les traits (portées, hampes) sont définis par `stroke:currentColor` dans un `<style>`.
  Les `g.placeholder`, masqués seulement par CSS, apparaissent en points parasites.
- `--svg-remove-xlink` (variante b) **n'apporte rien** sur aucun des trois moteurs.
- **LunaSVG** (sur PC) rend `a_raw` correctement. Le texte n'y apparaît pas, car le rendu hôte n'a pas le callback texte que crengine fournit (`xtended/xlunasvg.h`). **À vérifier sur l'appareil.**

`scripts/svg-flatten.py` (variante `c_flat`) corrige tout cela :
- inline des glyphes `<use>` ;
- suppression de `<defs>` ;
- `<svg>` imbriqué transformé en `<g transform="scale()">` ;
- `stroke` explicite ;
- suppression des placeholders.

Coût : +15 à +35 % de taille (ex. 77 Ko vers 103 Ko).

### Recommandation pour le plugin

1. Court terme : ouvrir le SVG de Verovio **via crengine** (le défaut pour `.svg`), si le test sur l'appareil confirme que titres et paroles s'affichent.
2. Plus robuste : aplatir le SVG avant affichage. Python n'est pas disponible sur la liseuse : il faut réécrire `svg-flatten.py` en Lua (~80 lignes, manipulation de texte simple), ou patcher la sortie SVG de Verovio.
   Cela permet ensuite d'utiliser MuPDF, plus rapide et avec un meilleur zoom/recadrage, ou une conversion en PDF.

## Licence

- Verovio : **LGPL-3.0** (`COPYING.LESSER` + `COPYING`, `codemeta.json`). Polices SMuFL (Leipzig, Bravura) : **SIL OFL**.
- Impact :
  - Distribuer le binaire `verovio` avec le plugin est permis. Il faut fournir le texte des licences, indiquer la version et l'URL des sources, et pouvoir fournir les sources correspondantes (y compris des éventuels patches).
  - Le plugin appelle un exécutable séparé via `io.popen`, sans lien dynamique ou statique avec le code Lua. La LGPL n'impose donc rien au code du plugin.
  - KOReader est lui-même AGPL-3.0. Un plugin destiné à KOReader sera de toute façon publié sous une licence compatible.
  - Le pack inclut `licenses/` (COPYING, COPYING.LESSER, NOTICE).
- Le `libstdc++` lié statiquement relève de la GCC Runtime Library Exception : pas de contrainte supplémentaire.

## Mesures (récapitulatif)

- Binaire : 4,4 Mo (dynamique) ou 5,0 Mo (statique). `data/` : 607 Ko. Pack complet : `dist/testpack.zip` = 11,5 Mo (bins, data, plugin, variantes, PNG de contrôle).
- SVG par page (1860x2480, échelle 100) : 46 à 78 Ko bruts, 56 à 103 Ko aplatis. PDF : 87 à 117 Ko.
- Temps qemu : 390 à 530 ms par fichier, dont 96 ms de démarrage (indicatif).
- Détail par fichier : `dist/testpack/measures.csv`.

## Problèmes rencontrés

1. API GitHub (releases koxtoolchain) refusée depuis la session (403). Nom de l'asset déduit du workflow, téléchargement direct OK.
2. qemu-arm 8.2 et `ld.so` glibc 2.20 : le binaire dynamique ne démarre pas sous qemu. Contourné par un binaire statique pour les tests.
3. Le corpus de test officiel de Verovio n'est pas dans le dépôt (aucun `.abc`/`.mxl`/`.musicxml`). Corpus écrit à la main, airs du domaine public : `corpus/abc/`, et `scripts/gen-musicxml.py` pour les MusicXML.
   Les MusicXML sont valides et se gravent, mais leur exactitude musicale n'a pas été soignée (basse du menuet approximative). Sans importance pour ce spike.
4. Rendu MuPDF et NanoSVG du SVG brut (voir question 5).
5. ABC multi-voix non supporté (voir question 3).

## À tester à la main sur la liseuse

Installation : dézipper `dist/testpack.zip` et copier le dossier `testpack/` vers `/mnt/us/verovio-spike/`.

1. **Lancer** `sh /mnt/us/verovio-spike/run_on_device.sh` dans le terminal KOReader, puis me renvoyer `/mnt/us/verovio-spike/results/run_*.log`. Il contient :
   - CPU, glibc et `ldd` ;
   - le temps à froid puis à chaud, et la RSS max (indicative) ;
   - les mêmes mesures pour le binaire statique, puis 5 échelles.
2. **Le binaire dynamique démarre-t-il ?** Lignes `RESULT bin=verovio ... rc=0`. Si `rc` est différent de 0 pour `verovio` mais vaut 0 pour `verovio-static`, garder le statique.
3. **Temps** : `wall_ms` pour `03_ode_joie_duo` (2 parties) et `02_piano_menuet`. Seuil indicatif pour une bonne expérience : moins de 2 s par page.
4. **Affichage**, depuis le gestionnaire de fichiers, pour `variants/03_paroles/` puis `variants/02_piano_menuet/` :
   - `a_raw.svg` ouvert normalement (crengine) : notation correcte ? **titre et paroles visibles ?**
   - `a_raw.svg` avec appui long, "Ouvrir avec…", MuPDF : je prédis une page cassée (zoom x10). À confirmer.
   - `c_flat.svg` en crengine **et** en MuPDF : correct dans les deux cas ?
   - `d.pdf` : correct (référence).
   - Le même `c_flat.svg` ouvert comme image (si un chemin y mène, par exemple une couverture ou la visionneuse d'images) : notation sans texte attendue.
5. **Échelle** : ouvrir `scales/menuet_s{40,55,70,100,120}.pdf` et noter l'échelle lisible au pupitre (distance de jeu). Le PDF sert ici à juger la taille indépendamment du moteur SVG.
6. **Netteté e-ink** : traits de portée fins (`stroke-width` 13 unités = 1,3 px à l'échelle 100). Sont-ils nets ou grisés/irréguliers ? Comparer les échelles 100 et 120.
7. **Place occupée** sur `/mnt/us` par `data/` (665 fichiers) : `du -sh /mnt/us/verovio-spike/data`.
8. **Plugin (bonus, facultatif)** :
   - copier `verovio.koplugin/` vers `/mnt/us/koreader/plugins/` et redémarrer KOReader ;
   - activer "Show unsupported files" (gestionnaire de fichiers, `filemanagermenu.lua:154`) ;
   - appui long sur `corpus/03_paroles.abc`, "Ouvrir avec…", "Verovio (partitions)".
   Limites : première page seulement, `io.popen` bloquant, pas d'aplatissement.

## Arborescence livrée

- `scripts/` :
  - `get-toolchain.sh`, `get-verovio.sh` : récupération des dépendances ;
  - `build-native.sh`, `build-cross.sh [kindlehf]` : builds ;
  - `build-hostrender.sh` : moteurs SVG de KOReader sur l'hôte ;
  - `make-testpack.sh` : pack de test ;
  - `svg-flatten.py`, `compare-png.py`, `gen-musicxml.py`.
- `cmake/toolchain-kindlehf.cmake`
- `patches/` (vide, voir README)
- `corpus/`
- `device/run_on_device.sh`
- `tools/hostrender/`
- `verovio.koplugin/` (bonus)
- `docs/` (planches)
- `dist/testpack.zip`

Reproduction complète, environ 15 min sur 4 cœurs :

```bash
scripts/build-native.sh && scripts/build-cross.sh kindlehf && scripts/build-hostrender.sh && scripts/make-testpack.sh
```

Prérequis hôte : `cmake`, `g++`, `qemu-user`, `mupdf-tools`, `librsvg2-bin`, `lzip`, `zstd`, Python 3 avec Pillow.
