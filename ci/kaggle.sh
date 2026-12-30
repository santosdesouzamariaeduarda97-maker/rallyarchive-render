#!/usr/bin/env bash
# Renderiza o video inteiro numa maquina so (Kaggle/Colab), parte por parte.
# Partes ja prontas sao puladas: rodar de novo continua de onde parou.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-/kaggle/working}
mkdir -p "$OUT/parts"
TOTAL=671.8; CHUNK=48
export PRODUCER_PAGE_UNRESPONSIVE_TIMEOUT_MS=600000

echo "== maquina: $(nproc) nucleos, $(free -g | awk '/Mem/{print $2}') GB"
if ! command -v node >/dev/null || [ "$(node -v | cut -d. -f1 | tr -d v)" -lt 20 ]; then
  echo "== instalando Node 22"
  curl -fsSL https://nodejs.org/dist/v22.12.0/node-v22.12.0-linux-x64.tar.xz | tar -xJ -C /usr/local --strip-components=1
fi
command -v ffmpeg >/dev/null || { apt-get update -qq && apt-get install -y -qq ffmpeg; }
apt-get update -qq >/dev/null 2>&1 || true
for pkg in libnss3 libnspr4 libatk1.0-0 libatk-bridge2.0-0 libcups2 libdrm2 libxkbcommon0 libatspi2.0-0 libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libgbm1 libpango-1.0-0 libcairo2 libasound2 fonts-liberation; do
  apt-get install -y -qq "$pkg" >/dev/null 2>&1 || apt-get install -y -qq "${pkg}t64" >/dev/null 2>&1 || echo "aviso: $pkg nao instalado"
done
HF="npx --yes hyperframes@0.10.82"
$HF doctor 2>&1 | tail -15

i=0; s=0
while python3 -c "import sys; sys.exit(0 if $s < $TOTAL - 1e-6 else 1)"; do
  e=$(python3 -c "print(f'{min($s + $CHUNK, $TOTAL):g}')")
  n=$(printf "%02d" $i); f="$OUT/parts/full_part_$n.mp4"
  if [ -n "${PARTS:-}" ] && ! echo " $PARTS " | grep -q " $i "; then :
  elif [ -s "$f" ]; then echo "== parte $n ja pronta"; else
    echo "== parte $n ($s s ate $e s) comecou $(date +%T)"
    t0=$(date +%s)
    $HF render --start $s --end $e --quality delivery --fps 30 --workers auto -o "$f.tmp.mp4" > "$OUT/render_$n.log" 2>&1 &
    pid=$!
    while kill -0 $pid 2>/dev/null; do
      sleep 60
      echo "   [$(date +%T)] parte $n: $(grep -o '@hf-progress {[^}]*}' "$OUT/render_$n.log" | tail -1)"
    done
    wait $pid; rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$f.tmp.mp4" ]; then echo "ERRO na parte $n (codigo $rc):"; tail -30 "$OUT/render_$n.log"; exit 1; fi
    mv "$f.tmp.mp4" "$f"
    echo "== parte $n pronta em $(( $(date +%s) - t0 )) s  ($(( i + 1 ))/14)"
  fi
  i=$((i + 1)); s=$(python3 -c "print(f'{$s + $CHUNK:g}')")
done

if [ -n "${PARTS:-}" ]; then echo "== PRONTO: partes $PARTS em $OUT/parts"; exit 0; fi
echo "== juntando as partes"
cd "$OUT" && bash "$OLDPWD/ci/merge.sh" parts RallyArchive_Julia_Bergmann.mp4 && \
  ffmpeg -v info -i RallyArchive_Julia_Bergmann.mp4 -vf "blackdetect=d=1:pix_th=0.05" -an -f null - 2>&1 | grep blackdetect | tail -10
echo "== PRONTO: $OUT/RallyArchive_Julia_Bergmann.mp4"
