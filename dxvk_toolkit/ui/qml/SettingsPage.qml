import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "theme.js" as Th

Item {
    id: page

    component Card: Rectangle {
        width: parent ? parent.width : 0
        radius: Th.radius
        color: Th.surface
        border.color: Th.border
    }

    component SectionTitle: Text {
        color: Th.text
        font.pixelSize: Th.fontSubtitle
        font.bold: true
    }

    component Hint: Text {
        color: Th.textMuted
        font.pixelSize: Th.fontCaption
        wrapMode: Text.WordWrap
    }

    component FlatButton: Button {
        background: Rectangle {
            radius: Th.radiusSmall
            color: parent.hovered ? Th.surfaceHover : Th.surfaceAlt
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        contentItem: Text {
            text: parent.text
            color: Th.text
            font.pixelSize: Th.fontBody
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    // --- storage & cleanup ----------------------------------------------
    property var storageStats: ({})
    property bool testingConnection: false

    function humanSize(bytes) {
        var v = bytes || 0
        if (v < 1024)
            return v + " B"
        if (v < 1048576)
            return (v / 1024).toFixed(1) + " KB"
        if (v < 1073741824)
            return (v / 1048576).toFixed(1) + " MB"
        return (v / 1073741824).toFixed(1) + " GB"
    }

    Component.onCompleted: bridge.requestCacheStats()

    // getSetting has no NOTIFY signal, so a toggle shared with the config
    // page must be re-read when this page becomes visible again.
    onVisibleChanged: if (visible && commentsSwitch) commentsSwitch.checked = bridge.getSetting("conf_comments") !== false

    Connections {
        target: bridge
        function onCacheStatsReady(stats) { page.storageStats = stats }
        // A fresh cache emits versionsReady without statusMessage, so the
        // "测试中…" label would otherwise stay stuck forever.
        function onVersionsReady(payload) {
            if (page.testingConnection) {
                page.testingConnection = false
                netStatus.text = qsTr("测试连接") + "：" + (payload.releases || []).length
                netStatus.color = Th.ok
            }
        }
        function onStatusMessage(text, kind) {
            if (page.testingConnection && (kind === "error" || kind === "ok")) {
                page.testingConnection = false
                netStatus.text = text
                netStatus.color = kind === "error" ? Th.error : Th.ok
            }
        }
    }

    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.height + Th.pad * 2
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 8
            background: Item {}
            contentItem: Rectangle {
                implicitWidth: 6
                radius: Th.radiusMicro
                color: Th.borderStrong
                opacity: parent.pressed ? 1.0 : 0.6
            }
        }

        // Qt draws its own ComboBox and Switch in the light palette, which put
    // white boxes and square corners in the middle of the dark interface.
    // Both are drawn here instead, popup list included.
    component DarkCombo: ComboBox {
        id: combo
        implicitHeight: 30
        font.pixelSize: Th.fontSmall

        background: Rectangle {
            radius: Th.radiusControl
            color: Th.surfaceAlt
            border.width: 1
            border.color: combo.hovered || combo.activeFocus ? Th.borderStrong : Th.border
            Behavior on border.color { ColorAnimation { duration: 120 } }
        }
        contentItem: Text {
            leftPadding: Th.space3
            rightPadding: Th.space5
            text: combo.displayText
            color: Th.text
            font.pixelSize: Th.fontSmall
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        indicator: Text {
            x: combo.width - width - Th.space2
            y: (combo.height - height) / 2
            text: "▾"
            color: Th.textMuted
            font.pixelSize: Th.fontSmall
        }
        popup: Popup {
            y: combo.height + Th.space1
            width: combo.width
            implicitHeight: Math.min(contentItem.implicitHeight + Th.space2, 260)
            padding: Th.space1

            background: Rectangle {
                radius: Th.radiusControl
                color: Th.surfaceAlt
                border.width: 1
                border.color: Th.borderStrong
            }
            contentItem: ListView {
                implicitHeight: contentHeight
                model: combo.popup.visible ? combo.delegateModel : null
                clip: true

                delegate: ItemDelegate {
                    width: combo.width - Th.space2
                    contentItem: Text {
                        // Object models crossing the Python bridge arrive as a
                        // plain sequence: per-key roles are NOT generated, so
                        // model["label"] is always undefined and the whole
                        // popup renders as empty rows. The row object itself
                        // (modelData) always carries the fields; model[...] is
                        // only the fallback for real role models (ListModel).
                        text: {
                            if (!combo.textRole)
                                return modelData
                            if (modelData && typeof modelData === "object")
                                return modelData[combo.textRole]
                            return model[combo.textRole]
                        }
                        color: Th.text
                        font.pixelSize: Th.fontSmall
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: Th.radiusControl - 2
                        color: parent.hovered ? Th.surfaceHover : "transparent"
                    }
                }
            }
        }
    }

    Column {
            id: content
            // Settings read badly when a row stretches across the whole
            // window: cap the measure and centre it, like every settings page.
            // Left aligned and full width: the cards are the grouping, so the
            // column does not need to be narrowed or centred.
            x: Th.pad
            y: Th.pad
            width: parent.width - Th.pad * 2
            spacing: Th.space4

            // --- offline ---------------------------------------------------
            Card {
                height: 92
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 28

                        SectionTitle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("离线模式")
                        }
                        DarkSwitch {
                            id: offlineSwitch
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            checked: bridge.getSetting("offline_mode") === true
                            onToggled: bridge.setSetting("offline_mode", checked)
                        }
                    }
                    Hint {
                        width: parent.width
                        text: qsTr("打开后程序不发起任何网络请求：版本列表与封面只使用本地已有内容，下载会直接提示离线模式已开启。")
                    }
                }
            }

            // --- network ---------------------------------------------------
            Card {
                height: 200
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    SectionTitle { text: qsTr("网络与下载源") }

                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: qsTr("代理")
                            color: Th.textMuted
                            font.pixelSize: Th.fontBody
                            width: 42
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        DarkCombo {
                            id: proxyMode
                            width: 130
                            model: [qsTr("自动"), qsTr("直连"), qsTr("自定义")]
                            currentIndex: {
                                var mode = bridge.getSetting("proxy_mode")
                                return mode === "direct" ? 1 : (mode === "custom" ? 2 : 0)
                            }
                            onActivated: bridge.setSetting("proxy_mode",
                                                           ["auto", "direct", "custom"][currentIndex])
                        }

                        TextField {
                            id: proxyUrl
                            width: parent.width - 130 - 42 - 130 - 32
                            text: bridge.getSetting("proxy_url") || ""
                            placeholderText: "http://127.0.0.1:7897"
                            color: Th.text
                            placeholderTextColor: Th.textDim
                            background: Rectangle {
                                radius: Th.radiusControl
                                color: Th.surfaceAlt
                                border.color: proxyUrl.activeFocus ? Th.accent : Th.border
                            }
                            onEditingFinished: bridge.setSetting("proxy_url", text)
                        }

                        FlatButton {
                            text: qsTr("探测本地代理")
                            // probeLocalProxy is asynchronous by contract: it
                            // always returns "" right away and reports the
                            // result through statusMessage. Confirming a found
                            // proxy means entering the reported address into
                            // the 自定义 proxy field above.
                            onClicked: bridge.probeLocalProxy()
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: qsTr("下载源")
                            color: Th.textMuted
                            font.pixelSize: Th.fontBody
                            width: 42
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        DarkCombo {
                            id: sourceBox
                            width: 300
                            model: bridge.downloadSources()
                            textRole: "label"
                            valueRole: "value"
                            Component.onCompleted: {
                                var current = bridge.currentDownloadSource()
                                for (var i = 0; i < model.length; i++) {
                                    if (model[i].value === current) {
                                        currentIndex = i
                                        break
                                    }
                                }
                            }
                            onActivated: bridge.setDownloadSource(currentValue)
                        }

                        Hint {
                            width: parent.width - 350
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("官方源被墙时自动改用镜像")
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        Button {
                            text: qsTr("测试连接")
                            padding: 8
                            onClicked: {
                                page.testingConnection = true
                                netStatus.text = qsTr("测试中…")
                                netStatus.color = Th.textDim
                                // @Slot(str, bool): Qt cannot see Python
                                // defaults, so pass both arguments.
                                bridge.loadVersions("dxvk", false)
                            }
                            background: Rectangle {
                                radius: Th.radiusSmall
                                color: parent.hovered ? Th.primaryHover : Th.primary
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                            contentItem: Text {
                                text: parent.text
                                color: Th.primaryText
                                font.bold: true
                                font.pixelSize: Th.fontBody
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        Text {
                            id: netStatus
                            width: parent.width - 130
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("点「测试连接」会真实拉取一次版本列表")
                            color: Th.textDim
                            font.pixelSize: Th.fontCaption
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // --- generated config file -------------------------------------
            Card {
                height: 92
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 28

                        SectionTitle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("导出的 dxvk.conf")
                        }
                        DarkSwitch {
                            id: commentsSwitch
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            checked: bridge.getSetting("conf_comments") !== false
                            onToggled: bridge.setSetting("conf_comments", checked)
                        }
                    }
                    Hint {
                        width: parent.width
                        text: qsTr("开启后每个选项上方会写入中文说明（与原版工具一致）；关闭则只输出选项本身。预览与导出使用同一份内容。")
                    }
                }
            }

            // --- interface language ---------------------------------------
            // ui_lang drives the Qt translator; changing it swaps the live
            // catalogue through Bridge._apply_language (§28) so the whole
            // interface — including the game list badges — switches at once,
            // no restart. The option explanation language (docs_language)
            // stays independent, so an English interface with Chinese notes
            // is allowed.
            Card {
                height: 92
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 28

                        SectionTitle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("界面语言")
                        }
                        DarkCombo {
                            id: langCombo
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 160
                            model: [qsTr("简体中文"), "English"]
                            currentIndex: bridge.getSetting("ui_lang") === "en" ? 1 : 0
                            onActivated: bridge.setSetting("ui_lang",
                                                           currentIndex === 1 ? "en" : "zh")
                        }
                    }
                    Hint {
                        width: parent.width
                        text: qsTr("切换界面文字立即生效，无需重启；选项说明的语言独立设置，互不影响。")
                    }
                }
            }

            // --- data ------------------------------------------------------
            Card {
                height: 132
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    SectionTitle { text: qsTr("数据目录") }
                    Hint {
                        width: parent.width
                        text: bridge.dataRoot()
                        color: Th.textMuted
                    }
                    Hint {
                        width: parent.width
                        text: qsTr("已下载的版本放在这里；游戏目录只会出现 DXVK 的 DLL 和安装时生成的 .bkp 备份。")
                        color: Th.textDim
                    }
                    FlatButton {
                        text: qsTr("打开数据目录")
                        onClicked: bridge.openDataFolder()
                    }
                }
            }

            // --- storage & cleanup -----------------------------------------
            Card {
                height: storageBody.height + 32

                Column {
                    id: storageBody
                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 8

                    SectionTitle { text: qsTr("存储与清理") }

                    Hint {
                        width: parent.width
                        text: {
                            var dxvk = page.storageStats.dxvk || {total: 0, versions: []}
                            var gpl = page.storageStats.gplasync || {total: 0, versions: []}
                            var orphans = (page.storageStats.orphans || []).length
                            return qsTr("dxvk 缓存 %1（%2 个版本） · gplasync 缓存 %3（%4 个版本） · 失效安装记录 %5 条")
                                .arg(page.humanSize(dxvk.total)).arg(dxvk.versions.length)
                                .arg(page.humanSize(gpl.total)).arg(gpl.versions.length)
                                .arg(orphans)
                        }
                    }
                    Hint {
                        width: parent.width
                        text: qsTr("清空缓存会保留正在被游戏使用的版本；游戏目录里的着色器缓存等伴生文件在游戏详情的「移除 DXVK」里清理。")
                        color: Th.textDim
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        FlatButton {
                            text: qsTr("清空 dxvk 缓存")
                            onClicked: cleanupDialog.openFor("dxvk")
                        }
                        FlatButton {
                            text: qsTr("清空 gplasync 缓存")
                            onClicked: cleanupDialog.openFor("gplasync")
                        }
                        FlatButton {
                            text: qsTr("清理失效安装记录")
                            onClicked: bridge.pruneLedger()
                        }
                    }
                }
            }

            // --- official resources ----------------------------------------
            Card {
                height: 118
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    SectionTitle { text: qsTr("官方资源") }

                    Flow {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: bridge.officialLinks()
                            delegate: FlatButton {
                                text: modelData.label
                                onClicked: bridge.openUrl(modelData.url)
                            }
                        }
                    }
                }
            }

            // --- credits ---------------------------------------------------
            // One cramped full-width row per entry read like a form dump;
            // a two-column grid of compact cells halves the height and gives
            // the eye a clean scan path. The notices link lives in the header
            // row instead of dangling at the bottom edge.
            Card {
                height: creditsBody.height + 32

                Column {
                    id: creditsBody
                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 10

                    Item {
                        width: parent.width
                        height: 28

                        SectionTitle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("鸣谢")
                        }

                        FlatButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            padding: 6
                            text: qsTr("查看完整第三方声明")
                            // 「查看」就该在应用内直接读：此前是 explorer /select
                            // 选中 .md 文件，窗口常被压在后面，.md 还未必有打开方式。
                            onClicked: noticesDialog.open()
                        }
                    }

                    GridLayout {
                        width: parent.width
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: bridge.credits()

                            delegate: Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 56
                                radius: Th.radiusSmall
                                color: creditMouse.containsMouse ? Th.surfaceHover : Th.surfaceAlt
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Item {
                                    anchors.fill: parent
                                    anchors.margins: 10

                                    Text {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        text: modelData.name
                                        color: Th.text
                                        font.pixelSize: Th.fontSmall
                                        font.bold: true
                                    }

                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        width: licenseLabel.width + 12
                                        height: 16
                                        radius: 8
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Th.border

                                        Text {
                                            id: licenseLabel
                                            anchors.centerIn: parent
                                            text: modelData.license
                                            color: Th.textMuted
                                            font.pixelSize: Th.fontMicro
                                        }
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        text: modelData.author + " · " + modelData.role
                                        color: Th.textDim
                                        font.pixelSize: Th.fontMicro
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: creditMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: bridge.openUrl(modelData.url)
                                }
                            }
                        }
                    }
                }
            }

            // --- about -----------------------------------------------------
            Card {
                height: 120
                Column {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    SectionTitle { text: qsTr("关于") }
                    Hint {
                        width: parent.width
                        text: qsTr("DXVK Version Manager · Python edition v%1\n界面：PySide6 + QML（Qt Quick）；核心逻辑为与界面无关的纯 Python 标准库实现。中文选项说明由本项目翻译，英文原文来自 DXVK 的 dxvk.conf。").arg(bridge.appVersion())
                    }
                }
            }
        }
    }

    // --- third-party notices viewer -----------------------------------
    Dialog {
        id: noticesDialog
        objectName: "noticesDialog"
        modal: true
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 680)
        height: Math.min(parent.height - 100, 620)
        padding: 0

        Overlay.modal: Rectangle { color: "#99000000" }

        background: Rectangle {
            color: Th.surface
            radius: Th.radiusPanel
            border.width: 1
            border.color: Th.borderStrong
        }

        header: Item {
            height: 52

            Text {
                anchors.left: parent.left
                anchors.leftMargin: Th.space4
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("第三方声明")
                color: Th.text
                font.pixelSize: Th.fontTitle
                font.bold: true
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: Th.space4
                anchors.verticalCenter: parent.verticalCenter
                text: "✕"
                        color: noticesCloseMouse.containsMouse ? Th.text : Th.textMuted
                        font.pixelSize: Th.fontSubtitle

                        MouseArea {
                            id: noticesCloseMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: noticesDialog.close()
                        }
            }
        }

        contentItem: Flickable {
            clip: true
            contentWidth: width
            contentHeight: noticesBody.height + Th.space4 * 2

            TextEdit {
                id: noticesBody
                x: Th.space4
                y: Th.space3
                width: parent.width - Th.space4 * 2
                text: noticesDialog.visible
                      ? (bridge.noticesText() || qsTr("未找到第三方声明文件。"))
                      : ""
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: Th.text
                font.pixelSize: Th.fontSmall
                selectionColor: Th.primary
                selectedTextColor: Th.primaryText
            }

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
    }

    // Deleting cache versions is cheap (a re-download brings them back), but
    // wiping a build a game currently runs on would turn a working setup into
    // a "restore needed" one - so the confirm states exactly what goes.
    Dialog {
        id: cleanupDialog
        property string kind: "dxvk"

        function openFor(target: string) {
            kind = target
            open()
        }

        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 440)
        padding: Th.space5
        Overlay.modal: Rectangle { color: "#99000000" }
        background: Rectangle {
            radius: Th.radiusCard
            color: Th.surface
            border.width: 1
            border.color: Th.border
        }

        contentItem: ColumnLayout {
            spacing: Th.space3

            Text {
                text: cleanupDialog.kind === "dxvk" ? qsTr("清空 dxvk 缓存？") : qsTr("清空 gplasync 缓存？")
                color: Th.text
                font.pixelSize: Th.fontTitle
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Text {
                color: Th.textMuted
                font.pixelSize: Th.fontSmall
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                text: {
                    var stats = page.storageStats[cleanupDialog.kind] || {versions: [], total: 0}
                    var count = 0
                    var size = 0
                    for (var i = 0; i < stats.versions.length; i++) {
                        if (!stats.versions[i].used) {
                            count++
                            size += stats.versions[i].size
                        }
                    }
                    if (count === 0)
                        return qsTr("没有可清理的版本——其余版本正被游戏使用，会保留。")
                    return qsTr("将删除 %1 个版本，共 %2。正在被游戏使用的版本会保留。")
                        .arg(count).arg(page.humanSize(size))
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Th.space2

                Item { Layout.fillWidth: true }

                FlatButton {
                    text: qsTr("取消")
                    padding: 6
                    onClicked: cleanupDialog.close()
                }

                Button {
                    text: qsTr("清空")
                    padding: 6
                    onClicked: {
                        cleanupDialog.close()
                        bridge.clearCache(cleanupDialog.kind, true)
                    }
                    background: Rectangle {
                        radius: Th.radiusControl
                        color: parent.hovered ? Th.primaryHover : Th.primary
                    }
                    contentItem: Text {
                        text: parent.text; color: Th.primaryText
                        font.pixelSize: Th.fontSmall
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
