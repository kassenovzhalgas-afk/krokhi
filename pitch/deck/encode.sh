#!/usr/bin/env bash
# Кадры из game/tools/deck_render.gd → видео и картинки для презентации.
#   bash pitch/deck/encode.sh <папка с кадрами>
# Глюк — MP4 на чёрном (на слайде накладывается режимом screen), крохи — WebM VP9 с альфой.
set -e
F="$1"; OUT="$(cd "$(dirname "$0")" && pwd)/media"; mkdir -p "$OUT"
X=12 # кадров склейки петли
GW=900; GH=1000
h264() { local o="$1"; shift; ffmpeg -v error -y "$@" -c:v libx264 -crf 22 -preset slow -tune animation -pix_fmt yuv420p -g 30 -movflags +faststart "$o"; }
# петля: хвост петли плавно переходит в кадры перед её началом → шов не виден
loopmix() { # $1 петля, $2 пред-кадры, $3 кол-во кадров петли
  local cut=$(( $3 - X ))
  echo "[0]split[a][b];[a]trim=end_frame=$cut,setpts=PTS-STARTPTS[h];[b]trim=start_frame=$cut,setpts=PTS-STARTPTS[t];[t][1]blend=all_expr='A*(1-(N+1)/$X)+B*((N+1)/$X)'[m];[h][m]concat=n=2:v=1:a=0"
}
for c in g_intro g_tp_out g_tp_in g_point; do
  h264 "$OUT/$c.mp4" -framerate 30 -start_number 0 -i "$F/$c/%04d.png" -vf "scale=$GW:$GH:flags=lanczos"
done
for c in g_loop g_loop2; do
  n=$(ls "$F/$c" | wc -l)
  h264 "$OUT/$c.mp4" -framerate 30 -start_number 0 -i "$F/$c/%04d.png" -framerate 30 -start_number 0 -i "$F/${c}_pre/%04d.png" \
    -filter_complex "$(loopmix $c ${c}_pre $n),scale=$GW:$GH:flags=lanczos[o]" -map "[o]"
done
# постеры Глюка (для PDF и запасного режима)
ffmpeg -v error -y -i "$F/g_loop/0000.png" -vf "scale=$GW:$GH:flags=lanczos" -q:v 3 "$OUT/g_still.jpg"
ffmpeg -v error -y -i "$F/g_tp_in/0143.png" -vf "scale=$GW:$GH:flags=lanczos" -q:v 3 "$OUT/g_still2.jpg"
ffmpeg -v error -y -i "$F/g_point/0060.png" -vf "scale=$GW:$GH:flags=lanczos" -q:v 3 "$OUT/g_point.jpg"
ffmpeg -v error -y -i "$F/g_tp_in/0060.png" -vf "scale=$GW:$GH:flags=lanczos" -q:v 3 "$OUT/g_surge.jpg"
# крохи
vp9() { local o="$1"; shift; ffmpeg -v error -y "$@" -c:v libvpx-vp9 -pix_fmt yuva420p -b:v 0 -crf 32 -auto-alt-ref 0 -row-mt 1 -deadline good -cpu-used 2 "$o"; }
for h in Iskra Stella Volt; do
  vp9 "$OUT/h_${h}_cheer.webm" -framerate 30 -start_number 0 -i "$F/h_${h}_cheer/%04d.png" -vf "scale=570:750:flags=lanczos"
  n=$(ls "$F/h_${h}_loop" | wc -l)
  vp9 "$OUT/h_${h}_loop.webm" -framerate 30 -start_number 0 -i "$F/h_${h}_loop/%04d.png" -framerate 30 -start_number 0 -i "$F/h_${h}_loop_pre/%04d.png" \
    -filter_complex "$(loopmix x y $n),scale=570:750:flags=lanczos[o]" -map "[o]"
  ffmpeg -v error -y -i "$F/h_${h}_loop/0030.png" -vf "scale=570:750:flags=lanczos" "$OUT/h_${h}.png"
  # бегущий кроха для линии внизу: 24 кадра в ряд
  ffmpeg -v error -y -start_number 0 -i "$F/r_${h}/%04d.png" -vf "scale=150:165:flags=lanczos,tile=24x1" -frames:v 1 -c:v libwebp -lossless 0 -q:v 82 -pix_fmt yuva420p "$OUT/r_${h}.webp"
done
ls -la "$OUT"
