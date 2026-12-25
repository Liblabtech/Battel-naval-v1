# Battel-naval-v1

Bataille navale 3D multijoueur où **les navires bougent**. Jeu pour Windows, Linux et macOS, avec un serveur à héberger soi-même. Fait avec [Godot 4.8](https://godotengine.org).

![Menu](docs/menu.png)
![Partie en 2 contre 2](docs/partie.png)

> Prototype (0.2.0) : jouable, mais les règles et l'équilibrage vont encore changer.

## Règles

- Deux équipes s'affrontent, en 2 contre 2 ou 3 contre 3 (1 contre 1 possible). Les équipiers partagent la même mer et voient les navires les uns des autres.
- Les équipes jouent en alternance, un joueur à la fois. À son tour, on fait **une seule** action :
  - **bouger** un de ses navires : avancer ou reculer de 1 ou 2 cases, ou tourner d'un quart de tour autour de son centre (les cases d'arrivée doivent être libres) ;
  - **tirer** sur une case de la mer ennemie.
- Les avaries suivent le navire. Un navire touché peut fuir, un navire coulé reste sur place et bloque le passage.
- Quand un ennemi bouge, on sait qu'il a bougé, mais pas quel navire ni où.
- La dernière équipe à flot gagne.

| Mode | Grille | Navires par joueur |
|---|---|---|
| 1 contre 1 | 10 × 10 | 5, 4, 3, 3, 2 |
| 2 contre 2 | 10 × 10 | 4, 3, 2 |
| 3 contre 3 | 12 × 12 | 4, 3, 2 |

Ces valeurs se changent dans `CONFIGS`, en haut de `src/core/naval_match.gd`.

En ligne, un joueur a 120 s pour placer sa flotte et 60 s par tour. Passé ce délai, le jeu joue à sa place. Un bot remplace les places vides et les joueurs qui partent.

## Jouer depuis les sources

Ouvre le dossier dans Godot 4.8, puis appuie sur F5.

## Héberger un serveur

Le serveur est le même programme que le jeu, lancé sans affichage :

```sh
./BatailleNavale.x86_64 --headless -- --server --port=7777
```

Depuis les sources : `godot --headless --path . -- --server`. Sous Windows, la commande est la même avec `BatailleNavale.exe`.

Il écoute sur un seul port **TCP** (7777 par défaut), en WebSocket. Dans le jeu, les joueurs entrent l'adresse du serveur, par exemple `192.168.1.20`.

Pour jouer par Internet, place le serveur derrière un proxy inverse qui gère les WebSockets et le HTTPS. Les joueurs entrent alors `wss://ton-domaine`. Sans cela, la connexion n'est pas chiffrée.

## Tester

```sh
godot --headless --import
godot --headless --script tests/run_tests.gd
```

Les tests couvrent les règles, les salons, les messages invalides, et une partie en 3 contre 3 avec six vrais clients réseau.

## Exporter

Installe les modèles d'export de Godot 4.8, crée les dossiers `build/windows`, `build/linux` et `build/macos`, puis :

```sh
godot --headless --export-release Windows
godot --headless --export-release Linux
godot --headless --export-release macOS
```

L'application macOS n'est pas notariée par Apple : au premier lancement, il faut l'autoriser dans les réglages de sécurité.

## Organisation du code

| Dossier | Rôle |
|---|---|
| `src/core` | règles du jeu et bots, sans réseau ni affichage |
| `src/server` | salons et serveur WebSocket |
| `src/client` | scène 3D, interface, connexion |
| `tests` | tests automatiques |
| `tools` | captures d'écran automatiques |

Le serveur décide de tout et n'envoie à chaque joueur que ce qu'il a le droit de voir.

## Licence

MIT, voir [LICENSE](LICENSE).
