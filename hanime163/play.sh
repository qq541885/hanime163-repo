#!/bin/sh
# H动画 · 播放器(mpv)  用法: play.sh <url>
# mpv 本体自带完整的退出与控件，这里只负责按词典笔的参数把它拉起来。
# 参数抄自 zhuifan_xiaozhan/watch.sh —— 那套是照这台笔调的：
#   关硬解、wlshm 直出、小缓存、短探测，避免 RK 芯片上卡顿。

MPV='/userdisk/mpv/mpv'
UA='Mozilla/5.0 (Linux; Android 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
REF='https://www.hanime163.com/'
MARK='HANIME_MPV'
LOG=/tmp/hanime_play.log

URL="$1"
[ -z "$URL" ] && exit 1

export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/var/run}"
export QT_QPA_PLATFORM=wayland

setsid "$MPV" --title="$MARK" --fs \
    --cache=yes --cache-secs=3 --demuxer-readahead-secs=3 \
    --cache-pause=no --cache-pause-initial=no \
    --demuxer-max-bytes=16M --demuxer-max-back-bytes=4M \
    --demuxer-lavf-analyzeduration=0.5 --demuxer-lavf-probesize=500000 \
    --hr-seek=no --msg-level=all=error --network-timeout=5 \
    --hwdec=no --vo=wlshm \
    --referrer="$REF" --user-agent="$UA" \
    "$URL" >>"$LOG" 2>&1 &

exit 0
