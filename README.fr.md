# Starseed

> [English version](README.md)

[![Tests](https://github.com/matguitarist/starseed/actions/workflows/tests.yml/badge.svg)](https://github.com/matguitarist/starseed/actions/workflows/tests.yml)

*Un gestionnaire de mods pour Stardew Valley sur macOS.*

Installez, mettez à jour et organisez vos mods Stardew Valley sur Mac : parcourez Nexus Mods, installez des mods et des collections entières, gardez un profil pour chaque façon de jouer et trouvez vite ce qui pose problème lorsque le jeu se comporte mal.

**[Télécharger Starseed pour Mac](https://github.com/matguitarist/starseed/releases/latest/download/Starseed.dmg)** (macOS 14 Sonoma ou plus récent)

![Liste des mods installés dans Starseed avec les détails de Stardew Valley Expanded](docs/screenshots/installed.webp)

## Installation

Ouvrez l’image disque et glissez **Starseed** dans **Applications**. Starseed est signé avec un identifiant Apple Developer ID et notarié par Apple ; il s’ouvre comme n’importe quelle app et se met à jour automatiquement.

## Bien démarrer

Au premier lancement, un assistant de configuration vous prépare en une minute environ :

1. **Votre jeu :** Starseed repère Stardew Valley depuis Steam (dans n’importe quelle bibliothèque Steam), GOG ou le Mac App Store. Si votre copie est ailleurs, sélectionnez-la.
2. **SMAPI :** les mods passent par SMAPI, le chargeur de mods de Stardew Valley. Un clic l’installe avec l’installeur officiel.
3. **Dossier Mods :** le dossier `Mods` à côté du jeu. Les mods déjà installés sont conservés.
4. **Nexus Mods** (facultatif) : pour télécharger des mods dans l’app, collez votre clé API personnelle ; l’assistant ouvre la page où la trouver. La navigation fonctionne sans clé.
   - Les comptes *Premium* téléchargent directement.
   - Les comptes *gratuits* cliquent une fois sur **Slow download** par mod dans la page Nexus ouverte dans Starseed, puis le mod s’installe tout seul.
5. Cliquez sur **Jouer**.

Vous pouvez relancer l’assistant depuis **Aide → Assistant de configuration…** et consulter tout le guide dans **Aide → Aide de Starseed** (`⌘?`).

## Visite rapide

**Prêt en une minute.** L’assistant trouve votre jeu (Steam, GOG ou Mac App Store), installe SMAPI, choisit le dossier Mods et connecte votre compte Nexus.

![Page d’accueil de l’assistant de configuration](docs/screenshots/setup.webp)

**Un profil pour chaque partie.** Un profil mémorise quels mods sont actifs (grosse extension, ferme quasi originale, collection). Changez de profil en un clic sans rien supprimer ; chaque ferme se souvient de son profil.

![Profil actif créé à partir d’une collection Nexus](docs/screenshots/profile.webp)

**Parcourir et installer depuis Nexus.** Cherchez ou explorez les mods populaires, voyez leurs prérequis et installez-les ensemble. Les mises à jour apparaissent dans la liste avec les notes de version.

![Navigation dans les mods Stardew Valley sur Nexus](docs/screenshots/browse.webp)

**Installer des collections complètes.** Les collections Nexus s’installent dans leur propre profil afin de ne rien mélanger, sans retélécharger les mods que vous avez déjà.

![Collection Nexus prête à être installée dans son profil](docs/screenshots/collection.webp)

**Quand un mod casse le jeu.** Après chaque partie, Starseed résume les mods en erreur ou en conflit avec un bouton pour corriger chaque souci, affiche un journal SMAPI lisible et propose **Trouver un mod défectueux** pour isoler le coupable en quelques lancements.

![Journal SMAPI avec les mods chargés](docs/screenshots/log.webp)

**Protéger vos fermes.** Les sauvegardes sont archivées avant de jouer avec des mods modifiés et les versions précédentes de chaque mod sont conservées pour revenir en arrière.

![Fenêtre d’aide intégrée de Starseed](docs/screenshots/help.webp)

## Fonctionnalités clés

- **Installation :** Nexus Mods, collections, archives `.zip`/`.7z`/`.rar` par glisser-déposer, installation/mise à jour de SMAPI en un clic.
- **Mises à jour :** vérification automatique avec notifications, icône de barre des menus, retour à une version précédente et détection des mises à jour Steam du jeu.
- **Organisation :** activation/désactivation avec annulation (`⌘Z`), regroupement des mods en plusieurs dossiers, export/import de profils, édition des réglages de mods, détection des doublons et prérequis manquants, et nettoyage du stockage.
- **Dépannage et sauvegardes :** journal SMAPI filtrable, bilan d’après-partie, recherche guidée de mod défectueux, détection des mods requis par une sauvegarde et sauvegardes groupées par profil.
- **Langues :** anglais, français, allemand, espagnol, portugais brésilien et chinois simplifié (`Réglages → Général → Langue`).

## Aide et contribution

- Dans l’app : **Aide → Aide de Starseed** (`⌘?`).
- Un bogue ou une idée ? [Ouvrez un ticket](https://github.com/matguitarist/starseed/issues/new/choose) (en français ou en anglais).
- Compiler ou contribuer : voir [DEVELOPMENT.md](DEVELOPMENT.md).

Starseed est libre et open source (licence MIT). Non affilié à ConcernedApe, SMAPI ou Nexus Mods.
