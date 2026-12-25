#!/bin/sh
# Run with: sh scripts/playback/verify-hevc-fmp4.sh tmp/hevc-fmp4
# Copies synthetic untagged HEVC Main 10 and AV1 10-bit, each with AC-3 5.1, from Matroska into
# fMP4 HLS, as the :audio_conversion plan does, from the start and after a seek.
set -eu

directory=${1:?Pass a disposable output directory under tmp/}
mkdir -p "$directory"
for codec in hevc av1; do
source="$directory/$codec.mkv"
case $codec in
  hevc)
    encoder='-c:v libx265 -preset ultrafast -x265-params pools=1:frame-threads=1:keyint=48:open-gop=1:bframes=3:scenecut=0:log-level=error'
    tag_args='-tag:v hvc1'
    video_stream='hevc|Main 10|hvc1' ;;
  av1)
    encoder='-c:v libsvtav1 -preset 12 -g 48'
    tag_args=
    video_stream='av1|Main|av01' ;;
esac

# $encoder and $tag_args are lists of options: expand them unquoted.
ffmpeg -y -hide_banner -loglevel error \
  -f lavfi -i testsrc2=size=640x266:rate=24000/1001 \
  -f lavfi -i sine=frequency=440:sample_rate=48000 -t 12 \
  $encoder -pix_fmt yuv420p10le \
  -c:a ac3 -ac 6 -b:a 384k "$source"

for seek in 0.000 5.000; do
  output="$directory/$codec-seek-$seek"
  rm -rf "$output"
  mkdir -p "$output"

  # Keep in sync with FfmpegArgs.for/5 for a copied (:fmp4) plan; -re is dropped offline.
  ffmpeg -hide_banner -nostdin -nostats -loglevel error -ss "$seek" -noaccurate_seek -i "$source" \
    -map 0:0 -map 0:1 -sn -dn \
    -c:v copy $tag_args \
    -bsf:v 'noise=drop=if(eq(n\,0)\,st(0\,pts)*0\,lt(pts\,ld(0)))' \
    -c:a aac -profile:a aac_low -b:a 128k -ar 48000 -ac 2 \
    -f hls -hls_segment_type fmp4 -hls_segment_options movflags=+negative_cts_offsets \
    -hls_fmp4_init_filename init.mp4 \
    -hls_segment_filename "$output/seg-%06d.m4s" \
    -hls_time 4 -hls_list_size 12 -hls_delete_threshold 2 \
    -hls_flags delete_segments+temp_file "$output/index.m3u8"

  streams=$(ffprobe -v error -show_entries stream=codec_name,codec_tag_string,profile \
    -of compact=p=0:nk=1 "$output/init.mp4")
  echo "$streams" | grep -qx "$video_stream" || { echo "init.mp4 video: $streams"; exit 1; }
  echo "$streams" | grep -q '^aac|.*|mp4a$' || { echo "init.mp4 audio: $streams"; exit 1; }
  grep -qx '#EXT-X-MAP:URI="init.mp4"' "$output/index.m3u8"
  grep -qx 'seg-[0-9]\{6\}\.m4s' "$output/index.m3u8"
  if grep -v '^#' "$output/index.m3u8" | grep -qvx 'seg-[0-9]\{6\}\.m4s'; then
    echo "Unexpected playlist entry"; exit 1
  fi
  if ls "$output" | grep -q '\.tmp$'; then echo "Temporary files remain"; exit 1; fi
  for segment in $(grep -v '^#' "$output/index.m3u8"); do test -s "$output/$segment"; done
  # Keyframes are 2 s apart, so seek 5 lands 1 s after one: without the fix the first audio packet is 1 s after the first
  # video packet. Allow the B-frame reorder delay plus the dropped leading frames (about 0.3 s here); the gap to catch is the 1 s one.
  first=$(cat "$output/init.mp4" "$output/seg-000000.m4s" > "$output/first.mp4"; \
    ffprobe -v error -show_entries packet=codec_type,pts_time -of csv=p=0 "$output/first.mp4" | sort -t, -k1,1 -k2,2n)
  video_pts=$(echo "$first" | awk -F, '$1=="video"{print $2; exit}')
  audio_pts=$(echo "$first" | awk -F, '$1=="audio"{print $2; exit}')
  awk -v v="$video_pts" -v a="$audio_pts" 'BEGIN { d = v - a; if (d < 0) d = -d; exit !(d < 0.5) }' \
    || { echo "seek $seek: first video pts $video_pts and audio pts $audio_pts differ"; exit 1; }
  # Open-GOP keyframes (CRA) are followed by leading frames that precede them in presentation order and cannot be decoded
  # after a seek: the first video packet must present first.
  lowest_pts=$(echo "$first" | awk -F, '$1=="video"{print $2; exit}')
  first_pts=$(ffprobe -v error -select_streams v:0 -show_entries packet=pts_time -of csv=p=0 "$output/first.mp4" | head -n 1)
  [ "$first_pts" = "$lowest_pts" ] || { echo "seek $seek: leading frames before the keyframe ($first_pts > $lowest_pts)"; exit 1; }
  errors=$(ffmpeg -nostdin -v error -i "$output/index.m3u8" -f null - 2>&1) || { echo "$errors"; exit 1; }
  [ -z "$errors" ] || { echo "$codec seek $seek: decode errors: $errors"; exit 1; }
  echo "$codec seek $seek: $(grep -c '^seg-' "$output/index.m3u8") fMP4 segments, ${video_stream##*|} + AAC"
done
done
