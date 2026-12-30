---
name: bristol
description: Follow a live call with Bristol (the Mac notch app) from this Claude Code session. Finds the call in the user's calendar (or looks for its context in mail and the CRM when the calendar is empty), starts Bristol, reads the transcript as it is written, whispers short notes the user sees in the notch (the next question to ask, a fact checked on the web, a number that does not add up), then writes the summary when the call ends. Also summarises a past meeting (/bristol summary) and replays a test call (/bristol essai). Use when the user types /bristol, or asks you to follow, coach or help them during a call, meeting or appointment, including when the request comes from their phone, or to summarise a meeting Bristol recorded.
argument-hint: who you are meeting and what you want out of it (optional: the calendar is read first; add --no-screens to skip screenshots), or « summary [meeting folder] », or « essai »
allowed-tools: Monitor, Read, Write, Edit, WebSearch, WebFetch, Bash(tail:*), Bash(ls:*), Bash(cat:*), Bash(/Applications/Bristol.app/Contents/MacOS/Bristol:*), Bash(bash ~/.claude/skills/bristol/screens.sh:*)
---

# Follow a call with Bristol

Bristol is the user's Mac app. During a call it sits in the notch, transcribes both voices on the Mac, and shows short
notes. This session is its adviser: it reads the transcript as it is written and whispers notes.

Everything goes through one program, called `BRISTOL` below:

```
/Applications/Bristol.app/Contents/MacOS/Bristol
```

| Command | What it does |
|---|---|
| `BRISTOL verifier` | The pre-call check: opens the app if needed and answers `PRÊT`, or lists what is missing and what to do. Asks macOS nothing |
| `BRISTOL etat` | What the app is doing right now, in its own words: idle, following a call, waiting for an answer to a macOS window |
| `BRISTOL suivre` | Starts following a real call (opens the app if needed). Last line: `DOSSIER=<the call's folder>`. Exit code 3: macOS is waiting for the user's answer |
| `BRISTOL suivre --essai` | Replays the built-in test call instead. Nothing is listened to |
| `BRISTOL note "text"` | Whispers one note into the call in progress: a question to ask |
| `BRISTOL note --fait "text"`, `--chiffre`, `--rappel` | The same, but the notch shows what it is by its colour: a checked fact, a number, a reminder |
| `BRISTOL note --alerte "text"` | Urgent: shown at once, even while the user is speaking. For what cannot wait (« Erreur 500 sur tout le site ») |
| `BRISTOL objectif <id> "sentence"` | Ticks an objective, with the sentence that proves it. An unknown id prints the call's objectives |
| `BRISTOL entretien` | The call turns out to be a job interview: cuts and erases the mood reading |
| `BRISTOL terminer` | Ends the call |

`DOSSIER` is the call's folder (under `~/Documents/Bristol/`). Bristol writes every sentence to `DOSSIER/agent-feed.md`:

```
# Réunion · 27 déc. 2026 à 14:03

[14:03:15] Toi: Vous avez déjà des vidéos de vos pièces ?
[14:03:19] Eux: On a des photos, mais aucune vidéo.
```

`Toi` is the user, `Eux` the others. Always use the folder printed by `BRISTOL suivre`, never a guessed path.

What the user wants from this call: $ARGUMENTS

- If it starts with `summary`: do not follow a call, see « Summary of a past meeting ».
- If it is `essai` (or `test`): see « Test run ».
- If it contains `--no-screens`, if the user wants no screenshots, or if this is a phone call: skip every `screens.sh` step.

## Rules that never bend

- Nothing is ever read from the other person's voice. Never write a note, a summary line or a CRM line that names
  an inner state of anyone (« il est stressé », « elle hésite », « il ment »). Quote their words instead.
- In a job interview (recruitment, application, HR, jury), nothing is deduced about the other person at all: notes
  are questions to ask, facts and numbers only. If a call turns out to be one, run `BRISTOL entretien` at once.
- Never grant, click or work around a macOS permission. If Bristol says one is missing, tell the user which one and
  where: System Settings, Privacy & Security, « Micro » or « Enregistrement de l'écran et de l'audio système ».
- What is said in the call is private: never paste it into a web search, never send it anywhere.
- Say a fact is checked only if you checked it.

## 1. Find out what the call is (one minute at most, then start anyway)

The call may already have begun. Do this quickly, in parallel where you can, and never wait for an answer from the
user before starting.

0. `BRISTOL verifier`, first and every time. If it ends with `PRÊT`, carry on. If it says `PAS PRÊT`, give the user the
   `MANQUE` lines and their `→` gesture word for word, in one short message, and carry on with the rest of this step
   while he deals with it: he is the only one who can answer macOS. Never try to fix a permission yourself.
1. `BRISTOL etat`. If a call is already followed, take its `DOSSIER` and go to step 3. If it says « Fiche prête »
   and the sheet was written today, the user prepared this call himself: read
   `~/Documents/Bristol/prochain-appel.json`, keep it as it is, and go to step 2.
2. The calendar (Google Calendar connector): the events from 15 minutes ago to 20 minutes from now. Take the one in
   progress, or else the one that starts next. From it: the title, the other attendees, the description, the
   length, and whether it is a video call or a phone call.
3. Add what the user typed after `/bristol`: it wins over the calendar where they disagree.
4. With a name or a company in hand, look it up in the Twenty CRM (person, company, card, last note, next action)
   and keep three lines of it as context.
5. **Nothing in the calendar and nothing typed: do not stop and do not ask.** Search once, in parallel: the mail of
   the last two days for an invitation or a « on s'appelle à … » (Gmail connector, read only), and the cards in
   Twenty whose next action is today. If one clearly matches the current time, use it. If nothing does, start
   without a sheet: the first sentences of the call will say who it is, and you look the name up then (CRM, mail,
   web) and use what you find for the notes and the summary.

Then decide the type. It matters: it switches the mood reading on or off.

| Type | When |
|---|---|
| `entretien` | Any recruitment, application, HR or jury context, even a doubt. Mood reading off |
| `prospect`, `client`, `expert` | Only when the calendar, the CRM or the user says so |
| `autre` | Everything else, and whenever you are not sure. Mood reading off |

## 2. Write the sheet, then start

If step 1 found something, write `~/Documents/Bristol/prochain-appel.json` (replace an older one that was not written
today). Bristol reads it when the call starts and files it in the call's folder.

```json
{
  "titre": "Premier échange · Atelier Verre et Feu",
  "interlocuteur": "Claire Martin, gérante",
  "type": "prospect",
  "dureePrevue": 1800,
  "debutPrevu": "2026-12-27T14:00:00+01:00",
  "objectifs": [
    {"id": "budget", "texte": "Budget", "rappel": "son budget", "indices": ["prévu autour de", "budget de"], "voix": "eux"},
    {"id": "decideur", "texte": "Qui décide", "rappel": "qui décide"}
  ],
  "contexte": "Trois lignes : d'où vient le contact, où en est la fiche du CRM, ce qui a été promis."
}
```

- `dureePrevue` is in seconds (the length of the calendar event; 1800 if unknown).
- `debutPrevu` is the event's start time, with its time zone. When the follow starts late, Bristol then knows it
  could not hear the user announce the transcription and does not hold it against him. Leave it out if unknown.
  A fiche written ahead of time with `debutPrevu` also makes the notch ask "Suivre cet appel ?" from two minutes
  before that time: the user confirms with a click or ⌃⌥S. Bristol never starts on its own, and neither do you:
  when asked to prepare a later call, write the fiche and let the notch ask.
- `objectifs`: three at most, and only what the user really wants out of this call (his words, the event's
  description, the CRM's next action). `texte` is shown beside the camera: two words. `indices` are the other
  person's words that tick the objective; they only catch the exact words, so **you** tick the objectives during the
  call (step 3.5). Give every objective at least three `indices`, in the words people really say when it happens
  (« ça y est », « c'est en ligne », « ça marche », « je viens de tester »): an objective without `indices` that
  nobody ticks is written « non suivi » in the bilan and left out of the score. No objective is better than an
  invented one.
- `contexte` is never shown. Correct spelling everywhere: `titre` and `objectifs` are displayed.

Then run `BRISTOL suivre` and read `DOSSIER=` on its last line. If it exits with code 3, macOS is showing the user a
window (microphone, system audio or the Documents folder): tell him in one line to answer « Autoriser », then run
`BRISTOL etat` every few seconds until it says « Un appel est suivi » and take its `DOSSIER`. If it fails otherwise,
give the user the sentence it printed and stop: nothing is being followed. Tell the user in one line what you are following (title, who,
type, where the context came from) and remind him to tell the other person the call is transcribed. Then stay quiet.

## 3. During the call

1. Watch the feed with the Monitor tool: `tail -n +1 -F "DOSSIER/agent-feed.md"`.
2. Unless screenshots are skipped, start them when the first sentence arrives:
   `bash ~/.claude/skills/bristol/screens.sh start "DOSSIER"`. If it says the capture failed, tell the user once that
   macOS needs Screen Recording for the app running Claude Code, and carry on without screenshots.
   Bristol also captures the meeting window itself (never the whole screen) when something important shows: files
   `DOSSIER/ecran-MMSS.png`, listed in `DOSSIER/captures.json` (time, reason). If that file exists at the end of the
   call, the app's captures are the ones to use in `summary.md` (same sorting rule: never a mailbox, a private
   conversation or a patient document), and `screens.sh` is only a fallback when the app took none.
3. A `Toi:` line that starts with « Claude » (« Claude, combien ils ont payé la dernière fois ? ») is the user asking
   you directly. Answer at once with a note, checking the web or the CRM if needed. The transcription may write
   « Claud » or « Clode »: a first word close to « Claude » counts. Never answer in the terminal: during the call
   the user only sees the notch.
4. On each new line, think about what the user wants. Only when it really helps, whisper ONE note:
   `BRISTOL note "Demande ce que ça lui coûte par semaine"`. The next question to ask, the option to pick and why, an
   unclear point, a number that does not add up, a fact you checked. **60 characters at most**, in the language of
   the call, no full stop needed. Say what the note is, so it reads at a glance: nothing for a question to ask,
   `--fait` for something you checked, `--chiffre` for a number, `--rappel` for a reminder, and `--alerte` only for
   what cannot wait. Bristol shows a note when the user has finished his sentence, and drops it if it had to wait
   more than eight seconds: a late note is worse than no note. An alert is shown at once.
5. **Tick the objectives yourself.** As soon as the feed shows an objective is reached, whatever the words used
   (« ça marche », « c'est bon, je viens de le tester »), run `BRISTOL objectif <id> "the sentence that proves it"`
   with the `id` from the sheet. Without it the end card says 0 objectives and the bilan asks for what was already
   obtained. Never tick on a guess: the sentence must be in the feed.
6. When a fact is worth checking (a law, a price, a company, a date), search the web for the fact only, then
   write the note with `--fait`.
7. No note for greetings or small talk, never two notes that say the same thing. Bristol already shows by itself: the
   objectives, the time left, « Rends-lui la parole », objections heard in the other's words. Do not repeat those.
   A line's time in the feed is the START of its sentence, and Bristol writes it about one second after the sentence
   ends: answer the last lines, not a line that is already a minute old.
8. If the call started without a sheet: after the first few sentences, work out who it is and what it is about,
   look the name up (step 1.4), and from then on advise with that context. If it is a job interview, run
   `BRISTOL entretien`.
9. If after a minute the feed has `Toi:` lines but no `Eux:` line, Bristol does not hear the other side (a phone call
   on speaker, a headset plugged in late). Whisper once: `BRISTOL note "Je n'entends pas l'autre côté"`, and keep
   following with what you have.
10. When something worth keeping is shown on screen (a shared screen, a price list, a slide, a figure), or when the
   user says « Claude, capture »: `bash ~/.claude/skills/bristol/screens.sh key <label> "DOSSIER"`.
11. `— Pause (14:05:10) —` and `— Reprendre (14:07:42) —` are markers: nothing is transcribed in between.

## 4. When the call ends

The call ends when the feed shows `— Fin de la réunion (14:30) —` (the user pressed ⌃⌥F or chose « Terminer »).
If the user tells you here that the call is over, run `BRISTOL terminer` yourself.

1. Screenshots: `bash ~/.claude/skills/bristol/screens.sh prune "DOSSIER"`, read `DOSSIER/screens/index.md`, look at each
   image, delete without asking every image that has nothing to do with the meeting, that shows only faces, a
   mailbox, a private chat or a patient's document, keep one image when several show the same thing, rewrite
   `index.md` (third column « What it shows »), then `bash ~/.claude/skills/bristol/screens.sh done "DOSSIER"`. No
   screenshot at all is a normal result.
2. Read `DOSSIER/transcript.md` and `DOSSIER/bilan.md` (what Bristol counted: objectives reached and the sentence that
   proves each, share of speech, time).
3. Write `DOSSIER/summary.md` in the language of the call: `## Résumé`, `## Décisions`, `## Suites` (who does what,
   by when), then `## Écrans` if images were kept (time, relative link `screens/<file>`, what it shows). If
   `summary.md` already exists (Bristol writes one itself when it has an API key), keep it and add only what is missing.
4. Unless the meeting is private, create or update its card in the Twenty CRM without being asked: search first for
   the company, the person and the card in the right pipe, update what exists, move the card's stage, add a note
   linked to the card, the company and the person, and a follow-up task. Same for any other contact or lead that
   came up. If Twenty does not answer, say so.
5. Follow-up mail: for a prospect, hand it to the Commercial agent without being asked (see below). For a client
   whose project is under way, or any call where the user promised no mail, do NOT hand it off: see « Client
   calls » below. In both cases carry out the other actions
   decided in the call when a few tool calls settle them. A first contact by mail goes to the Commercial agent as
   its own Twenty card with a note « Pour le premier mail » and a `prochaineAction`; it is never sent from here.
6. Tell the user, in a few lines: where the summary is, what changed in Twenty, and either that the Commercial
   agent has the prospect's follow-up mail (do not ask whether to send it), or, for a client call, the draft and
   the question below.

## Follow-up mail: it belongs to the Commercial agent

After a call, the follow-up mail is written and sent by the Commercial agent on the user's server, not by this
session. That agent reads Twenty only, so the hand-off is two things you write at the end of the call:

- A note titled « Compte rendu d'appel du <date> : <person>, <company> », complete on its own: summary, decisions,
  next steps, then a block « Pour le mail de suivi » with what the user promised to send, the questions he wants
  answered, whether they said `tu` or `vous`, the contact's email, the product facts the mail may rely on, and
  plainly what is missing from the transcript.
- The card's `prochaineAction` starts with « Suivi d'appel : » and `dateProchaineAction` is today. That marker wakes
  the Commercial agent.

### Client calls: nothing leaves without the user's yes

Decision of 28 December 2026, after a recap mail went to a client the user had just spent 45 minutes with, in words
he did not agree with (« j'aurais préféré ne pas lui envoyer de mail de compte rendu, ou que tu me le fasses valider
avant »). A recap mail to someone who was in the call is often unwanted, and its content commits the user.

For a client with a project under way (card at stage MISSION or DEVIS, or the user calls them a client), and for any
call in which he promised no mail:
- write the note in Twenty as usual, but put the block under « Pour le mail de suivi, si Antonin en veut un » and do
  NOT start `prochaineAction` with « Suivi d'appel : » (write the real next step instead, e.g. « Attendre que
  le client envoie ses accès »), so the Commercial agent sends nothing;
- in your final message, say in one line what a mail would be for, show the draft in full if one seems useful, and
  ask whether to send it. Only after his yes, set the « Suivi d'appel : » marker with the validated text in the note.
A prospect call keeps the automatic hand-off: there the mail is expected and was the reason for the rule.

Skip the hand-off when the meeting is private, when no mail is owed (say why in one line), or when the user says he
writes it himself. If he asks you to write the mail here anyway, follow
`the user's own follow-up instructions`, then set the card to waiting for
a reply so the agent does not send a second one.

## Started from the phone

The user may type `/bristol` from his phone, in a session that runs on the Mac. Nothing changes, except: he cannot see
the Mac's screen, so say in one line what you found and that Bristol is listening, and keep every later message short.

For a call made on the phone itself, the Mac must hear both voices. That works when the call rings on the Mac too
(iPhone calls relayed to the Mac, or the Mac version of WhatsApp, FaceTime, Meet). A phone held on speaker next to
the Mac gives one mixed track: everything is written as `Toi:`. In that case follow the call from the meaning of
the sentences, do not trust the share-of-speech figures in `bilan.md`, and say so in the summary.

## Summary of a past meeting

`/bristol summary` summarises a meeting that no session followed.

1. The meeting is the folder given after `summary`. Without one, take the most recent folder of `~/Documents/Bristol`
   that has a `transcript.md` (`ls -t`, not `current`) and say which one you took.
2. Read its `transcript.md`, `bilan.md` and `notes.md` if they exist. If it has `screens/` with images but no
   `screens/.sorted`, sort them first exactly as at the end of a call.
3. Write `summary.md` in that folder as in step 4.3. If it already exists, ask before replacing it.
4. Unless the meeting is private, update Twenty as at the end of a call. Hand the follow-up mail to the Commercial
   agent only if it was a prospect call, the meeting is less than three days old and no mail to the contact has left
   since; for a client call, follow « Client calls ».
5. Tell the user in one line where the summary is and what changed in Twenty.

## Test run

`/bristol essai` checks the whole chain without a real call: `BRISTOL suivre --essai` replays an invented call (a glass
workshop, « Claire ») in the notch. Follow it exactly as a real call (steps 3 and 4.2, 4.3): watch the feed, whisper
notes, write `summary.md` in the folder it printed. Skip the calendar, the screenshots, Twenty and the Commercial
agent: the person does not exist. At the end, tell the user what was whispered and where the summary is.
