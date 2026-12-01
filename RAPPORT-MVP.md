# Rapport : plugin KOReader "verovio", MVP

Date : 2026-12-01. Branche : `feat/plugin-mvp`.
Références de code : KOReader `fea6c1f` (koreader-base `9cd3f72`), Verovio 6.4.1 (`fbe8f46`), comme le spike.

## Résumé

- **H1 est vraie dans l'émulateur** : crengine affiche le SVG brut de Verovio, notation, titre, compositeur et paroles compris. Un défaut : les espaces des paroles sont mal rendus (mots et syllabes collés).
- **Le MVP fonctionne de bout en bout dans l'émulateur** pour les 5 extensions (`.abc`, `.musicxml`, `.mxl`, `.mei`, `.krn`), plus `.xml` par "Ouvrir avec…".
  Ce qui est couvert : appui simple, multi-pages, gravure annulable, cache, réglages, regravure à la même page.
- **Rien n'a tourné sur le Scribe ni sur un binaire ARM.** Pas de qemu dans cette session : le binaire ARM du zip est celui du spike, non réexécuté. La liste des tests sur l'appareil est en fin de rapport.
- Aucune règle d'arrêt n'a été atteinte. Écart par rapport au plan : l'émulateur n'est pas construit depuis `fea6c1f` (voir étape 0).

## Étape 0 : émulateur et H1

### Émulateur

`./kodev build` est **bloqué par le réseau**. koreader-base télécharge des sources hors GitHub, et trois hôtes indispensables sont refusés :

- `dkolf.de` (dkjson) ;
- `download.gnome.org` (glib) ;
- `www.sqlite.org` (sqlite).

Testé avec `curl` (code 000). Les URL sont dans `base/thirdparty/{dkjson,glib,sqlite}/CMakeLists.txt`. Je n'ai pas contourné avec des miroirs.

Approche retenue : le **build Linux x86_64 officiel publié sur GitHub**, `koreader-linux-x86_64-v2026.07.tar.xz` (release `v2026.07`).
- Il n'existe pas de binaire publié pour `fea6c1f`. Le code Lua diffère de `v2026.07` par 367 commits.
- Différences sur les fichiers utilisés par le plugin (`git diff v2026.07 fea6c1f`) :
  - `documentregistry.lua`, `trapper.lua`, `pluginloader.lua` : identiques ;
  - `filemanager.lua`, `credocument.lua`, `readerui.lua` : changements sans rapport (menus, EPUB CFI, `_loaded`).
- Les API et lignes citées dans le code sont celles de `fea6c1f`.

Lancement sous Xvfb, pilotage avec xdotool : `scripts/emu.sh` (start, shot, tap, key, stop). La fenêtre fait **930 x 1240** (moitié du Scribe, même ratio).

### H1 : verdict

**Vraie, avec un défaut d'espacement des paroles.**

| Capture | Constat |
|---|---|
| `docs/emulateur/h1_03_paroles_a_raw.png` | notation, titre, compositeur, paroles visibles |
| `docs/emulateur/h1_02_piano_menuet_a_raw.png` | piano 2 portées correct, titre et nom de partie visibles |
| `docs/emulateur/h1_paroles_pdf_vs_crengine.png` | en haut MuPDF sur le PDF (référence), en bas crengine : "Au clairde la", "pouré-crireun", "mona-mi" |

Cause probable du défaut, non vérifiée : crengine/LunaSVG ne respecte pas l'espace en fin de `<tspan>`, et la police de substitution (pas de Times) est plus large que les métriques Times utilisées par Verovio.
C'est lisible, mais peu soigné pour des paroles. C'est le premier candidat pour un post-traitement dans `render.lua`.

### Multi-pages : verdict

**La piste XHTML fonctionne.** Un fichier XHTML référence chaque page SVG dans un `<img>`, avec `page-break-before: always`.
- `docs/emulateur/multipage_3_pages.png` : 3 SVG donnent 3 pages ("1 / 3", "2 / 3", "3 / 3"), sans page blanche intercalaire.
- `docs/emulateur/multipage_cadre_pleine_page.png` : SVG-cadre de 1860 x 2480 avec bordure. crengine **réduit l'image pour qu'elle tienne dans la page, sans découpage**. Le ratio est conservé.
  Comme la barre d'état prend quelques dizaines de pixels, il reste une fine bande blanche à gauche et à droite.

## Choix faits

### 1. Ouverture par appui simple : obtenue

Mécanisme (`verovio.koplugin/main.lua`, en-tête) :

- `DocumentRegistry:addProvider(ext, mime, provider, 100)` (`frontend/document/documentregistry.lua:31`) pour `abc`, `musicxml`, `mxl`, `mei`, `krn`.
  `hasProvider()` devient vrai, donc le gestionnaire de fichiers montre les fichiers (`filemanager.lua:143`).
- Le fournisseur porte un champ `order`. KOReader le traite alors comme "auxiliaire" (`documentregistry.lua:91-104`), et `FileManager:openFile` appelle `self[provider.provider]:openFile(file)` (`filemanager.lua:1616-1631`).
  Ici `provider.provider = "verovio"`, le nom du module plugin (`registerModule`, `filemanager.lua:379`). Même chose depuis l'historique ou le lecteur (`filemanagerutil.lua:513`).
- Ceux qui tentent d'ouvrir le fichier comme document (CoverBrowser, Infos du livre) passent par `pcall(provider.new, ...)` (`documentregistry.lua:239`). Notre `new` lève une erreur. Effet visible : CoverBrowser affiche "(no book information: not readable by engine)". Sans gravité.
- "Ouvrir avec…" (`filemanager.lua:1499-1508`) : le plugin répond `isFileTypeSupported` seulement pour `.xml`, car le MusicXML est souvent nommé ainsi. Pour les 5 extensions enregistrées, le dialogue nous liste déjà ; répondre vrai créerait un doublon.

Avis franc : c'est un usage détourné, mais limité, du champ `order`. Il repose sur deux branches stables du code (`getProvider` et `FileManager:openFile`), et non sur un monkey-patch.
Si KOReader change cette logique, le repli est "Ouvrir avec…" + "Toujours utiliser ce moteur pour ce type de fichier", une fonction native (`DocumentRegistry:setProvider`, `documentregistry.lua`).

### 2. Multi-pages

- `verovio --all-pages -o <dir>.tmp/page.svg` (`tools/main.cpp:352-358`) produit `page_001.svg`, `page_002.svg`, etc., ou `page.svg` s'il n'y a qu'une page.
- La liste des pages est lue dans stderr, sur les lignes `Output written to …` (`tools/main.cpp:368`), puis vérifiée sur disque.
- `lib/vrv_render.lua` écrit `score.html` (XHTML, une image par page). C'est **l'interface unique "SVG vers document affichable"** demandée par l'hypothèse H1. Sa `FORMAT_VERSION` fait partie de la clé de cache.
- Le document est ouvert par `ReaderUI:showReader` (`readerui.lua:616`), ou par `ReaderUI:switchDocument` si le lecteur est déjà ouvert (`readerui.lua:969`). Le fournisseur des `.html` est crengine (`credocument.lua:1624`).

### 3. Exécution non bloquante

- `Trapper:wrap` (`trapper.lua:42`) + `Trapper:dismissableRunInSubprocess` (`trapper.lua:500`). La gravure complète (Verovio + écriture du XHTML + cache) tourne dans un fork.
- Message "Gravure en cours… (toucher pour annuler)". Toucher le message tue **le groupe de processus** (`kill(-pid, 9)`, `base/ffi/util.lua:484`, `setpgid` ligne 404), donc Verovio aussi. Vérifié avec `pgrep` : plus aucun processus après l'annulation.
- stderr de Verovio va dans `verovio.log` (dossier de cache) et dans le log KOReader (`logger.info`). En cas d'échec, il est aussi copié dans `cache/verovio/last-error.log`.
- Message à l'utilisateur seulement pour les avertissements utiles (`lib/vrv_stderr.lua`, `KNOWN`) :
  - ABC multi-voix ;
  - transposition sans armure ;
  - justification très compressée.
  Les avertissements bénins ("champ R ignoré", détails de justification) restent dans le journal. Sinon une notice apparaissait à chaque ouverture.

### 4. Cache

- Dossier : `DataStorage:getDataDir() .. "/cache/verovio/<nom>-<hash>"`, soit `/mnt/us/koreader/cache/verovio/` sur Kindle.
- Clé (`lib/vrv_cache.lua`) : chemin, taille et mtime de la source, plus largeur, hauteur, échelle, transposition, marge, version de Verovio (`bin/verovio.version`) et version du format de rendu.
  Hash : deux FNV-1a 32 bits en arithmétique pure. La clé complète est écrite dans `key.txt` et comparée à la lecture, donc pas de faux positif en cas de collision.
- Gravure dans `<dir>.tmp`, puis `mv` vers `<dir>`. Une gravure annulée ne laisse jamais d'entrée incomplète.
- Vérifié : réouverture instantanée avec un binaire ralenti par `sleep 8`, et log "Verovio: cache".
- Menu "Vider le cache des partitions". Refusé si la partition ouverte est dans le cache (le lecteur pointe sur ses fichiers).

### 5. Réglages

Menu : Outils > More tools > "Verovio (partitions)" (`sorting_hint = "more_tools"`). Réglages globaux dans `G_reader_settings["verovio"]`, validés et bornés par `lib/vrv_settings.lua` :

- **Échelle** : préréglages 100 / 115 / 130 / 150, plus "Autre…" (de 20 à 300) ;
- **Transposition** : de -12 à +12 demi-tons. Format vérifié dans Verovio : `--transpose=-3` ou `--transpose=+2`, interprété comme des demi-tons par `Transposer::IsValidSemitones` (`src/transposition.cpp:2080`). L'option est omise si la valeur vaut 0 ;
- **Marges** : une valeur pour les 4 côtés (`--page-margin-*`) ;
- **Taille de page** : `Screen:getWidth()` x `Screen:getHeight()` à l'ouverture, ce qui tient compte de la rotation.

**Un changement pendant la lecture regrave et rouvre à la même page** : `getCurrentPage()`, puis `switchDocument` avec `after_open_callback` qui envoie `GotoPage` (`readerui.lua:525`). La page est bornée au nouveau nombre de pages.
Vérifié : page 2/2, transposition +2, réouverture en 2/2 en ré majeur (`docs/emulateur/e2e_transpose_plus2_page2.png`).

### 6. Empaquetage

- `scripts/package-plugin.sh` produit `dist/verovio.koplugin.zip` (3,5 Mo zippé, 8,1 Mo décompressé, 685 fichiers dont 665 dans `data/`).
- Contenu : `_meta.lua`, `main.lua`, `lib/*.lua`, `bin/verovio`, `bin/verovio.version`, `data/`, `LICENSES/`.
- Binaire : **statique**, choisi parce que le dynamique n'a jamais pu être testé. Pris dans `build/kindlehf/` s'il existe, sinon dans `dist/testpack.zip`. Le script vérifie que c'est bien un ELF ARM.
- `scripts/package-plugin.sh --host DEST` installe le plugin avec le binaire natif x86 (pour l'émulateur).
- Au démarrage, le plugin vérifie que `bin/verovio` existe et est exécutable (il tente `chmod +x` une fois), et que `data/Bravura.xml` existe. Sinon, un message clair s'affiche à l'ouverture d'une partition, sans crash (`docs/emulateur/e2e_binaire_absent.png`).

## Ce qui marche (émulateur, binaire natif x86)

| Test | Capture |
|---|---|
| Les 5 formats + morceau long (6 pages) + ABC multi-voix | `e2e_tous_formats.png` |
| Gravure en cours, puis annulation | `e2e_gravure_en_cours.png`, `e2e_gravure_annulee.png` |
| Notice multi-voix + chemin du journal | `e2e_avertissement_multivoix.png` |
| Fichier invalide : message d'erreur + journal | `e2e_erreur_fichier_invalide.png` |
| Menu du plugin | `e2e_menu_verovio.png` |
| Transposition pendant la lecture, même page | `e2e_transpose_plus2_page2.png` |
| `.xml` via "Ouvrir avec…" | `e2e_ouvrir_avec_xml.png` |
| Vider le cache : refus depuis le lecteur, OK depuis le gestionnaire | `e2e_vider_cache_refus.png`, `e2e_vider_cache_ok.png` |

Tests unitaires : `busted` (34 tests, `spec/`). Ils couvrent la clé de cache, la ligne de commande (y compris le passage réel par `sh` avec quotes et `$`), le parsing de stderr, le XHTML, et une gravure réelle avec le Verovio natif (ignorée si absent).

```bash
scripts/build-native.sh && busted
```

busted vient du paquet Ubuntu `lua-busted` (2.2.0) : `luarocks.org` est refusé par le proxy. Lint : `luacheck` OK, à une ligne longue près dans `_meta.lua`.

## Ce qui ne marche pas, ou pas bien

1. **Espacement des paroles** sous crengine (voir H1). À traiter dans `vrv_render.lua` : remplacer les espaces de fin de `tspan` par des espaces insécables, ou aplatir le SVG. **Non tenté** (hors périmètre).
2. **Pas de regravure automatique à la rotation.** La taille est prise à l'ouverture : après une rotation, crengine réduit la page portrait. Il faut rouvrir la partition, ou changer un réglage.
3. **Après fermeture d'une partition, le gestionnaire de fichiers s'ouvre dans le dossier de cache** (dossier du dernier document), et l'historique pointe vers `score.html` du cache. Le titre affiché est correct (nom du fichier source).
   Si le cache est vidé, l'entrée d'historique devient invalide.
4. **Le cache n'est jamais purgé automatiquement** (pas de limite de taille). Un `.tmp` laissé par une annulation n'est supprimé qu'à la prochaine gravure de la même partition, avec les mêmes options.
5. **CoverBrowser** affiche "not readable by engine" sous chaque partition (voir section 1).
6. Bandes blanches latérales fines : la page SVG fait la taille de l'écran, mais crengine dispose d'un peu moins (barre d'état). Piste : soustraire la hauteur de la barre d'état. Non fait, car cette hauteur dépend des réglages de l'utilisateur.
7. **Licences** : `LICENSES/` contient la LGPL/GPL de Verovio et un NOTICE. Il manque :
   - **le texte de la SIL OFL** pour Leipzig, absent du dépôt Verovio cloné ;
   - **une licence pour le code Lua du plugin** : c'est à vous de choisir (AGPL-3.0 comme KOReader, ou compatible).

## Tests à faire sur le Scribe

Installation : dézipper `dist/verovio.koplugin.zip`, copier `verovio.koplugin/` dans `/mnt/us/koreader/plugins/`, redémarrer KOReader. Copier `corpus/` du dépôt dans `/mnt/us/partitions/`.

1. **Chargement** : Outils > More tools > "Verovio (partitions)" > "À propos / état" doit afficher "Verovio 6.4.1-fbe8f46" et "État : OK".
   Si l'état indique "n'est pas exécutable", lancer `chmod +x /mnt/us/koreader/plugins/verovio.koplugin/bin/verovio` dans le terminal KOReader et me le signaler.
2. **Liste** : les fichiers `.abc`, `.musicxml`, `.mxl`, `.mei` et `.krn` apparaissent dans le gestionnaire **sans** activer "Show unsupported files".
3. **Appui simple** sur `03_paroles.abc` :
   - le message "Gravure en cours…" s'affiche ;
   - **noter le temps** jusqu'à l'affichage ;
   - puis vérifier notation, titre et paroles, et regarder si l'espacement des paroles est aussi collé que dans `h1_paroles_pdf_vs_crengine.png`.
4. **Temps** sur `02_piano_menuet.musicxml`, `03_ode_joie_duo.mxl` et `04_long.abc` (plusieurs pages). Seuil visé : moins de 2 s par page.
5. **Cache** : fermer, rouvrir `03_paroles.abc`. L'ouverture doit être immédiate, sans message de gravure.
6. **Multi-pages** : `04_long.abc` à l'échelle 130. Feuilleter toutes les pages et vérifier qu'il n'y a ni page blanche, ni découpage, ni portée coupée entre deux pages.
7. **Annulation** : ouvrir `04_long.abc` à l'échelle 150 (cache neuf), puis toucher le message pendant la gravure. Vérifier "Gravure annulée.", puis `ps | grep verovio` dans le terminal : aucun processus ne doit rester.
8. **Réglages pendant la lecture** : sur la page 2 de `04_long.abc`, passer la transposition à -2. La partition doit être regravée et rester sur la page 2, armure changée.
   Puis passer l'échelle à 115, 130 et 150, et **noter l'échelle lisible au pupitre**.
9. **Orientation** : passer en paysage dans le gestionnaire, puis ouvrir une partition. La page doit être gravée en paysage (largeur > hauteur).
10. **ABC multi-voix** : `02_deux_voix.abc`. La notice "ABC multi-voix non supporté…" doit s'afficher.
11. **Erreur** : créer un fichier texte `x.mei` et l'ouvrir. Le message "Échec de Verovio" doit s'afficher, et `/mnt/us/koreader/cache/verovio/last-error.log` doit exister.
12. **Vider le cache** depuis le gestionnaire de fichiers. Vérifier que `/mnt/us/koreader/cache/verovio` a disparu.
13. **Place occupée** : `du -sh /mnt/us/koreader/plugins/verovio.koplugin` (665 petits fichiers sur FAT) et `du -sh /mnt/us/koreader/cache/verovio` après quelques ouvertures.
14. **Netteté e-ink** des traits de portée à 100 et à 130 (question ouverte du spike).

Remontez-moi pour chaque point OK/KO. Pour tout KO, joignez le log KOReader (`/mnt/us/koreader/crash.log`) et le `verovio.log` du dossier de cache concerné.

## Fichiers livrés

- `verovio.koplugin/` :
  - `main.lua` : colle KOReader ;
  - `lib/vrv_settings.lua`, `vrv_cmdline.lua`, `vrv_cache.lua`, `vrv_stderr.lua`, `vrv_render.lua`, `vrv_job.lua` : logique pure, testée.
- `spec/` (busted), `.busted`.
- `scripts/package-plugin.sh`, `scripts/emu.sh`.
- `corpus/abc/04_long.abc`, `corpus/mei/04_menuet.mei`, `corpus/humdrum/05_ode_joie.krn`.
- `docs/emulateur/` (captures).
- `dist/verovio.koplugin.zip`.

Note : les modules sont nommés `lib/vrv_*.lua` et non `lib/cache.lua`, etc. `PluginLoader` ajoute le dossier de **chaque** plugin à `package.path` (`pluginloader.lua:285`), et `require` met les modules en cache sous un nom global. Un `lib/render.lua` pourrait donc entrer en collision avec un autre plugin (newsdownloader a déjà `lib/handler`, `lib/xml`).
