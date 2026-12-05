# Recette V1 du 5 décembre 2026 : anomalies

Galaxy S22 Ultra, build release construit sur 3b829c6 et branché sur le relais `ponderin-staging`, compte de test `recette_v1`.
La barre d'état est coupée sur les captures, sauf pour A7 qui porte justement dessus.

Ce qui marche, en bref :

- le Niveau 0 (5 groupes, meilleur score conservé, y compris après une relance) ;
- l'écriture dans les six directions ;
- l'interface en fr, en et ko ;
- les trois thèmes ;
- le mode hors ligne ;
- la police à 1.3, à part la barre du bas.

Non testés :

- une bonne réponse tapée en hangul (le clavier coréen n'est pas installé) ;
- les QCM des leçons (elles sont verrouillées sur un compte neuf) : testés le soir même, voir A10 et A11 ;
- la voix, les achats, la suppression de compte.

---

## A1 : les libellés de la barre du bas sont coupés au milieu du mot

Écrans à onglets. À la taille système 0.9, on lit « VOCABULAIR / E ». À 1.3, on lit « PARCOUR / S » et « VOCABUL / AIRE ».
**Attendu :** chaque libellé tient sur une ligne, ou se réduit.

**Correction décidée (Thomas, 5 décembre) :** sur un petit écran, ou quand les libellés ne tiennent pas, on masque le texte et on ne garde que les icônes.

| Police 0.9 | Police 1.3 |
|---|---|
| ![](03-niveau0.png) | ![](70-font13-home.png) |

## A2 : les boutons de réponse du Niveau 0 semblent désactivés

En thème sombre, les puces d'assemblage et les choix des QCM ont un texte gris clair sur fond gris clair. Ils sont pourtant cliquables.
**Attendu :** des boutons actifs bien contrastés.

| Assemblage | QCM (police 1.3) |
|---|---|
| ![](17-q1-voyelles-composees.png) | ![](74-font13-session-q1.png) |

## A3 : la pastille « Faire défiler pour continuer » cache du contenu

Dans le sélecteur de paire de langues, elle recouvre la dernière option (« English → Français »). À la police 1.3, elle recouvre aussi les cartes de stats de l'accueil (voir la capture de droite de A1).

![](20-direction-picker.png)

## A4 : « 1 JOURS » au lieu de « 1 JOUR »

La série de l'accueil est au pluriel avec 1 : « 1 JOURS » en français, « 1 DAYS » en anglais. Le profil affiche bien « 1 jour ».

| Français | Anglais |
|---|---|
| ![](26-home-1-jours.png) | ![](48-home-en.png) |

## A5 : des noms de listes en coréen dans les leçons de la paire EN→FR

Pour la paire EN→FR, les barres de déblocage affichent « 음식 » et « 일상생활 », que l'interface soit en français ou en anglais. L'accueil de la même paire affiche pourtant bien « Numbers & time ».

| Interface française | Interface anglaise |
|---|---|
| ![](40-enfr-lecons-korean-lists.png) | ![](49-lessons-en.png) |

## A6 : les boutons de thème n'ont pas de libellé

Dans Paramètres > Apparence, les trois boutons (clair, auto, sombre) n'ont aucun libellé pour les lecteurs d'écran : uiautomator les remonte vides.

![](42-parametres.png)

## A7 : la barre d'état est illisible en thème clair

Les icônes restent blanches sur le fond crème. Les icônes de notification ont été masquées sur la capture.

![](43-theme-a.png)

## A8 : « Upgrade » n'est pas traduit

Dans Paramètres > Abonnement, le bouton s'affiche « Upgrade » en interface française. En coréen, il est bien traduit (« 업그레이드 »).

![](45-parametres-bas.png)

## A9 (mineur, accessibilité) : le libellé de fermeture du sélecteur de langue a un temps de retard

Juste après un changement de langue, la zone qui ferme la boîte garde la langue précédente : « Ignorer » alors que l'interface est en anglais, « Dismiss » alors qu'elle est en coréen.
Ce défaut ne se voit pas à l'écran, je l'ai relevé dans l'arbre d'accessibilité, donc il n'y a pas de capture.

## A10 : double point après la bonne réponse dans les QCM des leçons

Quand on se trompe à une question « VÉRIFIE », le message affiche « la bonne réponse est 저는 역에 가요.. » ou « 어디예요?. ».
La phrase française ajoute un point (`lesson.check_wrong` dans `assets/translations/fr.json`, ligne 452) après une réponse qui finit déjà par une ponctuation.
Visible dans toutes les paires et les deux thèmes.

| Thème sombre, EN→KO | Thème clair, FR→KO |
|---|---|
| ![](90-qcm-double-point-sombre.png) | ![](91-qcm-double-point-frko.png) |

## A11 (mineur) : le verdict des QCM se voit mal en thème clair

Une fois la question répondue, le texte des options passe en gris clair et le verdict n'est donné que par un fond vert ou rouge très pâle, sans icône ✓ ou ✗.
En thème clair, la bonne réponse se distingue à peine des autres.

| Bonne réponse | Mauvaise réponse |
|---|---|
| ![](92-qcm-verdict-clair.png) | ![](93-qcm-faux-clair.png) |

Testé sur 5 leçons (은/는, 이/가 et 을/를, 아요/어요, 에/에서, 안), 10 questions dont 6 répondues faux exprès, avec une build debug et l'interrupteur « Grammaire : tout débloquer ».
Les verdicts, les explications et la langue du contenu (celle de la paire) sont justes.
Les exercices de grammaire restent vides sur ce compte : ils sont construits à partir des mots déjà maîtrisés et le compte de recette n'en a aucun.

---

## À confirmer, c'est peut-être voulu

- La zone d'assemblage affiche « ㄱ + ㅏ + ㅇ » au lieu de la syllabe composée 강.
- La paire EN→KO commence par « Essential particles », alors que FR→KO commence par « Salutations & politesse ».
- Les leçons marquées « Débloquée » gardent une icône de cadenas.
