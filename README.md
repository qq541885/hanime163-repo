# H动画 · hanime163 客户端（词典笔插件）

给有道词典笔（YDP02X / PenMods）用的 hanime163.com 客户端。列表、搜索、详情、播放全在笔上完成，不需要连电脑。

> 这是一个 PenMods 插件。安装前你需要已经刷好 PenMods 并拿到插件目录的写权限。

---

## 它能做什么

| 功能 | 说明 |
|---|---|
| **首页列表** | 抓 `/enter`，解析视频卡片：封面、标题、时长、点赞率、播放次数 |
| **搜索** | 点顶部「搜」调系统键盘输关键词，走 `/search?query=` |
| **详情页** | 封面、完整标题、可用画质档位 |
| **播放** | 交给笔上的 mpv，全屏。参数按 RK 芯片调过 |
| **自动最低画质** | 320×170 的屏，480p 足够，起播快、不卡 |

一次最多解析 40 条，自动跳过首页那种广告占位卡片（`disp-item` 那种）。

---

## 安装

### 方式一：zip 包（推荐）

把 `hanime163.zip` 放到笔的插件目录：

```sh
adb push hanime163.zip /userdisk/PenMods/plugins/
```

然后重启笔的主程序（或者直接用 PenMods 的插件管理器装）。重启后主界面会出现「H动画」。

### 方式二：目录

```sh
adb push hanime163 /userdisk/PenMods/plugins/
adb shell "chmod 755 /userdisk/PenMods/plugins/hanime163/play.sh"
```

重启主程序：

```sh
adb shell "kill -TERM \$(pidof YoudaoDictPen)"
```

---

## 使用

1. 主界面点「H动画」
2. 等列表加载（第一次要拉一次首页，约 1 秒）
3. 点任意一条进详情页，自动取播放地址
4. 点「▶ 播放」，mpv 全屏起播
5. 退出 mpv 就回到详情页

搜索：列表页右上「搜」→ 系统键盘输词 → 回车。

---

## 技术实现

### 站点结构

扒下来是这样的：

```
列表页  https://www.hanime163.com/enter
        https://www.hanime163.com/search?query=<关键词>

卡片    div.horizontal-card
          a.video-link[href="/watch?v=<id>"]
            img.main-thumb[src=<封面，带签名>]
            div.duration            → 08:30
            div.stats-container     → 点赞率 / 播放次数
          div.title                 → 标题

详情页  https://www.hanime163.com/watch?v=<id>
        <source src="…-720p.mp4?secure=…" size="720">

视频    mp4 直链，不是 m3u8
        请求会 302 跳到 CDN（*.vckeepw.top），返回 206 + video/mp4
```

### 两个要注意的坑

**一、签名有时效**

`secure=xxx,1796850061` 里的数字是过期时间戳。所以**每次播放前都要重新抓一次 `/watch` 页**拿新地址，不能用缓存的。

**二、整站要过年龄验证**

直接访问 `/` 会返回 500 + 一个验证页。访问 `/enter` 就进了。

### 抓取方式

`curl` 落到 `data/*.html`，再 `head -c 400000` 读回来，JS 正则解析。不依赖任何外部库。

```sh
curl -s -m 25 -A "Mozilla/5.0 (Linux; Android 9) …" \
     -o data/watch.html "https://www.hanime163.com/watch?v=409688"
```

### 播放：为什么是 mpv

笔上有三种播放器，逐个试过：

| 方案 | 结果 |
|---|---|
| `MediaPlayer` + `VideoOutput`（QtMultimedia） | **出不了画面**。这台笔的 QtMultimedia 只编了音频后端，没有 GStreamer 视频 |
| `FFmpegPlayer 1.0`（哔哩插件带的模块） | 能出画面，但多背一个 12.9MB 的 so，且和 mpv 的播放体验不一致 |
| **mpv（`/userdisk/mpv/mpv`）** | **最终选择**。笔上本来就带，参数照 `zhuifan_xiaozhan/watch.sh` 那套调过 |

`play.sh` 里的参数是关键：

```sh
export WAYLAND_DISPLAY=wayland-0
export XDG_RUNTIME_DIR=/var/run
export QT_QPA_PLATFORM=wayland

setsid /userdisk/mpv/mpv --title=HANIME_MPV --fs \
    --cache=yes --cache-secs=3 --demuxer-readahead-secs=3 \
    --cache-pause=no --cache-pause-initial=no \
    --demuxer-max-bytes=16M --demuxer-max-back-bytes=4M \
    --demuxer-lavf-analyzeduration=0.5 --demuxer-lavf-probesize=500000 \
    --hr-seek=no --msg-level=all=error --network-timeout=5 \
    --hwdec=no --vo=wlshm \
    --referrer="https://www.hanime163.com/" --user-agent="$UA" \
    "$URL" >>/tmp/hanime_play.log 2>&1 &
```

几条不能省的：

- `--vo=wlshm` —— wayland 共享内存直出。不写这条在笔上是黑屏
- `--hwdec=no` —— RK 芯片硬解会花屏。软解靠 `--vd-lavc-threads` 顶
- `--demuxer-lavf-probesize=500000` —— 缩短起播探测，不然要黑屏等好几秒
- `--referrer` / `--user-agent` —— CDN 的签名链会校验来源
- `setsid` —— 脱离父进程，插件关了也不影响播放

退出不管：mpv 本体自带完整控件，怎么退是它自己的事。

---

## 目录结构

```
hanime163/
├── metadata.json      插件元信息
├── main.qml           界面与逻辑（约 510 行）
├── play.sh            mpv 启动脚本
└── data/              运行时缓存（自动创建，不进包）
    ├── home.html
    ├── search.html
    └── w<id>.html
```

`metadata.json`：

```json
{
    "id": "com.penmods.hanime163",
    "name": "H动画",
    "version": "1.0.0",
    "author": "Xs",
    "main_qml": "main.qml"
}
```

---

## 已知问题

- **没有翻页**。首页一次拿 40 条，搜索也是。要更多得靠改关键词
- **没有收藏 / 历史**。看完就没了
- **没有分类筛选**。站点有 `/cn`、`/domestic` 这些入口，没接
- **搜索是整站搜**，不区分番剧 / UP 主 / 标签

有需要的话可以往里加，接口都是现成的。

---

## 调试

播放起不来看日志：

```sh
adb shell "tail -40 /tmp/hanime_play.log"
```

页面抓没抓下来：

```sh
adb shell "ls -l /userdisk/PenMods/plugins/hanime163/data/"
```

`home.html` 应该是 24 万字节上下。如果是 0 或者几百字节，说明网络没通，或者站点的验证页变了。

---

## 免责声明

本项目只是把网页内容在笔上重新排布，不存储、不分发任何视频文件。所有内容来自 hanime163.com。使用前请确认你对所访问内容的合法性有独立判断。

代码以 MIT 协议开源，仅供学习 PenMods 插件开发参考。
