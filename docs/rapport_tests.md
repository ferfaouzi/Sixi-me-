# Rapport de tests – version 1.0.0 (29/12/2026)

Ce rapport ne liste que ce qui a été réellement exécuté. Les tests se relancent à chaque envoi de code : [page Actions](../../../actions/workflows/android.yml).

## 1. Tests automatiques

| Suite | Résultat | Ce qui est vérifié |
|---|---|---|
| `logic_test` | 27/27 | 155 fiches complètes, sans texte répété, illustrations présentes ; chronomètre ; tour équitable ; CSV/Excel ; base SQLite ; PIN ; sauvegarde |
| `scenarios_test` | 21/21 | Les 18 scénarios du cahier des charges, « séance de demain », PIN, mise à jour de la base |
| `screens_test` | 120/120 | 24 écrans × 5 formats : téléphone, petit téléphone avec texte à 150 %, paysage sombre, tablette en français, télévision 1920×1080 |
| `pdf_test` | 10/10 | Neuf documents imprimables, relus à l'œil page par page |

Ces tests font tourner la vraie application et une vraie base SQLite sur ordinateur, avec une horloge simulée, un faux micro et un faux sélecteur de fichiers.

## 2. Les 18 scénarios

| # | Scénario | Résultat constaté |
|---|---|---|
| 1 | Séance complète de 15 min | 900 s exactement, enregistrée, puis évaluée |
| 2 | Élève absent | Tour reporté, prioritaire à son retour |
| 3 | Élève timide | Question facile suggérée, réponse par carte possible |
| 4 | Fin trop rapide | Question bonus et retour au débat |
| 5 | Avis différents | Cartes accord et désaccord enregistrées, annulation possible |
| 6 | Élève qui monopolise | Signalé à l'enseignant avec une phrase polie |
| 7 | Interruption | Le temps s'arrête puis reprend |
| 8 | Rotation | Même séance, même temps, aucun débordement |
| 9 | Sans Internet | Aucun code réseau, permission Internet absente de l'APK release |
| 10 | TV avec souris | Souris, touches de télécommande et de présentation simulées |
| 11 | Redémarrage | Séance retrouvée en pause ; au plus 5 s environ perdues |
| 12 | Sauvegarde/restauration | Données identiques ; fichier altéré refusé sans rien modifier |
| 13 | Classe de 35 | 34 participants et l'animateur gérés |
| 14 | Export PDF | Fichier valide |
| 15 | Import CSV | UTF-8, UTF-16, Windows-1256 et Excel ; doublons ignorés ; fichier illisible refusé |
| 16 | Micro refusé | Message clair, entraînement possible sans micro |
| 17 | Appareil lent | Écran bloqué 4 s à répétition : durée totale toujours exacte |
| 18 | Erreur de reconnaissance | Message bienveillant, jamais bloquant |

## 3. Sur Android

Essais sur émulateurs, lancés par GitHub ([exécution 52547623812](https://github.com/ferfaouzi/Sixi-me-/actions/runs/52547623812)).

| Vérification | Android 7.0 | Android 9 | Android 15 |
|---|---|---|---|
| Installation de l'APK release et premier lancement | ✓ | ✓ | ✓ |
| Lancement en mode avion | non vérifié | ✓ | ✓ |
| Rotation, arrêt forcé puis relance, retour au premier plan | ✓ | ✓ | ✓ |
| Permission Internet absente | ✓ | ✓ | ✓ |
| Parcours réel : PIN, classe de 35, séance lancée puis terminée, sauvegarde et restauration | ✓ | ✓ | ✓ |
| Chronomètre comparé 10 s à l'horloge réelle | ✓ | ✓ | ✓ |
| Fiche PDF produite sur l'appareil (moins de 1 Mo) | ✓ | ✓ | ✓ |
| Voix arabe présente sur l'émulateur | non | non | oui |

Le parcours réel utilise une version de débogage du même code. Dans ce parcours, les six étapes sont avancées rapidement : la séance entière de 15 minutes n'a été jouée qu'avec l'horloge simulée. L'APK livré directement a été compilé séparément à partir du même code que celui testé.

## 4. Défauts trouvés par ces tests, puis corrigés

- **Tous les PDF étaient illisibles** (image mal encodée). Les vérifications automatiques passaient ; c'est la relecture visuelle qui l'a montré.
- **Sur Android 8, l'application ne pouvait pas ouvrir ses données** (syntaxe SQL trop récente, concernait Android 10 et antérieurs). Un essai sur émulateur l'a montré.
- Sur Android, une fiche PDF pesait 47 Mo au lieu de moins de 1 Mo : défaut visible uniquement sur l'émulateur.
- La base de données ne s'ouvrait pas avec les versions strictes de SQLite.
- Débordements sur petit écran avec grand texte, titre trop sombre sur tableau vert.
- La question bonus n'apparaissait qu'une fois la séance entièrement terminée.

## 5. Non testé

- Aucun essai sur un **vrai téléphone, une vraie télévision ou un vrai tableau numérique**.
- La **voix arabe et la reconnaissance vocale réelles** : elles dépendent du moteur installé sur chaque appareil. Seul le comportement de l'application face à leurs réponses est testé.
- L'impression sur une vraie imprimante.
- L'usage en classe avec des élèves, et la relecture des 155 fiches par un inspecteur ou un collègue.

## 6. Limites connues

- Le texte des PDF n'est pas sélectionnable : les pages sont des images haute définition, ce qui garantit un arabe correct.
- Les encouragements vocaux suivent des règles simples (« لأنّ », exemple, longueur). Ce n'est pas une intelligence artificielle, et l'application n'évalue pas la prononciation.
- « Reconnaissance sur l'appareil uniquement » est demandée au moteur Android ; certains moteurs ne prennent pas en charge l'arabe hors ligne.
- L'application ne diffuse pas l'image vers la télévision : il faut un câble ou la recopie d'écran.
- Le fichier de sauvegarde n'est pas chiffré et n'inclut pas les photos ajoutées aux sujets personnels. Le PIN protège l'accès à l'écran, pas les fichiers d'un appareil débloqué par un expert.
- L'interface en français concerne l'espace enseignant ; les écrans élèves et les contenus restent en arabe.
- L'APK fourni est signé avec une **clé de débogage** : il s'installe normalement mais ne peut pas être publié sur Google Play. Voir « Signer avec votre propre clé » dans le README.
- **Référence officielle** : la séance de 15 minutes a été rapprochée des « Programmes allégés du primaire 2020-2021 » du ministère (p. 65). Le texte extrait de ce PDF était en partie illisible et le document date de 2020-2021 : vérifiez le programme en vigueur. Les 155 sujets ne sont pas une liste officielle.
