#!/bin/bash
# Transcrit les pistes de synthèse de sorties/voix avec whisper (modèle déjà présent dans ~/.cache/whisper).
# Travail court (trois pistes de 3 min 30 de voix de synthèse, moins de deux minutes de calcul), coupé d'office à 4 min.
#   LOURD_FILE=court bash ~/Documents/ops-runner/logs/lourd.sh bash outils/whisper.sh
cd "$(dirname "$0")/.." || exit 1
modele="$HOME/.cache/whisper/ggml-large-v3-turbo-q5_0.bin"
[ -f "$modele" ] || { echo "Modèle whisper absent : $modele"; exit 1; }
( sleep 240; pkill -f "whisper-cli -m $modele" ) & garde=$!
echo "=== whisper $(date '+%F %T') ; batterie : $(pmset -g batt | tail -1 | awk '{print $3}')" > sorties/voix/whisper.log
echec=0
for piste in toi eux toi-echo; do
  # L'ancienne transcription s'efface d'abord : un échec ne doit pas laisser croire à un résultat neuf.
  rm -f "sorties/voix/$piste.json"
  s=$(python3 -c 'import time; print(time.time())')
  whisper-cli -m "$modele" -l fr -t 4 -oj -of "sorties/voix/$piste" -f "sorties/voix/$piste.wav" > "sorties/voix/$piste.txt" 2> "sorties/voix/$piste.err"
  code=$?
  e=$(python3 -c 'import time; print(time.time())')
  if [ "$code" != "0" ] || [ ! -s "sorties/voix/$piste.json" ]; then echec=1; fi
  echo "$piste : code $code ; $(python3 -c "print(round($e-$s,1))") s ; $(grep -E 'load time|total time' "sorties/voix/$piste.err" | tr -s ' ' | tr '\n' ';')" >> sorties/voix/whisper.log
done
# Trois phrases seules, pour mesurer le délai d'une phrase (chargement du modèle compris, donc un majorant).
for clip in 05-eux 13-eux 21-eux; do
  s=$(python3 -c 'import time; print(time.time())')
  whisper-cli -m "$modele" -l fr -t 4 -nt -f "sorties/voix/clips/$clip.wav" > "sorties/voix/clip-$clip.txt" 2> "sorties/voix/clip-$clip.err"
  e=$(python3 -c 'import time; print(time.time())')
  echo "clip $clip : $(python3 -c "print(round($e-$s,2))") s ; $(grep -E 'load time|encode time|total time' "sorties/voix/clip-$clip.err" | tr -s ' ' | tr '\n' ';') ; $(tr -s ' \n' ' ' < "sorties/voix/clip-$clip.txt")" >> sorties/voix/whisper.log
done
kill $garde 2>/dev/null
cat sorties/voix/whisper.log
if [ "$echec" != "0" ]; then echo "Au moins une piste n'a pas été transcrite."; exit 1; fi
