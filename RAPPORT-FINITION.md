# Rapport : finition du plugin "verovio"

Date : 2026-12-01. Branche : `feat/finition`.
Références de code : KOReader `fea6c1f`, koreader-base `9cd3f72`, crengine `a459d92` (sous-module de koreader-base à ce commit), Verovio 6.4.1 (`fbe8f46`).

## Résumé

| Section | Résultat |
|---|---|
| 1. Historique et dossier de retour | **Fait**, sans monkey-patch. Bonus (dernière page par source) fait. Une limite au démarrage, non contournable par un plugin |
| 2. Espacement des paroles | **Corrigé**, piste 2 (police aux métriques de Times), sans télécharger de police |
| 3. Purge du cache | **Fait** (100 Mo par défaut, LRU, entrée ouverte protégée, `.tmp` orphelins) |
| 4. Licences | **Fait** (AGPL-3.0-or-later, SPDX, OFL de Leipzig et Bravura, NOTICE, README) |
| 5. Question aux mainteneurs | **Rédigée**, non postée : `docs/question-koreader.md` |

- Tests : 49 tests busted (34 avant), tous verts. `luacheck` : 0 avertissement (ajout d'un `.luacheckrc` repris de KOReader).
- Aucune règle d'arrêt atteinte. Aucun téléchargement bloqué : tout venait de GitHub ou des paquets Ubuntu.
- **Rien n'a tourné sur le Scribe.** Le binaire ARM du zip est toujours celui du spike (`dist/testpack.zip`), non recompilé (aucun changement côté Verovio).
- Écart : la branche `feat/plugin-mvp` n'existe plus sur le dépôt (fusionnée dans `main` par la PR 2). `feat/finition` part donc de `main` (`6cb7998`), qui contient tout `feat/plugin-mvp` plus `FINITION.md`.

Environnement : le même qu'en session 2. Émulateur = build Linux officiel `v2026.07` (`scripts/emu.sh`), Verovio natif x86 (`scripts/build-native.sh`), busted 2.2.0 et luacheck 1.1.2 des paquets Ubuntu.

## 1. Historique et dossier de retour

### Où KOReader enregistre le document ouvert

Le lecteur ouvre `<cache>/verovio/<entrée>/score.html`. Ce chemin est enregistré à 3 endroits :

| Endroit | Code |
|---|---|
| Historique, via `ReadHistory:addItem(file)` dans `ReaderUI:init`, juste avant `ReaderReady` | `readerui.lua:511` |
| `lastfile` : recalculé à chaque écriture de l'historique (`_flush` puis `ensureLastFile`) | `readhistory.lua:89-157` |
| `lastdir` : retour au gestionnaire par `showFileManager(self.document.file)`, puis `FileManager:showFiles` écrit `lastdir` | `readerui.lua:935-940` (Home), `readermenu.lua:69-73` (icône), `readerstatus.lua:169-173` (fin de livre), `filemanager.lua:1320-1321` |

`lastfile` est lu par "Ouvrir le dernier document" (`filemanager.lua:1711-1718`, `filemanagermenu.lua:822-845`), le démarrage (`reader.lua:254-285`), l'écran de veille (`screensaver.lua:379`), etc.
Corriger l'historique suffit donc pour `lastfile`.

### Corrections, uniquement par événements

Aucun monkey-patch.

1. **`onReaderReady`** : si le document est une entrée du cache, l'entrée est retirée de l'historique (`ReadHistory:removeItemByPath`, `readhistory.lua:298`), puis la source est ajoutée en tête (`ReadHistory:addItem`, `readhistory.lua:316`).
   Cela recalcule `lastfile`. C'est le principe déjà utilisé par newsdownloader (`plugins/newsdownloader.koplugin/main.lua:1423-1433`).
2. **`onPathChanged`** : cet événement est envoyé par `FileManager:init` (`filemanager.lua:434`) et par `FileChooser:changeToPath` (`filechooser.lua:374`).
   Si le gestionnaire s'ouvre dans le cache, le plugin le redirige au tick suivant vers le dossier de la source (lu dans `source.txt` de l'entrée), curseur sur la source, et corrige `lastdir`.
   Je n'ai pas pu utiliser `ReaderUI:setLastDirForFileBrowser` (`readerui.lua:558`), parce que `onHome` et le menu passent un chemin explicite à `showFileManager`.
3. **Nettoyage unique** au premier `init` de la session : les entrées d'historique qui pointent dans le cache sont retirées (restes de la version MVP).
4. **Bonus, dernière page** : `onCloseDocument` (`readerui.lua:887`) mémorise `{page, pages}` par fichier source dans `settings/verovio.lua` (`lib/vrv_position.lua`). À l'ouverture, `after_open_callback` envoie `GotoPage`.
   Si le nombre de pages a changé (autre échelle), la position est ramenée proportionnellement. La même fonction sert à la regravure après un changement de réglage, qui bornait seulement la page auparavant.

### Vérifié dans l'émulateur

| Test | Résultat | Capture |
|---|---|---|
| Avant (code MVP) : retour au gestionnaire | dossier de cache, historique = `score.html` | `docs/emulateur/s1_avant_retour_et_historique.png` |
| Après : retour au gestionnaire | `/tmp/partitions/abc`, curseur sur `03_paroles` | `docs/emulateur/s1_apres_retour_historique_page.png` (1/3) |
| Après : historique | `03_paroles.abc` ; toucher l'entrée rouvre via le plugin (log "Verovio: cache") | idem (2/3) |
| `lastfile` / `lastdir` dans `settings.reader.lua` | `/tmp/partitions/abc/03_paroles.abc` / `/tmp/partitions/abc` | |
| "Ouvrir le dernier document" | rouvre la partition via le plugin | |
| Page 2/2, fermeture, **vidage du cache**, réouverture | regravure, puis réouverture en 2/2 | idem (3/3) |
| Historique MVP existant (entrée du cache) | retiré au démarrage ("entrées du cache retirées de l'historique : 1") | |

### Limites

- **Démarrage avec "Start with: last file"** : `reader.lua:282-285` appelle `ReaderUI:showReader(last_file)` **avant le chargement des plugins**. Pour une source `.abc`, KOReader affiche "File … is not supported.", puis ouvre le gestionnaire dans le dossier de la partition (vérifié).
  Avec le MVP, la partition se rouvrait tant que le cache existait, puisque `lastfile` pointait dans le cache. C'est donc une régression pour ce réglage, qui n'est pas celui par défaut ("file browser").
  Un plugin ne peut rien y faire : son code n'est pas encore chargé à ce moment-là. Une solution passerait par KOReader ; la question est posée dans `docs/question-koreader.md`.
- "Ouvrir le document précédent" **depuis le lecteur**, pendant la lecture d'une partition : `ReadHistory:getPreviousFile(self.document.file)` (`readhistory.lua:160-171`) saute le chemin du cache, pas la source.
  Il rouvre donc la même partition. Lu dans le code, non testé.
- Les positions sont rangées par chemin : renommer ou déplacer la source perd la position, alors que KOReader met à jour l'historique (`ReadHistory:updateItem`).

## 2. Espacement des paroles

### Cause réelle

L'hypothèse du rapport MVP ("espace en fin de `<tspan>`") était **fausse**.
Verovio place chaque syllabe dans son propre `<text x=…>`, sans espace. L'abscisse est calculée avec les métriques de Times (`data/text/Times.xml`), et le SVG déclare `font-family="Times, serif"`.

crengine dessine ces textes avec ses propres polices (`lunasvgTextToPathsHelper`, `crengine/src/lvimg.cpp:2019-2072`). Il cherche les familles du SVG, puis la police du nœud `<img>`.
Sans police "Times", c'est la police par défaut, Noto Serif, qui sert. Elle est environ 20 % plus large : mots et syllabes se touchent.

Vérification : j'ai comparé les chasses des polices aux métriques Times de Verovio (fontTools, 81 glyphes) :

| Police | Écart médian | Somme a-z |
|---|---|---|
| Noto Serif (défaut) | 10,8 % | +19,5 % |
| FreeSerif | 0,2 % | -0,7 % |

### Pistes, dans l'ordre demandé

1. `xml:space="preserve"` + `style="white-space:pre"` sur les `<text>` : **aucun effet**. Le rendu est identique, ce qui est logique puisqu'il n'y a pas d'espace dans les syllabes.
2. Police aux métriques de Times : **retenue**, dans la timebox.
   - Comment crengine choisit la police : voir ci-dessus. Il accepte aussi les polices embarquées du document (`@font-face`, paramètre `docId`), ce qui aurait permis de fournir une police sans toucher aux réglages.
   - Inutile ici : **FreeSerif** (GNU FreeFont, dérivée de Nimbus Roman, clone de Times) est livrée avec KOReader (`fonts/freefont/`) et déjà enregistrée dans crengine (`credocument.lua:119-129`, seul `urw/` est exclu).
   - Le post-traitement (`lib/vrv_render.lua`, `postprocessSvg`) met `FreeSerif` en tête de chaque `font-family` qui nomme Times. Aucune police téléchargée ni ajoutée, aucun réglage de l'utilisateur modifié. Liberation Serif n'a pas été nécessaire.
   - Contrôle : forcer `font-family="Noto Serif"` donne exactement le rendu d'origine.
3. Espaces insécables : sans objet (pas d'espace).

`FORMAT_VERSION` = `xhtml-svg-2` : les anciennes entrées du cache ne sont plus utilisées, puis sont purgées par LRU.
Tests busted : transformation (famille Times seulement, autres familles intactes, idempotence) et réécriture des pages sur disque.

Capture : `docs/emulateur/s2_paroles_avant_apres.png` (haut de page, même échelle), et `docs/emulateur/s2_03_paroles_apres_page1.png` (page entière après correction).
Après correction : "Au clair de la lune", "mon a - mi Pier-rot", "Prê-te - moi ta". Le titre et le compositeur sont aussi mieux placés.

Reste à vérifier sur le Scribe que KOReader y contient bien `fonts/freefont/FreeSerif.ttf`. Le dossier `fonts/` est commun à toutes les plateformes dans le dépôt koreader-fonts, mais je ne l'ai pas vérifié sur l'appareil.

## 3. Purge du cache

`lib/vrv_purge.lua` (logique pure + E/S avec `lfs` passé en paramètre) :

- **Taille maximale** : réglage `cache_max_mb`, 100 Mo par défaut, de 10 à 2000. Menu "Taille max. du cache : N Mo".
  Changer cette valeur ne regrave pas la partition : la purge est lancée seule. "À propos / état" affiche l'occupation.
- **Taille comptée** : blocs alloués (`blocks × 512`) quand le système de fichiers les fournit, sinon taille. Sur FAT, un fichier occupe au moins un cluster.
- **Date d'accès** : `atime.txt` est écrit dans l'entrée à chaque ouverture (gravure ou cache). Les entrées plus anciennes, sans ce fichier, prennent la date de `key.txt`.
- **Purge** : on supprime les entrées les moins récemment ouvertes jusqu'à repasser sous la limite.
  L'entrée du document ouvert est protégée. Les `.tmp` ne sont ni comptés ni supprimés par cette purge.
- **Quand** : 2 s après l'affichage (`UIManager:scheduleIn`, dans le `after_open_callback`), donc sans effet sur le temps d'ouverture.
- **`.tmp` orphelins** de plus d'une heure : supprimés une fois par session, au premier `init` du plugin (`UIManager:nextTick`).

Tests busted (8) :
- choix des entrées (ordre LRU, arrêt sous la limite) ;
- entrée ouverte protégée, même la plus ancienne ou trop grosse à elle seule ;
- `.tmp` ignorés par la purge ;
- `.tmp` orphelins (> 1 h oui, récents non) ;
- scan, purge et nettoyage réels sur disque avec LuaFileSystem.

Vérifié dans l'émulateur : limite à 10 Mo, 3 entrées factices de 6 Mo, un `.tmp` vieux de 2 h et un récent.
- Au démarrage : "dossiers .tmp orphelins supprimés : 1", le récent est gardé.
- 2 s après l'ouverture de `03_paroles` : "purge du cache, 2 entrée(s) supprimée(s), reste 6036 Kio". Les deux plus anciennes sont parties, l'entrée ouverte est restée.

Capture du menu : `docs/emulateur/s3_menu_taille_cache.png`.

Au passage, "À propos" affichait "Verovio Verovio 6.4.1…" : le doublon est corrigé.

## 4. Licences

- `LICENSE` (texte complet de l'AGPL-3.0, identique au `COPYING` de KOReader) à la racine et dans `verovio.koplugin/`.
- `SPDX-License-Identifier: AGPL-3.0-or-later` dans tous les fichiers Lua du plugin et des specs, dans `scripts/`, `device/`, `tools/hostrender/`, `cmake/`, `.busted` et `.luacheckrc`.
- `verovio.koplugin/LICENSES/`, désormais versionné et copié tel quel par `package-plugin.sh` :
  - `GPL-3.0-verovio-COPYING.txt`, `LGPL-3.0-verovio-COPYING.LESSER.txt` (Verovio) ;
  - `OFL-1.1-Leipzig.txt` : `LICENSE.txt` du dépôt **rism-digital/leipzig** (commit `a8838c6`). Le dépôt était accessible ;
  - `OFL-1.1-Bravura.txt` : `LICENSE.txt` de **steinbergmedia/bravura** (`37b1943`). Même licence (OFL 1.1), mais un autre titulaire et un autre nom réservé, donc un texte séparé ;
  - `THIRD-PARTY-verovio.txt` : notices des bibliothèques compilées dans le binaire, que je n'avais pas relevées au spike.
    - pugixml, jsonxx, miniz-cpp, tuning-library : MIT ;
    - miniz : Unlicense ;
    - humlib, midifile : BSD-2-Clause. Textes pris dans leurs dépôts GitHub, car les en-têtes de midifile dans Verovio n'en ont pas ;
    - crc : domaine public.
    Les licences MIT et BSD exigent de reproduire la notice avec le binaire.
- `verovio.koplugin/NOTICE` : chaque composant avec version, licence et URL des sources.
  - Verovio 6.4.1, commit `fbe8f4695ab0…`, avec la mention "aucun patch".
  - Le binaire étant **statique**, il contient aussi la glibc 2.20 (LGPL-2.1-or-later ; la LGPL-3.0 fournie s'applique par l'option "or later") et libstdc++/libgcc de GCC 14.4.0 (GCC Runtime Library Exception).
  - FreeSerif est mentionnée comme utilisée mais non distribuée.
- `verovio.koplugin/README.md` : fonctions, installation sur Kindle, formats, limites (ABC multi-voix, rotation, démarrage sur le dernier fichier), licences.

Points d'attention, non résolus (pas de mon ressort) :
- `data/Bravura.xml` est généré par le projet Verovio à partir de Bravura et porte le nom réservé "Bravura". C'est une situation en amont (Verovio la distribue ainsi), et le fichier est redistribué sans modification.
- Pour la LGPL et le binaire statique : l'utilisateur peut relier avec une autre glibc en recompilant Verovio depuis ses sources (scripts du dépôt). Je pense que cela suffit, mais ce n'est pas un avis juridique.

## 5. Question aux mainteneurs

`docs/question-koreader.md`, en anglais, non postée. Elle contient :
- le besoin ;
- le mécanisme (`addProvider` + `order`, avec `documentregistry.lua:31/55/63-85/239`, `filemanager.lua:143/1616-1638`, `filemanagerutil.lua:499-522`) ;
- la question principale : usage acceptable ou API prévue ;
- une question liée : le démarrage sur le dernier fichier, vu en section 1.

## Ce qui reste

1. Tout le volet appareil : temps de gravure, rendu, FreeSerif présente, purge sur FAT (liste ci-dessous).
2. Démarrage avec "Start with: last file" sur une partition : dépend de KOReader (section 1).
3. "Ouvrir le document précédent" depuis le lecteur rouvre la partition courante (section 1, non testé).
4. Hors périmètre, inchangé :
   - pas de regravure automatique à la rotation ;
   - bandes blanches latérales ;
   - "not readable by engine" dans CoverBrowser ;
   - aucune optimisation de performance.
5. Le binaire ARM n'a pas été recompilé dans cette session : c'est toujours celui du spike, statique, que `package-plugin.sh` prend dans `dist/testpack.zip`.

## Tests à faire sur le Scribe

Liste de `RAPPORT-MVP.md` mise à jour (points 3, 12 et 13) et complétée (points 15 à 19).

Installation :
- dézipper `dist/verovio.koplugin.zip`, copier `verovio.koplugin/` dans `/mnt/us/koreader/plugins/` (**remplacer** l'ancien dossier), redémarrer KOReader ;
- copier `corpus/` du dépôt dans `/mnt/us/partitions/`.

1. **Chargement** : Outils > More tools > "Verovio (partitions)" > "À propos / état" doit afficher "Verovio 6.4.1-fbe8f46", "État : OK" et une ligne "Occupé : … Mo sur 100 Mo".
   Si l'état indique "n'est pas exécutable", lancer `chmod +x /mnt/us/koreader/plugins/verovio.koplugin/bin/verovio` dans le terminal KOReader et me le signaler.
2. **Liste** : les fichiers `.abc`, `.musicxml`, `.mxl`, `.mei` et `.krn` apparaissent dans le gestionnaire **sans** activer "Show unsupported files".
3. **Appui simple** sur `03_paroles.abc` :
   - le message "Gravure en cours…" s'affiche ;
   - **noter le temps** jusqu'à l'affichage ;
   - vérifier notation, titre et paroles ;
   - **les paroles doivent être espacées comme dans `docs/emulateur/s2_paroles_avant_apres.png` (bas)** : "Au clair de la lune", "mon a - mi". Si elles sont collées, lancer `ls /mnt/us/koreader/fonts/freefont/` et m'envoyer le résultat.
4. **Temps** sur `02_piano_menuet.musicxml`, `03_ode_joie_duo.mxl` et `04_long.abc` (plusieurs pages). Seuil visé : moins de 2 s par page.
5. **Cache** : fermer, rouvrir `03_paroles.abc`. L'ouverture doit être immédiate, sans message de gravure.
6. **Multi-pages** : `04_long.abc` à l'échelle 130. Feuilleter toutes les pages et vérifier qu'il n'y a ni page blanche, ni découpage, ni portée coupée entre deux pages.
7. **Annulation** : ouvrir `04_long.abc` à l'échelle 150 (cache neuf), puis toucher le message pendant la gravure. Vérifier "Gravure annulée.", puis `ps | grep verovio` dans le terminal : aucun processus ne doit rester.
8. **Réglages pendant la lecture** : sur la page 2 de `04_long.abc`, passer la transposition à -2. La partition doit être regravée et rester sur la page 2, armure changée.
   Puis passer l'échelle à 115, 130 et 150 : la page doit rester à la même position relative. **Noter l'échelle lisible au pupitre.**
9. **Orientation** : passer en paysage dans le gestionnaire, puis ouvrir une partition. La page doit être gravée en paysage (largeur > hauteur).
10. **ABC multi-voix** : `02_deux_voix.abc`. La notice "ABC multi-voix non supporté…" doit s'afficher.
11. **Erreur** : créer un fichier texte `x.mei` et l'ouvrir. Le message "Échec de Verovio" doit s'afficher, et `/mnt/us/koreader/cache/verovio/last-error.log` doit exister.
12. **Vider le cache** depuis le gestionnaire de fichiers : `/mnt/us/koreader/cache/verovio` doit avoir disparu.
    Depuis le lecteur, le vidage doit être refusé ("Fermez d'abord la partition ouverte").
13. **Place occupée** :
    - `du -sh /mnt/us/koreader/plugins/verovio.koplugin` (665 petits fichiers sur FAT) ;
    - `du -sh /mnt/us/koreader/cache/verovio` après quelques ouvertures ;
    - comparer avec la ligne "Occupé" de "À propos / état". Elles doivent être proches, puisque le plugin compte les blocs alloués.
14. **Netteté e-ink** des traits de portée à 100 et à 130 (question ouverte du spike).
15. **Retour au gestionnaire** : ouvrir `03_paroles.abc`, puis revenir au gestionnaire (icône du menu haut, ou touche Accueil).
    Le gestionnaire doit s'ouvrir dans `/mnt/us/partitions/abc`, curseur sur `03_paroles`, et **pas** dans `koreader/cache/verovio/…`.
16. **Historique** : il doit montrer `03_paroles.abc`, aucun `score.html`. Toucher l'entrée doit rouvrir la partition. Même chose avec Menu > "Open last document".
17. **Dernière page** : aller en page 2 de `04_long.abc`, fermer, vider le cache (point 12), rouvrir `04_long.abc`. Après la regravure, on doit revenir en page 2.
18. **Purge** : régler "Taille max. du cache" à 10 Mo, puis ouvrir plusieurs partitions à des échelles différentes. Ensuite :
    - `du -sh /mnt/us/koreader/cache/verovio` doit rester autour de 10 Mo au plus, sauf si la partition ouverte seule dépasse ;
    - la partition ouverte ne doit jamais disparaître ;
    - remettre 100 Mo ensuite.
19. **Démarrage sur le dernier fichier** (limite connue, pour confirmer) : régler "Start with" sur "last file", ouvrir une partition, quitter KOReader et le relancer.
    Attendu : "File … is not supported.", puis le gestionnaire dans le dossier de la partition, sans plantage.

Remontez-moi pour chaque point OK/KO. Pour tout KO, joignez le log KOReader (`/mnt/us/koreader/crash.log`) et le `verovio.log` du dossier de cache concerné.

## Fichiers modifiés ou ajoutés

- `verovio.koplugin/main.lua` :
  - historique, `lastdir`, positions (section 1) ;
  - purge et menu (section 3).
- `verovio.koplugin/lib/` :
  - `vrv_position.lua` (nouveau) ;
  - `vrv_purge.lua` (nouveau) ;
  - `vrv_cache.lua` : `entryDir`, `isInside` ;
  - `vrv_render.lua` : `postprocessSvg`, `FORMAT_VERSION` ;
  - `vrv_settings.lua` : `cache_max_mb`.
- `verovio.koplugin/` : `LICENSE`, `LICENSES/`, `NOTICE`, `README.md` ; `_meta.lua` sans le champ `name`, déprécié (`pluginloader.lua:259`).
- `spec/` : `vrv_position_spec.lua`, `vrv_purge_spec.lua` (nouveaux), compléments dans `vrv_cache`, `vrv_render` et `vrv_settings`.
- `LICENSE`, `.luacheckrc`, en-têtes SPDX, `scripts/package-plugin.sh`.
- `docs/emulateur/s1_*`, `s2_*`, `s3_*` ; `docs/question-koreader.md`.
- `dist/verovio.koplugin.zip` : 3,5 Mo zippé, 692 fichiers dont 668 dans `data/`, binaire ARM statique.

Reproduction :

```bash
scripts/build-native.sh && busted && luacheck .
```

```bash
scripts/package-plugin.sh
```
