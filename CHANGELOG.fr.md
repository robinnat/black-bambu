# Nouveautés

Ce qui change dans l'app, version par version. La 1.0.0 est la première version publique ; les 0.x datent d'avant.

Le format suit [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/).

## [1.0.1] - 2026-12-31

### Ajouté

- L'app du site te demande ta clé de licence une fois, sur 3 Mac au maximum, puis marche sans Internet. « Activer » et « Retirer » envoient à notre site la clé et une empreinte du Mac, rien sur ton imprimante.
- L'app peut chercher ses nouvelles versions une fois par jour. Elle te le demande d'abord, et rien ne s'installe sans ton clic.
- Un clic droit sur l'icône de la barre des menus permet de chercher tout de suite. Le réglage se change quand tu veux.

### Modifié

- La vitesse se lit dans l'app. Elle se change sur l'imprimante, dans Bambu Studio ou dans Bambu Handy.
- « Saisir son adresse » dit où trouver l'adresse et le numéro de série avec des mots qui valent pour tous les modèles.

## [1.0.0] - 2026-12-29

Première version publique. Pour les AMS et les modèles autres que l'A1 mini : lu d'après la documentation, jamais essayé en vrai.

### Ce que fait l'app

- L'avancement de ton impression s'affiche dans la barre des menus du Mac. Un clic ouvre le détail : temps restant, heure de fin, couche, températures.
- Une notification te prévient quand une impression se termine, échoue ou se met en pause.
- Donne le poids de ta bobine : l'app retire ce que chaque impression utilise, et te prévient s'il en manque pour finir.
- L'historique garde les impressions vues par l'app, avec leur durée et leur filament. Donne le prix de ta bobine pour voir aussi leur coût.
- La caméra s'ouvre dans le panneau, en un clic, pour les séries A1 et P1.
- La lumière de l'imprimante s'allume et s'éteint depuis le panneau.
- Pas de compte : l'app parle à ton imprimante sur ton réseau local et ne nous envoie rien sur elle. Tes bobines et ton historique restent sur ton Mac.
- L'app est en neuf langues.
- Il faut un Mac avec une puce Apple (M1 ou plus récente) et macOS 14 ou plus récent.

## [0.9.2] - 2026-12-27

### Corrigé

- Quand une impression commence alors que le panneau est ouvert, le fond de l'aperçu s'affiche en entier. Avant, il pouvait rester coupé sur un côté et en bas.

## [0.9.1] - 2026-12-27

### Modifié

- La carte « Vitesse » montre aussi le pourcentage : Standard, c'est 100 %. Pendant une impression, une petite flèche dit que tu peux cliquer.
- Le choix de la vitesse s'ouvre dans le panneau, juste au-dessus de la carte, avec le pourcentage de chaque niveau.
- Après ton choix, une icône tourne tant que l'imprimante n'a pas répondu.

### Corrigé

- Impressions non comptées : la fin de la ligne n'est plus coupée quand la date est longue.
- En anglais, l'orthographe est partout américaine.

## [0.9.0] - 2026-12-27

Pour la H2C, la H3C et la P3C : lu d'après la documentation, pas encore essayé sur ces machines.

### Ajouté

- H2C : la page Filament montre le râtelier, avec le diamètre et la matière de chaque buse, et celle qui est montée.
- H3C et P3C : la page Filament montre tous les porte-outils, avec le filament et la température de chacun. Celui qui travaille est relié à la tête.
- H3C et P3C : enregistre la bobine externe d'un porte-outil. L'app compte ce qu'elle donne, et te dit si elle ne va pas suffire.

## [0.8.0] - 2026-12-27

Pour les AMS : lu d'après la documentation, jamais essayé avec un vrai AMS. Le reste est essayé sur A1 mini.

### Ajouté

- Enregistre les bobines de ton AMS : le poids qui reste s'affiche sous chacune.
- À la fin d'une impression, l'app retire à chaque bobine ce qu'elle a donné. Si ton imprimante ne dit pas quelle bobine sert à quoi (A1 et P1 par exemple), seules les impressions à un seul filament sont comptées. Les autres vont dans « Impressions non comptées ».
- Une bobine déjà enregistrée est reconnue quand tu la mets dans l'AMS. Si deux se ressemblent, l'app te demande laquelle.
- Si une bobine ne va pas suffire, l'app te dit laquelle, et combien il manque.
- L'app précise aussi quand la préparation n'est pas comptée, ou quand le fichier n'est pas sur l'imprimante.
- En bas des réglages, un rappel : l'app est indépendante, ni faite ni approuvée par Bambu Lab.

### Corrigé

- Un nom d'impression avec « / », « : » ou « ? » ne cache plus son image ni son poids. Lu d'après la documentation.
- Supprimer une imprimante efface aussi son dernier état et l'empreinte de son certificat, même quand une autre est affichée.

## [0.7.1] - 2026-12-27

### Modifié

- L'app s'appelle Black Bambu.

## [0.7.0] - 2026-12-27

Pour les machines à deux buses et les AMS : lu d'après la documentation, jamais essayé en vrai. Le reste est essayé sur A1 mini.

### Ajouté

- Imprimante à deux buses : la température et le filament de chaque buse, la gauche à gauche et la droite à droite. Celle qui travaille ressort.
- Page Filament : le diamètre et la matière de la buse, quand tu as un AMS ou deux buses.
- L'humidité de ton AMS, et le temps qui reste quand il sèche tes bobines.
- Tous tes AMS sur la page Filament, quatre bobines à la fois. La bobine qui sert reste toujours visible.

### Modifié

- Les AMS et leurs places portent les noms de l'écran de l'imprimante, par exemple « B2 » ou « HT-A ».

## [0.6.5] - 2026-12-27

### Modifié

- La tête d'impression dessinée dans l'app a maintenant la forme et les couleurs de celle de ton imprimante.

## [0.6.4] - 2026-12-27

### Ajouté

- Pendant une impression, clique sur « Vitesse » pour choisir Silencieux, Standard, Sport ou Ludicrous. C'est un essai : l'imprimante peut refuser, et l'app te le dit.

## [0.6.3] - 2026-12-27

### Modifié

- Un quadrillage léger, comme sur l'icône de l'app, apparaît derrière le dessin de ton imprimante.

## [0.6.2] - 2026-12-27

Pour les autres machines et les AMS : lu d'après la documentation, jamais essayé en vrai. Le reste est essayé sur A1 mini.

### Ajouté

- Chaque imprimante a son propre dessin : 16 modèles, dans leurs vraies couleurs.
- À l'accueil, ton AMS est dessiné avec l'imprimante, avec la couleur de chaque bobine. Une place vide reste vide.
- La préparation dit plus précisément ce que fait l'imprimante, par exemple « Décalage des buses » ou « Préparation de l'AMS ».
- Caméra : l'A2L aussi.

### Modifié

- L'A1 mini et l'A1 sont redessinées, plus proches des vraies.
- L'exemple de « Prix payé » suit la monnaie de ton Mac.

### Corrigé

- H3C et P3C : l'app ne retire plus de grammes à une bobine. Elle ne sait pas encore à coup sûr laquelle sert.
- Deux buses : la température affichée ne passe plus d'une buse à l'autre pendant un changement.
- Une bobine ou un AMS retiré disparaît tout de suite, même sur un AMS HT ou une A2L.
- Un AMS ordinaire n'est plus présenté comme un AMS lite.
- La préparation n'est plus affichée comme une impression.
- Ventilateur : le même pourcentage que dans Bambu Studio sur les machines récentes.

## [0.6.1] - 2026-12-26

### Modifié

- L'imprimante est posée sur un fond gris uni, avec une ombre foncée au sol. La lumière blanche dessous a disparu.

## [0.6.0] - 2026-12-26

### Ajouté

- L'app parle neuf langues : français, anglais, allemand, espagnol, italien, portugais du Brésil, japonais, chinois simplifié et coréen. Elle suit la langue de ton Mac.
- Dans la barre des menus, une feuille se remplit au fil de l'impression. Elle est pleine à la fin.
- Six modèles de plus sont reconnus par leur nom : A2L, P3C, X2D, H2D Pro, H2C et H3C. Lu d'après la documentation, jamais essayé sur ces modèles.

### Modifié

- L'app a un nouveau nom et une nouvelle icône. Tes bobines, ton historique et tes réglages ne changent pas.
- La P1P est dessinée sans parois, comme la vraie.

## [0.5.3] - 2026-12-26

### Ajouté

- Bouton lumière : allume ou éteins la lampe de l'imprimante depuis le panneau. C'est la seule commande que l'app envoie.

## [0.5.2] - 2026-12-26

### Ajouté

- Historique de chaque bobine : ouvre une bobine dans Mes bobines pour voir ce que chaque impression lui a retiré, et ce que tu as saisi toi-même.
- Tes prochaines saisies sont gardées une par une : bobine enregistrée, poids corrigé, grammes ajoutés à la main. Celles d'avant cette version ne sont pas détaillées.

### Modifié

- Pour corriger une bobine depuis Mes bobines, clique sur « Modifier » en haut de son historique.

## [0.5.1] - 2026-12-26

### Ajouté

- Tes bobines sont à un clic : un bouton en haut du panneau, à côté des réglages.

### Modifié

- Page Impression : le nom de l'imprimante est en haut, et le nom de la pièce est posé sur son image. S'il est coupé, passe la souris dessus pour le lire en entier.
- L'app est numérotée en 0.x jusqu'à sa sortie publique.

## [0.5.0] - 2026-12-26

### Ajouté

- Du filament utilisé sans l'app : écris les grammes sur la page de ta bobine, par exemple 15+30, et l'app les retire de ce qu'il reste.
- Impressions non comptées : l'app te propose celles qu'elle n'a retirées d'aucune bobine. Tu coches les bonnes, et chacune compte une seule fois.
- Ce qu'il restera sur la bobine s'affiche avant que tu enregistres.

### Modifié

- Le poids d'une impression comprend aussi le filament poussé avant la première couche, quand le fichier le donne.

### Corrigé

- Une impression qui se termine pendant que tu modifies ta bobine est bien retirée de son poids.

## [0.4.0] - 2026-12-26

### Ajouté

- Bibliothèque de bobines, pour une bobine externe sans AMS : enregistre-la une fois avec son poids, son nom et son prix. La matière et la couleur viennent de l'imprimante.
- Quand tu changes de filament sur l'imprimante, l'app reprend la bobine qu'elle connaît. Si plusieurs correspondent, elle te demande laquelle est en place.
- La pièce est montrée dans la couleur où elle est imprimée, pendant l'impression et dans l'historique.
- L'historique montre les couleurs de chaque impression, à côté de la matière.
- Vitesse du ventilateur en pourcentage, si l'imprimante la donne.

### Modifié

- Page Impression : une carte pour l'impression, une autre pour l'imprimante, et une plaque qui remplit tout l'aperçu.
- Page Filament : la tête d'impression, vue de face, remplace le dessin de la buse.

### Corrigé

- Tu peux donner un prix à une bobine vide sans toucher à son poids.

## [0.3.0] - 2026-12-26

### Ajouté

- Alerte quand une impression se met en pause, avec la cause si l'imprimante la donne. Rien si c'est toi qui l'as mise en pause.
- Caméra : un bouton montre l'image de ton imprimante dans le panneau. Pour les séries A1 et P1, essayée sur une A1 mini.
- Filament restant : donne le poids de ta bobine externe, l'app retire ce que chaque impression utilise et te prévient s'il en manque pour finir.
- Poids et coût du filament de chaque impression, dans l'historique.
- Bilan du mois : impressions, réussites, heures, filament et coût.

### Modifié

- Températures : le chiffre est orange quand ça chauffe, bleu quand ça refroidit.
- Dix minutes après la fin d'une impression, le panneau montre à nouveau l'imprimante.

### Corrigé

- Une impression donne une seule ligne dans l'historique et une seule notification de fin.

## [0.2.0] - 2026-12-25

### Ajouté

- L'image du fichier en cours d'impression, lue dans l'imprimante.
- Historique des impressions vues par l'app : image, date, durée, résultat et matière.
- Page Filament : les emplacements de l'AMS ou la bobine externe, avec la matière, la couleur et le filament en cours.
- Force du signal Wi-Fi de l'imprimante.

### Modifié

- Nouveau panneau, en gris neutres et vert : une page pour l'impression en cours, et un accueil avec la dernière impression quand l'imprimante est au repos.

### Corrigé

- La cause d'une pause est la bonne : faite à la main, ou prévue dans le fichier.

## [0.1.0] - 2026-12-25

Première version.

### Ajouté

- L'avancement de l'impression dans la barre des menus du Mac, et le détail dans un panneau, en un clic.
- Temps restant, heure de fin, couche, températures de la buse et du plateau, vitesse et filament.
- Un dessin 3D de l'imprimante, où la pièce monte avec l'avancement.
- Notification quand une impression se termine ou échoue.
- Recherche de l'imprimante sur ton réseau local, ou saisie de son adresse.
- Lecture seule : l'app n'envoie aucune commande à l'imprimante. Son code d'accès reste dans le trousseau du Mac.
- Ouverture au démarrage du Mac, si tu veux.
- En français et en anglais, pour macOS 14 ou plus récent.
