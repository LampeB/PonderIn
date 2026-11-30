---
status: accepted
date: 2026-11-30
owners:
  - Thomas
supersedes: []
---

# Mode quiz mains libres réintégré en V1 (téléphone + Whisper)

## Contexte

Le [plan V1](../plans/2026-11-29-offline-v1.md) excluait TTS et STT de la V1
(cible, V1-01, V1-05, V1-06, recette V1-20). Or le mode quiz **mains libres**
(`QuizMode.handsFree`) est déjà livré sur main : lecture de la question à voix
haute, décompte 3·2·1, bip, écoute, analyse, « pas entendu, essai n/3 »,
commandes passer/répéter (`lib/presentation/screens/quiz/hf_cue.dart`,
`quiz_screen.dart`, `lib/services/quiz_orchestration/voice_turn_machine.dart`).
Il repose sur :

- la voix du téléphone (`flutter_tts`, `FlutterTtsService`) ; ElevenLabs n'est
  activé que par `AppConfig.enableElevenLabsTTS` ;
- la reconnaissance du téléphone (`speech_to_text`, moteur « Système ») et,
  en mode « Course » (défaut), Whisper sur l'appareil via `ponderin_whisper`
  (whisper.cpp), dont le modèle d'environ 142 Mo est téléchargé au premier
  usage.

Thomas a demandé le 30 novembre de remettre ce mode dans le périmètre V1, et a
choisi de garder **téléphone + Whisper** plutôt que le seul moteur du
téléphone.

## Décision

1. **Le mode quiz mains libres fait partie de la V1.** C'est une condition de
   sortie au même titre que flashcards et saisie.
2. **Synthèse vocale : voix du téléphone uniquement** (`flutter_tts`). Aucun
   appel ElevenLabs ni audio distant en V1.
3. **Reconnaissance : moteur du téléphone + Whisper sur l'appareil** (mode
   « Course »). Aucun service de reconnaissance distant (ElevenLabs STT) en V1.
4. **Exception encadrée à la règle « aucun modèle téléchargé »** : seul le
   modèle Whisper peut être téléchargé, et seulement après accord explicite de
   l'utilisateur (taille affichée). Sans ce modèle, ou sans réseau, le mode
   mains libres fonctionne avec le seul moteur du téléphone. L'application
   reste utilisable dès la première ouverture sans réseau.
5. **Micro** : la capture n'a lieu que dans un quiz mains libres lancé par
   l'utilisateur. Un refus de permission ou une reconnaissance indisponible
   mène à un message clair et à un repli vers le mode saisie, jamais à une
   impasse.
6. Restent hors V1 : le mode « Voix » à micro manuel n'est pas une condition
   de sortie (il partage le pipeline et peut rester visible si V1-06 le
   juge cohérent), le Niveau 0 reste sans audio, le laboratoire STT et le
   corpus restent des outils de diagnostic (`STT_DIAGNOSTICS`).

## Conséquences

- Plan V1 : la cible, V1-01, V1-05, V1-06 et la recette (V1-20) sont mis à
  jour ; un lot **V1-23** porte le travail restant.
- Le réseau reste requis pour le seul téléchargement facultatif du modèle
  Whisper ; la permission `INTERNET` ne peut donc pas être retirée pour cette
  raison, et l'origine du modèle doit être documentée.
- Selon l'appareil, la reconnaissance du téléphone peut exiger un pack de
  langue hors ligne ; ce cas est traité comme « reconnaissance indisponible ».
- Les six directions (FR↔EN incluses) demandent lecture et reconnaissance en
  anglais : les codes de langue TTS/STT sont à vérifier par direction.
- Recette physique : un test micro/TTS mains libres devient une condition V1.

## Références

- [Plan V1](../plans/2026-11-29-offline-v1.md), lot V1-23.
- [Contrat voix](../stt-improvement-plan.md).
- Tests : `patrol_test/quiz_test.dart` (mains libres auto → 100 %),
  scénarios 3.11 et 4.3.13 de [test-scenarios](../tests/test-scenarios.md).
