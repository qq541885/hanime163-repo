import QtQuick 2.15

/* ============================================================
   H动画  hanime163 客户端  v1.2
   320 x 170

   列表 / 搜索 / 详情 / 内置播放器
   播放交给 mpv（/userdisk/mpv），参数照 zhuifan_xiaozhan/watch.sh 那套
   针对词典笔调过的：关硬解、wlshm 直出、小缓存、短探测。
   画质自动取最低那档 —— 320x170 的屏，480p 足够，加载还快。
   ============================================================ */

Rectangle {
    id: root
    width: 320
    height: 170
    color: "#0B0B0F"
    focus: true

    signal backButtonClicked()

    readonly property string ff: (typeof qmlGlobal !== "undefined" && qmlGlobal.fontFamilyZhCn)
                                 ? qmlGlobal.fontFamilyZhCn : "Microsoft YaHei"
    readonly property string site: "https://www.hanime163.com"
    readonly property string pluginDir: "/userdisk/PenMods/plugins/hanime163"
    readonly property string dataDir: pluginDir + "/data"
    readonly property string ua: "Mozilla/5.0 (Linux; Android 9) AppleWebKit/537.36 Chrome/120"

    readonly property color cBg: "#0B0B0F"
    readonly property color cPanel: "#14141C"
    readonly property color cSel: "#22223A"
    readonly property color cLine: "#26263A"
    readonly property color cInk: "#E8E8F0"
    readonly property color cDim: "#8A8AA0"
    readonly property color cFaint: "#55556A"
    readonly property color cAcc: "#FF4D7D"

    property var sh: (typeof shell !== "undefined" && shell) ? shell : null

    property string page: "list"
    property var items: []
    property int sel: 0
    property bool loading: false
    property string status: ""
    property string listKind: "home"
    property string query: ""

    property string curId: ""
    property string curTitle: ""
    property string curCover: ""
    property var sources: []
    property int srcSel: 0

    property bool osdOn: true
    property string playErr: ""

    /* ─────────── 工具 ─────────── */

    function qq(s) { return '"' + ("" + s).replace(/"/g, '\\"') + '"' }

    function shOut(cmd) {
        if (!sh) return ""
        try {
            var r = sh.execWithResult(cmd)
            return (r && r.stdout !== undefined) ? ("" + r.stdout) : ""
        } catch (e) { return "" }
    }

    function ensureDir() { shOut("mkdir -p " + qq(dataDir)) }

    function decodeEnt(s) {
        var t = "" + s
        t = t.replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
        t = t.replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, " ")
        t = t.replace(/&#(\d+);/g, function (m, d) { return String.fromCharCode(parseInt(d, 10)) })
        return t.replace(/^\s+|\s+$/g, "")
    }

    function parseCards(html) {
        var out = []
        var seen = {}
        var reW = /\/watch\?v=(\d+)/g
        var m
        while ((m = reW.exec(html)) !== null) {
            var id = m[1]
            if (seen[id]) continue
            seen[id] = 1
            var seg = html.substring(m.index, Math.min(html.length, m.index + 1400))
            var cov = seg.match(/class="main-thumb"[^>]*src="([^"]+)"/)
            var dur = seg.match(/class="duration">\s*([^<]{1,12})/)
            var tit = seg.match(/class="title">\s*([\s\S]{1,300}?)<\/div>/)
            var up = seg.match(/class="stat-item">\s*([\d.]+%|[\d,]+次)/)
            if (!cov && !tit) continue
            var title = tit ? decodeEnt(tit[1].replace(/<[^>]+>/g, "")) : ("#" + id)
            if (title === "") title = "#" + id
            out.push({
                id: id,
                title: title.length > 90 ? title.substring(0, 90) + "…" : title,
                cover: cov ? decodeEnt(cov[1]) : "",
                dur: dur ? decodeEnt(dur[1]) : "",
                up: up ? up[1] : ""
            })
            if (out.length >= 40) break
        }
        return out
    }

    function fetchList(url, fname, kind, q) {
        if (loading) return
        loading = true
        status = ""
        listKind = kind
        query = q || ""
        page = "list"
        ensureDir()
        var f = dataDir + "/" + fname
        shOut("curl -s -m 25 -A " + qq(ua) + " -o " + qq(f) + " " + qq(url) + " 2>/dev/null; echo done")
        var html = ""
        try { html = shOut("head -c 400000 " + qq(f) + " 2>/dev/null") } catch (e) { html = "" }
        items = parseCards(html)
        sel = 0
        loading = false
        status = items.length ? "" : "没抓到内容，检查网络"
    }

    function loadHome() { fetchList(site + "/enter", "home.html", "home", "") }
    function doSearch(q) { fetchList(site + "/search?query=" + encodeURIComponent(q), "search.html", "search", q) }

    /* ─────────── 键盘 ─────────── */

    property bool kbPending: false

    function askSearch() {
        if (kbPending) return
        if (typeof qmlCreateComponent !== "function") { status = "键盘不可用"; return }
        kbPending = true
        var comp = qmlCreateComponent("YInputPage")
        if (!comp) { kbPending = false; return }
        var mount = function (c2) {
            var host = (typeof pagePopHelper !== "undefined" && pagePopHelper) ? pagePopHelper.containerItem : root
            var inc = c2.incubateObject(host)
            var setup = function (kp) {
                if (!kp) { kbPending = false; return }
                try { qmlGlobal.inputPageShowing = true } catch (e) {}
                kp.backButtonClicked.connect(function () {
                    try { qmlGlobal.inputPageShowing = false } catch (e) {}
                    try { kp.todoDestroy() } catch (e) {}
                    kbPending = false
                })
                kp.inputFinished.connect(function (content) {
                    try { qmlGlobal.inputPageShowing = false } catch (e) {}
                    try { kp.todoDestroy() } catch (e) {}
                    kbPending = false
                    var t = ("" + (content || "")).replace(/^\s+|\s+$/g, "")
                    if (t !== "") root.doSearch(t)
                })
                try { kp.enterText(root.query || "") } catch (e) {}
                try { kp.show() } catch (e) {}
            }
            if (inc.status === Component.Ready) setup(inc.object)
            else inc.onStatusChanged = function (st) { if (st === Component.Ready) setup(inc.object); else kbPending = false }
        }
        if (comp.status === Component.Ready) mount(comp)
        else comp.statusChanged.connect(function () {
            if (comp.status === Component.Ready) mount(comp)
            else if (comp.status === Component.Error) { kbPending = false; status = "键盘加载失败" }
        })
    }

    /* ─────────── 详情 ─────────── */

    function openDetail(id) {
        curId = id
        curTitle = ""
        curCover = ""
        sources = []
        srcSel = 0
        status = "正在取播放地址…"
        page = "detail"

        var it = null
        for (var i = 0; i < items.length; i++) if (items[i].id === id) { it = items[i]; break }
        if (it) { curTitle = it.title; curCover = it.cover }

        ensureDir()
        var f = dataDir + "/w" + id + ".html"
        shOut("curl -s -m 25 -A " + qq(ua) + " -o " + qq(f) + " " + qq(site + "/watch?v=" + id) + " 2>/dev/null; echo done")

        var html = ""
        try { html = shOut("head -c 420000 " + qq(f) + " 2>/dev/null") } catch (e) { html = "" }

        var tt = html.match(/<title>\s*([\s\S]{1,300}?)\s*<\/title>/)
        if (tt) {
            var t2 = decodeEnt(tt[1].replace(/<[^>]+>/g, ""))
            var cut = t2.indexOf(" - ")
            if (cut > 0) t2 = t2.substring(0, cut)
            if (t2 !== "") curTitle = t2.length > 100 ? t2.substring(0, 100) + "…" : t2
        }

        var out = []
        var re = /<source\s+src="([^"]+)"[^>]*size="(\d+)"/g
        var m
        while ((m = re.exec(html)) !== null) out.push({ url: decodeEnt(m[1]), size: parseInt(m[2], 10) || 0 })
        out.sort(function (a, b) { return a.size - b.size })
        sources = out
        srcSel = 0
        for (var k = 0; k < out.length; k++) if (out[k].size === 720) { srcSel = k; break }
        status = out.length ? "" : "这个页面没找到播放源"
    }

    /* ─────────── 播放 ─────────── */

    function curQuality() {
        if (srcSel < 0 || srcSel >= sources.length) return "?"
        return sources[srcSel].size + "p"
    }

    function startPlay() {
        if (sources.length === 0) return
        srcSel = 0                      // sources 按 size 升序，第 0 个就是最低档
        var url = sources[srcSel].url
        if (!url) { status = "地址是空的"; return }
        playErr = ""
        page = "play"
        var cmd = "sh " + qq(pluginDir + "/play.sh") + " " + qq(url) + " >/dev/null 2>&1"
        try { sh.startDetached(cmd) }
        catch (e) { playErr = "启动 mpv 失败：" + e }
    }

    Component.onCompleted: loadHome()
    Component.onDestruction: { try { player.stop() } catch (e) {} }

    /* ═══════════ 列表页 ═══════════ */

    Item {
        anchors.fill: parent
        visible: root.page === "list"

        Rectangle {
            width: parent.width; height: 22; color: cPanel
            Rectangle { width: parent.width; height: 1; color: cLine; anchors.bottom: parent.bottom }
            Text {
                x: 8; anchors.verticalCenter: parent.verticalCenter
                width: 118
                text: root.listKind === "search" ? ("搜：" + root.query) : "最新"
                color: cInk; font.family: ff; font.pixelSize: 10; font.bold: true
                elide: Text.ElideRight
            }
            Text {
                x: 132; anchors.verticalCenter: parent.verticalCenter
                text: root.loading ? "载入中…" : (root.items.length + " 条")
                color: cFaint; font.family: ff; font.pixelSize: 8
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Rectangle {
                    width: 34; height: 16; radius: 4
                    color: srchMa.pressed ? cSel : "#1C1C28"
                    border.width: 1; border.color: cLine
                    Text { anchors.centerIn: parent; text: "搜"; color: cDim; font.family: ff; font.pixelSize: 8 }
                    MouseArea { id: srchMa; anchors.fill: parent; onClicked: root.askSearch() }
                }
                Rectangle {
                    width: 34; height: 16; radius: 4
                    color: homeMa.pressed ? cSel : "#1C1C28"
                    border.width: 1; border.color: cLine
                    Text { anchors.centerIn: parent; text: "首页"; color: cDim; font.family: ff; font.pixelSize: 8 }
                    MouseArea { id: homeMa; anchors.fill: parent; onClicked: root.loadHome() }
                }
            }
        }

        ListView {
            id: lv
            anchors.top: parent.top
            anchors.topMargin: 22
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 20
            width: parent.width
            clip: true
            spacing: 2
            model: root.items
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                width: lv.width
                height: 40
                color: root.sel === index ? cSel : "transparent"

                Rectangle {
                    x: 8; y: 4
                    width: 56; height: 32
                    radius: 4
                    color: "#1A1A26"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: modelData.cover || ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 56
                        sourceSize.height: 32
                    }
                }
                Text {
                    x: 70; y: 5
                    width: parent.width - 80
                    text: modelData.title
                    color: root.sel === index ? cInk : cDim
                    font.family: ff; font.pixelSize: 9
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
                Text {
                    x: 70; y: 28
                    text: modelData.dur + (modelData.up ? ("    " + modelData.up) : "")
                    color: cFaint; font.family: ff; font.pixelSize: 8
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { root.sel = index; root.openDetail(modelData.id) }
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width; height: 20
            color: cPanel
            Rectangle { width: parent.width; height: 1; color: cLine }
            Text {
                x: 8; y: 4
                width: parent.width - 60
                text: root.status === "" ? "上下滑 · 点开播放" : root.status
                color: root.status === "" ? cFaint : cAcc
                font.family: ff; font.pixelSize: 8
                elide: Text.ElideRight
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 8
                y: 4
                text: "退出"
                color: cDim; font.family: ff; font.pixelSize: 8
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    onClicked: root.backButtonClicked()
                }
            }
        }
    }

    /* ═══════════ 详情页 ═══════════ */

    Item {
        anchors.fill: parent
        visible: root.page === "detail"

        Rectangle {
            width: parent.width; height: 22; color: cPanel
            Rectangle { width: parent.width; height: 1; color: cLine; anchors.bottom: parent.bottom }
            Text {
                x: 6; anchors.verticalCenter: parent.verticalCenter
                text: "‹"; color: cInk; font.family: ff; font.pixelSize: 16
                MouseArea {
                    anchors.fill: parent; anchors.margins: -6
                    onClicked: { root.page = "list" }
                }
            }
            Text {
                x: 24; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 34
                text: root.curTitle
                color: cInk; font.family: ff; font.pixelSize: 9
                elide: Text.ElideRight
            }
        }

        Image {
            x: 8; y: 28
            width: 92; height: 62
            source: root.curCover
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: 92
            sourceSize.height: 62
            clip: true
        }

        Column {
            x: 106; y: 28
            width: parent.width - 114
            spacing: 6

            Text {
                width: parent.width
                text: root.sources.length
                      ? ("画质 自动 " + root.sources[0].size + "p")
                      : "正在取地址…"
                color: root.sources.length ? cInk : cDim
                font.family: ff; font.pixelSize: 10
            }
            Text {
                width: parent.width
                text: root.sources.length
                      ? ("共 " + root.sources.length + " 档，小屏取最低")
                      : "等几秒"
                color: cFaint; font.family: ff; font.pixelSize: 8
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }

        Rectangle {
            x: 8; y: 98
            width: parent.width - 16
            height: 30; radius: 7
            color: playMa.pressed ? "#7A1030" : cAcc
            Text {
                anchors.centerIn: parent
                text: root.sources.length ? "▶  播放" : "取地址中…"
                color: "#FFFFFF"; font.family: ff; font.pixelSize: 11; font.bold: true
            }
            MouseArea {
                id: playMa
                anchors.fill: parent
                enabled: root.sources.length > 0
                onClicked: root.startPlay()
            }
        }

        Text {
            x: 8; y: 134
            width: parent.width - 16
            text: root.status
            color: root.status === "" ? cFaint : cAcc
            font.family: ff; font.pixelSize: 8
            elide: Text.ElideRight
        }
        Text {
            x: 8; y: 150
            text: "点清晰度再播放"
            color: cFaint; font.family: ff; font.pixelSize: 7
        }
    }

    /* ═══════════ 播放页（mpv 全屏，本页只是过渡）═══════════ */

    Item {
        anchors.fill: parent
        visible: root.page === "play"

        Rectangle { anchors.fill: parent; color: "#0B0B0F" }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -10
            spacing: 7
            width: parent.width - 40

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "▶  mpv 全屏播放中"
                color: cInk; font.family: ff; font.pixelSize: 12; font.bold: true
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.curTitle
                color: cDim; font.family: ff; font.pixelSize: 8
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.playErr === "" ? ("画质 " + root.curQuality() + " · 退出 mpv 后回到这里换") : root.playErr
                color: root.playErr === "" ? cFaint : cAcc
                font.family: ff; font.pixelSize: 8
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96; height: 24; radius: 6
            color: backMa.pressed ? cSel : cPanel
            border.width: 1; border.color: cLine
            Text {
                anchors.centerIn: parent
                text: "重新选画质"
                color: cDim; font.family: ff; font.pixelSize: 9
            }
            MouseArea {
                id: backMa
                anchors.fill: parent
                onClicked: { root.page = "detail" }
            }
        }
    }
}
