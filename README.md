# Drone surplace — mod ViceHook pour GTA VI

Mod 100 % original pour **ViceHook** (pile Lua, `ViceLua.asi`) : déploie
jusqu'à **4 drones armés** qui stationnent au-dessus du joueur et le
protègent — patrouille, chasse « clear all », protection en formation et
attaque au repère, le tout piloté depuis un menu clavier « Leseize » ou des
raccourcis.

## Prérequis

- GTA VI (mode histoire).
- **ViceHook 0.32.0 ou plus**, avec `ViceLua.asi` (pile mods Lua).
- ViceMenu non requis : le menu du mod est intégré.

## Installation

1. Copier le dossier `scripts/drone_leseize/` de ce pack vers le dossier
   persistent des mods Lua :
   `%LOCALAPPDATA%\vodka\mods\scripts\`
   → on doit obtenir
   `%LOCALAPPDATA%\vodka\mods\scripts\drone_leseize\main.lua` (+ `manifest.ini`).
2. Relancer le jeu.

**Désinstallation** : supprimer le dossier
`%LOCALAPPDATA%\vodka\mods\scripts\drone_leseize\`. Le mod n'écrit rien
d'autre dans le jeu.

## Commandes

| Action                               | Clavier                     | Dans le menu (manette) |
|--------------------------------------|-----------------------------|------------------------|
| Ouvrir / fermer le menu « Leseize »  | F3 par défaut (configurable)| —                      |
| Naviguer                             | Flèches Haut / Bas          | D-pad Haut / Bas       |
| Valider une entrée                   | Entrée ou Espace            | A                      |
| Fermer le menu                       | Retour                      | B                      |
| Déployer / rappeler tous             | F13                         | Oui                    |
| Balayage (patrouille)                | F14                         | Oui                    |
| Clear all (chasse totale)            | F15                         | Oui                    |

## Fonctionnalités

- **Déploiement** : jusqu'à 4 drones (modèle `dzy200`), avec un Assault
  Rifle visible sous le drone et tir à 360°.
- **Stationnement** : patrouille autour du joueur, esquive d'obstacles,
  marquage des zones.
- **Clear all** : chasse active — les drones verrouillent et poursuivent les
  cibles dans un rayon de 100 m, répartis en secteurs (N/S/E/W selon le
  nombre de drones), avec exécution rapprochée.
  ⚠️ Tue tout PNJ à vue, **civils compris**.
- **Protection (deux niveaux)** : les drones reviennent en formation au-dessus
  du joueur et le suivent partout où il va.
  - « hostiles et armés » : n'engagent que les PNJ hostiles ou portant une
    arme ;
  - « tout le monde » : engagent tout PNJ vivant à portée, hostile ou non.
  - En véhicule : les drones montent à 25 m et adaptent leur vitesse à la
    sienne.
- **Attaque au repère** : si un marker est posé sur la carte, les drones
  l'attaquent (rayon 80 m, tout PNJ, hostile ou non).
- **Cibles exclusives** : chaque drone verrouille une cible différente, quel
  que soit le mode.
- **Barre d'information** en haut à gauche : drones actifs, modes en cours,
  statut des tirs.
- **Touche d'ouverture du menu configurable** : F3 par défaut ; l'entrée
  « Touche d'ouverture du menu » du menu attribue la touche de votre choix.
  Le choix est mémorisé et survit aux redémarrages et aux mises à jour du
  mod.
- **Choix de la langue** : l'entrée « Langue du mod » du menu défile les 7
  langues disponibles (Français, English, Türkçe, Deutsch, Español,
  العربية, Русский) ; le choix est mémorisé et s'applique à **tout le mod** :
  menu, notifications et barre d'information changent immédiatement. La page
  ViceMenu reflète la langue en vigueur au chargement du mod. Le français est
  la langue par défaut.

Les modes protection et attaque au repère sont mutuellement exclusifs ;
les deux niveaux de protection se commutent à la volée.

## Configuration

Tous les réglages sont des constantes en tête de `main.lua` (`MAX_DRONES`,
`RANGE`, `ALTITUDE`, `PROTECT_CAR_ALT`, `HUNT_RADIUS`, `ENGAGE_DIST`,
`FORMATION_RADIUS`, `ZONE_RADIUS`, etc.) — modifier puis relancer le jeu.

La touche d'ouverture du menu est enregistrée dans `config.ini` (dossier du
mod, section `[menu]`, clé `open`) ; elle peut aussi s'y éditer à la main
(`open = F3`, puis relancer le jeu). La langue retenue est enregistrée dans
le même fichier (`[menu]`, clé `lang` ; codes : `fr`, `en`, `tr`, `de`,
`es`, `ar`, `ru`).

## Structure du pack

```
Drone-surplace-mod/
├── LICENSE
├── README.md
└── scripts/
    └── drone_leseize/
        ├── main.lua
        └── manifest.ini
```

## Notes techniques

- Natives utilisées : signatures vérifiées dans la base GTA VI 1.0.2.1
  (fournie avec le bundle ViceHook 0.34.0) avant usage ; les natives de
  niveau « guide » ne sont appelées qu'en `pcall` avec validation du résultat.
- Code défensif : tous les appels risqués sont protégés ; une erreur est
  signalée par une notification sans couper le reste du mod.
- Textes du mod traduits en 7 langues avec repli sur le français ; le choix
  de langue du joueur est persistant.
- Aucun asset externe (sons, images, données, noms de tiers) : mod 100 %
  original.
- Clear all et la protection « tout le monde » engagent des civils : réservés
  au mode histoire / jeu solo.

## Licence

Distribué sous licence **MIT** — voir le fichier [LICENSE](LICENSE).

## Crédits

Auteur : leseize — mod original, sans dépendance tierce.