#!/usr/bin/env bash
# Junta as partes: video copiado sem recodificar, audio de cada parte cortado
# no tamanho exato e emendado em WAV, depois convertido para AAC uma unica vez.
set -euo pipefail
dir=$1; out=$2
TOTAL=${TOTAL:-671.8}; CHUNK=${CHUNK:-48}; FPS=30
: > v.txt; : > a.txt; frames=0; i=0
for f in $(ls "$dir"/full_part_*.mp4 | sort); do
  len=$(python3 -c "print(f'{min($CHUNK, $TOTAL - $i*$CHUNK):.6f}')")
  want=$(python3 -c "print(round($len*$FPS))")
  got=$(ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$f")
  echo "$f len=$len frames=$got (esperado $want)"
  [ "$got" = "$want" ] || { echo "ERRO: quadros diferentes em $f"; exit 1; }
  frames=$((frames + got))
  ffmpeg -v error -y -i "$f" -map 0:a:0 -af "apad,atrim=0:$len" -ar 48000 -ac 2 -c:a pcm_s16le "a_$i.wav"
  echo "file '$PWD/$f'" >> v.txt
  echo "file '$PWD/a_$i.wav'" >> a.txt
  i=$((i + 1))
done
expected=$(python3 -c "print(round($TOTAL*$FPS))")
echo "partes=$i quadros=$frames esperado=$expected"
[ "$frames" = "$expected" ] || { echo "ERRO: total de quadros"; exit 1; }
ffmpeg -v error -y -f concat -safe 0 -i v.txt -map 0:v -c copy video.mp4
ffmpeg -v error -y -f concat -safe 0 -i a.txt -c copy audio.wav
ffmpeg -v error -y -i video.mp4 -i audio.wav -map 0:v -map 1:a -c:v copy -c:a aac -b:a 320k -shortest -movflags +faststart "$out"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate:format=duration,size -of compact "$out"
