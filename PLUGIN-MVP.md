# Session 2 : plugin KOReader "verovio", MVP

## Contexte (acquis du spike, voir RAPPORT.md)

- Verovio 6.4.1 se compile sans patch pour `kindlehf`. Binaire statique de 5,0 Mo (à préférer : le dynamique n'a pas pu être testé).
- `data/` minimal : Leipzig + `Bravura.xml` + `text/` (607 Ko).
- Mise en page : `--page-width <W> --page-height <H> --scale-to-page-size --scale <S> --footer none --page-margin-* 60` donne un SVG de exactement W x H px. Échelle utile au pupitre : 100 à 130.
- Affichage : le SVG brut est cassé sous MuPDF et NanoSVG. Il est correct sous crengine + LunaSVG (le moteur par défaut pour `.svg`), mais le texte n'a pas été vérifié.
- L'ABC multi-voix n'est pas supporté par Verovio : c'est accepté, il faut le signaler à l'utilisateur.

## Hypothèse de travail

**H1 : crengine affiche correctement le SVG brut de Verovio, texte compris (titres, paroles).**

Elle n'est pas vérifiée sur l'appareil. Le code doit donc isoler l'étape "SVG vers document affichable" derrière une interface unique (`render.lua`), pour pouvoir brancher plus tard un post-traitement (SVG aplati via un patch de Verovio) sans toucher au reste.

## Étape 0 : vérifier H1 dans l'émulateur (timebox 1 h)

1. Construire l'émulateur KOReader Linux (`./kodev build`, puis lancement sous `Xvfb`). Se baser sur le commit utilisé dans le spike.
2. Ouvrir `a_raw.svg` de `03_paroles` et de `02_piano_menuet`, faire une capture d'écran, et vérifier la notation, le titre et les paroles.
3. Tester aussi le **multi-pages** (voir l'étape 2) dans l'émulateur.
4. Si l'émulateur ne se construit pas dans la timebox (réseau, dépendances), documenter le blocage et continuer avec H1 supposée vraie.
5. Si H1 est fausse, le documenter avec les captures et continuer le MVP quand même. Le rendu passe par `render.lua`, qu'on corrigera ensuite.

Les captures vont dans `docs/emulateur/`.

## Périmètre du MVP

### 1. Ouverture des fichiers

- Extensions prises en charge : `.abc`, `.musicxml`, `.mxl`, `.mei`, `.krn`.
- Cible : un **appui simple** dans le gestionnaire de fichiers ouvre la partition. Chercher dans le code de KOReader comment un plugin peut enregistrer un type de fichier (DocumentRegistry ou équivalent). Si ce n'est pas possible proprement, se replier sur "Ouvrir avec…" et le documenter.
- Ne pas deviner les API : citer le fichier et la ligne du code KOReader dans les commentaires.

### 2. Gravure et documents multi-pages

- Verovio produit un SVG par page. Il faut obtenir **un seul document** qui se feuillette normalement dans KOReader.
- Piste principale : un fichier XHTML (ou EPUB minimal) qui référence chaque page SVG en image pleine page, avec un saut de page entre les pages. Vérifier dans l'émulateur que crengine met bien chaque image à la taille de l'écran, sans marge ni découpage.
- Si cette piste échoue, documenter et proposer une alternative. Ne pas en implémenter trois.

### 3. Exécution non bloquante

- La gravure ne doit pas figer l'interface : utiliser le mécanisme de sous-processus de KOReader (chercher par exemple `runInSubProcess`, Trapper, ou ce qu'utilisent les plugins existants).
- Afficher un message "Gravure en cours…" et permettre l'annulation si l'API le permet.
- Capturer stderr de Verovio. Les avertissements (ex. multi-voix ABC) vont dans un log, avec un message court à l'utilisateur.

### 4. Cache

- Dossier : sous le répertoire de données de KOReader (`DataStorage`), pas dans le dossier du plugin.
- Clé : chemin + taille + mtime du fichier source, plus toutes les options de rendu (largeur, hauteur, échelle, transposition, version de Verovio).
- Une partition déjà gravée avec les mêmes options doit s'ouvrir sans relancer Verovio.
- Ajouter une entrée de menu "Vider le cache des partitions".

### 5. Réglages

Menu du plugin, avec réglages globaux enregistrés dans les settings KOReader :
- Échelle : préréglages 100 / 115 / 130 / 150, plus une valeur libre.
- Transposition : de -12 à +12 demi-tons (option `--transpose` de Verovio, vérifier le format attendu).
- Marges : une seule valeur appliquée aux 4 côtés.
- Taille de page = taille d'écran **au moment de l'ouverture**, en tenant compte de l'orientation.

Un changement de réglage pendant la lecture relance la gravure et rouvre le document à la même page si possible. Si c'est trop complexe, le faire seulement à la prochaine ouverture et le noter.

### 6. Empaquetage

- Arborescence : `verovio.koplugin/` avec `_meta.lua`, `main.lua`, `lib/*.lua`, `bin/verovio`, `data/`, `LICENSES/`.
- Script `scripts/package-plugin.sh` qui produit `dist/verovio.koplugin.zip` à partir des builds du spike.
- Vérifier au démarrage du plugin que le binaire est exécutable. Sinon, message clair (pas de crash).

## Hors périmètre

- Aplatissement du SVG et patch de Verovio (prévu seulement si H1 tombe).
- ABC multi-voix et abcm2ps.
- Kobo, Android et autres cibles.
- MIDI et lecture audio, annotations au stylet, demi-tournes de page.
- Réglages par fichier (seulement des réglages globaux pour le MVP).

## Tests

- Tests unitaires Lua avec `busted` (déjà utilisé par KOReader) pour le calcul de la clé de cache, la construction de la ligne de commande et le parsing de stderr.
- Si l'émulateur fonctionne : test de bout en bout manuel, captures à l'appui, pour chaque format du corpus.
- Pas de mock de KOReader complexe : isoler la logique pure dans `lib/` pour qu'elle soit testable sans l'interface.

## Contraintes

- Branche `feat/plugin-mvp`, commits atomiques.
- Réseau limité à GitHub et aux registres de paquets. Si un téléchargement est bloqué, le noter et passer à la suite sans contourner.
- Règle d'arrêt : si un point (enregistrement du type de fichier, multi-pages, sous-processus) bloque après 3 approches différentes, s'arrêter sur ce point, le documenter et passer au suivant.

## Livrables

- `verovio.koplugin/` et `dist/verovio.koplugin.zip`.
- `docs/emulateur/` avec les captures.
- `RAPPORT-MVP.md` :
  - verdict sur H1 ;
  - choix faits, avec les références au code KOReader ;
  - ce qui marche et ce qui ne marche pas ;
  - liste précise des tests à faire sur le Scribe.
