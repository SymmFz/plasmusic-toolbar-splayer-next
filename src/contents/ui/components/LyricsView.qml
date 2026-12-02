pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "splayerLyricsLogic.js" as Logic

Item {
    id: root

    property var lines: []
    property int currentIndex: -1
    property double currentPositionMs: 0
    property bool hasTimedLines: false
    property bool showTranslation: true
    property bool clickToSeek: true
    property font textFont: Kirigami.Theme.defaultFont
    property color activeColor: Kirigami.Theme.textColor
    property color inactiveColor: Kirigami.Theme.textColor
    property bool loadingLyrics: false
    property bool connected: false

    signal seekRequested(int index)

    readonly property bool _hasLines: Boolean(lines && typeof lines.length === "number" && lines.length > 0)
    readonly property real _basePx: textFont.pixelSize > 0
        ? textFont.pixelSize
        : (textFont.pointSize > 0 ? textFont.pointSize * 1.33 : 13)
    readonly property int _primaryPx: Math.max(11, Math.round(_basePx))
    readonly property int _translationPx: Math.max(9, Math.round(_primaryPx * 0.85))

    property bool _userScrolling: false

    FontMetrics {
        id: activeMetrics
        font.family: root.textFont.family
        font.pixelSize: root._primaryPx + 2
        font.weight: Font.Bold
    }

    readonly property Timer _resumeFollowTimer: Timer {
        interval: 4000
        repeat: false
        onTriggered: {
            root._userScrolling = false;
            root._scrollToIndex(root.currentIndex, false);
        }
    }

    NumberAnimation {
        id: scrollAnim
        target: listView
        property: "contentY"
        duration: 300
        easing.type: Easing.OutCubic
    }

    function _pauseAutoFollow() {
        scrollAnim.stop();
        _userScrolling = true;
        _resumeFollowTimer.restart();
    }

    function _scrollToIndex(idx, immediate) {
        if (!root.visible || !root._hasLines || !root.hasTimedLines) {
            return;
        }
        if (idx < 0 || idx >= listView.count) {
            return;
        }

        scrollAnim.stop();
        var prevY = listView.contentY;
        listView.positionViewAtIndex(idx, ListView.Center);
        var targetY = listView.contentY;

        if (!immediate && Math.abs(targetY - prevY) > 1) {
            listView.contentY = prevY;
            scrollAnim.from = prevY;
            scrollAnim.to = targetY;
            scrollAnim.start();
            return;
        }

        if (immediate) {
            Qt.callLater(function () {
                if (root.visible && !root._userScrolling && idx >= 0 && idx < listView.count) {
                    listView.positionViewAtIndex(idx, ListView.Center);
                }
            });
        }
    }

    onCurrentIndexChanged: {
        if (!_userScrolling && currentIndex >= 0) {
            _scrollToIndex(currentIndex, false);
        }
    }

    onLinesChanged: {
        if (visible && !_userScrolling && currentIndex >= 0) {
            _scrollToIndex(currentIndex, true);
        }
    }

    onVisibleChanged: {
        if (visible) {
            _userScrolling = false;
            _resumeFollowTimer.stop();
            if (currentIndex >= 0) {
                _scrollToIndex(currentIndex, true);
            }
        } else {
            scrollAnim.stop();
            _resumeFollowTimer.stop();
        }
    }

    PlasmaComponents3.Label {
        id: emptyLabel
        anchors.centerIn: parent
        width: Math.max(0, parent.width - Kirigami.Units.largeSpacing * 2)
        visible: !root._hasLines
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: root.activeColor
        opacity: 0.7
        font.family: root.textFont.family
        font.pixelSize: root._translationPx
        text: {
            if (root.loadingLyrics) {
                return i18n("Loading lyrics…");
            }
            if (root.connected) {
                return i18n("No lyrics available");
            }
            return i18n("Waiting for SPlayer-Next External API…");
        }
    }

    Item {
        id: listContainer
        anchors.fill: parent
        visible: root._hasLines

        layer.enabled: root._hasLines && listContainer.width > 0 && listContainer.height > 0
        layer.effect: OpacityMask {
            maskSource: Item {
                width: listContainer.width
                height: listContainer.height
                LinearGradient {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.00; color: "transparent" }
                        GradientStop { position: 0.15; color: "white" }
                        GradientStop { position: 0.85; color: "white" }
                        GradientStop { position: 1.00; color: "transparent" }
                    }
                }
            }
        }

        ListView {
            id: listView
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 480
            spacing: Kirigami.Units.mediumSpacing
            model: root._hasLines ? root.lines : []

            header: Item {
                width: listView.width
                height: Math.max(24, listView.height * 0.36)
            }
            footer: Item {
                width: listView.width
                height: Math.max(24, listView.height * 0.36)
            }

            onMovementStarted: root._pauseAutoFollow()
            onDraggingChanged: {
                if (dragging) {
                    root._pauseAutoFollow();
                }
            }
            onFlickStarted: root._pauseAutoFollow()

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function (wheel) {
                    wheel.accepted = false;
                    root._pauseAutoFollow();
                }
            }

            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {
                id: vbar
                policy: PlasmaComponents3.ScrollBar.AsNeeded
                readonly property bool _showBar: root._userScrolling && (listView.moving || vbar.pressed || vbar.hovered)
                opacity: _showBar ? 0.55 : 0.0
                visible: opacity > 0
                Behavior on opacity {
                    NumberAnimation { duration: 180 }
                }
                onPressedChanged: {
                    if (pressed) {
                        root._pauseAutoFollow();
                    }
                }
            }

            delegate: Item {
                id: rowItem
                required property var modelData
                required property int index

                readonly property var lineObj: (root.lines
                                                && typeof root.lines.length === "number"
                                                && rowItem.index >= 0
                                                && rowItem.index < root.lines.length)
                                               ? root.lines[rowItem.index]
                                               : rowItem.modelData
                readonly property var lineWords: (rowItem.lineObj
                                                  && rowItem.lineObj.words
                                                  && typeof rowItem.lineObj.words.length === "number"
                                                  && rowItem.lineObj.words.length > 0)
                                                 ? rowItem.lineObj.words
                                                 : []
                readonly property bool isActive: root.hasTimedLines && index === root.currentIndex
                readonly property bool canSeekRow: root.clickToSeek && root.hasTimedLines
                readonly property bool useWordSweep: rowItem.isActive
                                                     && Boolean(rowItem.lineObj && rowItem.lineObj.wordTimed)
                                                     && rowItem.lineWords.length > 0

                width: listView.width
                height: rowColumn.implicitHeight + 10

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    radius: 8
                    color: root.activeColor
                    opacity: rowMouseArea.containsMouse && rowItem.canSeekRow ? 0.10 : 0.0
                    Behavior on opacity {
                        NumberAnimation { duration: 150 }
                    }
                }

                ColumnLayout {
                    id: rowColumn
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Kirigami.Units.mediumSpacing
                    anchors.rightMargin: Kirigami.Units.mediumSpacing
                    spacing: 3
                    transformOrigin: Item.Center
                    scale: rowItem.isActive ? 1.04 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        visible: !rowItem.useWordSweep
                        text: rowItem.lineObj ? rowItem.lineObj.text : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: (rowItem.lineObj && rowItem.lineObj.isDuet)
                            ? Text.AlignRight
                            : Text.AlignHCenter
                        font.family: root.textFont.family
                        font.pixelSize: rowItem.isActive ? root._primaryPx + 2 : root._primaryPx
                        font.weight: rowItem.isActive ? Font.Bold : Font.Medium
                        color: rowItem.isActive ? root.activeColor : root.inactiveColor
                        opacity: !root.hasTimedLines ? 0.90 : (rowItem.isActive ? 0.98 : 0.48)
                        Behavior on opacity {
                            NumberAnimation { duration: 220 }
                        }
                    }

                    Column {
                        id: wordSweepColumn
                        Layout.fillWidth: true
                        visible: rowItem.useWordSweep
                        spacing: 2

                        readonly property var wrappedRows: rowItem.useWordSweep
                            ? Logic.wrapWordsIntoRows(
                                rowItem.lineWords,
                                Math.max(40, rowColumn.width - 4),
                                function (txt) { return activeMetrics.advanceWidth(txt); }
                              )
                            : []

                        Repeater {
                            model: wordSweepColumn.wrappedRows

                            Row {
                                id: visualRow
                                required property var modelData
                                anchors.horizontalCenter: (rowItem.lineObj && rowItem.lineObj.isDuet) ? undefined : parent.horizontalCenter
                                anchors.right: (rowItem.lineObj && rowItem.lineObj.isDuet) ? parent.right : undefined
                                spacing: 0

                                Repeater {
                                    model: visualRow.modelData

                                    Item {
                                        id: wordItem
                                        required property var modelData
                                        readonly property real progress: Logic.wordProgress(wordItem.modelData, root.currentPositionMs)

                                        width: baseWord.implicitWidth
                                        height: baseWord.implicitHeight

                                        Item {
                                            anchors.fill: parent
                                            transform: Translate {
                                                y: wordItem.progress > 0 ? (-2.2 * Math.sin(Math.min(1, wordItem.progress) * Math.PI * 0.5)) : 0
                                            }

                                            PlasmaComponents3.Label {
                                                id: baseWord
                                                text: wordItem.modelData ? wordItem.modelData.word : ""
                                                textFormat: Text.PlainText
                                                font: activeMetrics.font
                                                color: root.inactiveColor
                                                opacity: 0.32
                                            }

                                            Item {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                height: parent.height
                                                width: Math.ceil(baseWord.implicitWidth * wordItem.progress)
                                                clip: true
                                                visible: width > 0

                                                PlasmaComponents3.Label {
                                                    text: baseWord.text
                                                    textFormat: Text.PlainText
                                                    font: activeMetrics.font
                                                    color: root.activeColor
                                                    opacity: 1.0
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        visible: root.showTranslation
                                 && rowItem.lineObj !== null
                                 && rowItem.lineObj !== undefined
                                 && Boolean(rowItem.lineObj.translatedLyric)
                        text: rowItem.lineObj && rowItem.lineObj.translatedLyric
                            ? rowItem.lineObj.translatedLyric
                            : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: (rowItem.lineObj && rowItem.lineObj.isDuet)
                            ? Text.AlignRight
                            : Text.AlignHCenter
                        font.family: root.textFont.family
                        font.pixelSize: root._translationPx
                        color: rowItem.isActive ? root.activeColor : root.inactiveColor
                        opacity: !root.hasTimedLines ? 0.72 : (rowItem.isActive ? 0.78 : 0.34)
                        Behavior on opacity {
                            NumberAnimation { duration: 220 }
                        }
                    }
                }

                MouseArea {
                    id: rowMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: rowItem.canSeekRow ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (rowItem.canSeekRow) {
                            root.seekRequested(rowItem.index);
                        }
                    }
                }
            }
        }
    }
}
