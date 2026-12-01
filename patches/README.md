# Patches Verovio

Aucun patch n'a été nécessaire: Verovio 6.4.1 (`version-6.4.1`, fbe8f46) compile tel quel avec
GCC 14.4 de koxtoolchain `kindlehf` (2026.08). `scripts/get-verovio.sh` applique automatiquement
tout fichier `*.patch` déposé ici, si besoin à l'avenir.

Seul réglage côté build: `-Wno-psabi` pour masquer les notes ABI de GCC sur ARM
(« parameter passing for argument of type ... changed in GCC 7.1 »), sans effet sur le binaire.
