#!/usr/bin/env bash
# Renderiza as 14 partes em paralelo numa maquina grande (GitHub Codespaces).
# Partes prontas sao puladas e enviadas para a release "render-assets".
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD; OUT=$ROOT/out; mkdir -p "$OUT/parts"
export PRODUCER_PAGE_UNRESPONSIVE_TIMEOUT_MS=600000
CORES=$(nproc); W=${W:-4}; JOBS=${JOBS:-$(( CORES / W > 0 ? CORES / W : 1 ))}
echo "== maquina: $CORES nucleos, $(free -g | awk '/Mem/{print $2}') GB -> $JOBS partes ao mesmo tempo, $W workers cada"
command -v ffmpeg >/dev/null || { sudo apt-get update -qq && sudo apt-get install -y -qq ffmpeg; }
sudo apt-get update -qq >/dev/null 2>&1 || true
for pkg in libnss3 libnspr4 libatk1.0-0 libatk-bridge2.0-0 libcups2 libdrm2 libxkbcommon0 libatspi2.0-0 libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libgbm1 libpango-1.0-0 libcairo2 libasound2 fonts-liberation; do
  sudo apt-get install -y -qq "$pkg" >/dev/null 2>&1 || sudo apt-get install -y -qq "${pkg}t64" >/dev/null 2>&1 || true
done
export HF="npx --yes hyperframes@0.10.82"
$HF doctor 2>&1 | tail -6
gh release view render-assets >/dev/null 2>&1 || gh release create render-assets --title "Render" --notes "Partes do video" >/dev/null 2>&1 || true

part() {
  i=$1; n=$(printf "%02d" $i); f="$OUT/parts/full_part_$n.mp4"
  s=$(python3 -c "print(f'{$i*48:g}')"); e=$(python3 -c "print(f'{min($i*48+48, 671.8):g}')")
  [ -s "$f" ] && { echo "== parte $n ja pronta"; return 0; }
  echo "== parte $n ($s-$e s) comecou $(date +%T)"; t0=$(date +%s)
  for try in 1 2; do
    $HF render --start $s --end $e --quality delivery --fps 30 --workers $W -o "$f.tmp.mp4" > "$OUT/render_$n.log" 2>&1 && [ -s "$f.tmp.mp4" ] && break
    echo "!! parte $n falhou (tentativa $try)"; tail -8 "$OUT/render_$n.log"
  done
  [ -s "$f.tmp.mp4" ] || return 1
  mv "$f.tmp.mp4" "$f"
  echo "== parte $n pronta em $(( $(date +%s) - t0 )) s"
  gh release upload render-assets "$f" --clobber >/dev/null 2>&1 && echo "   parte $n enviada" || echo "   parte $n NAO enviada"
}
export -f part; export OUT W

( while sleep 60; do
    line="[$(date +%T)]"
    for l in "$OUT"/render_*.log; do [ -f "$l" ] || continue
      p=$(grep -o '"done":[0-9]*,"total":[0-9]*' "$l" | tail -1); [ -n "$p" ] && line="$line $(basename $l .log | cut -d_ -f2):$p"
    done; echo "$line $(ls "$OUT"/parts/*.mp4 2>/dev/null | wc -l)/14 prontas"
  done ) &
mon=$!
seq 0 13 | xargs -P "$JOBS" -I{} bash -c 'part {}'
kill $mon 2>/dev/null
cnt=$(ls "$OUT"/parts/full_part_*.mp4 2>/dev/null | wc -l)
echo "== $cnt/14 partes prontas"
[ "$cnt" -eq 14 ] || { echo "Faltam partes. Rode de novo: bash ci/codespace.sh"; exit 1; }
cd "$OUT" && bash "$ROOT/ci/merge.sh" parts RallyArchive_Julia_Bergmann.mp4 && \
  gh release upload render-assets RallyArchive_Julia_Bergmann.mp4 --clobber && echo "== PRONTO e enviado"
