pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Item {
    id: root

    property var lines: []
    property int currentIndex: -1
    property bool hasTimedLines: false
    property bool showTranslation: true
    property bool clickToSeek: true
    property font textFont: Kirigami.Theme.defaultFont
    property color activeColor: Kirigami.Theme.textColor
    property color inactiveColor: Kirigami.Theme.textColor
    property bool loadingLyrics: false
    property bool connected: false

    signal seekRequested(int index)

    readonly property bool _hasLines: Array.isArray(lines) && lines.length > 0
    readonly property real _basePx: textFont.pixelSize > 0
        ? textFont.pixelSize
        : (textFont.pointSize > 0 ? textFont.pointSize * 1.33 : 13)
    readonly property int _primaryPx: Math.max(11, Math.round(_basePx))
    readonly property int _translationPx: Math.max(9, Math.round(_primaryPx * 0.85))

    property bool _userScrolling: false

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

                readonly property bool isActive: root.hasTimedLines && index === root.currentIndex
                readonly property bool canSeekRow: root.clickToSeek && root.hasTimedLines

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

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        text: rowItem.modelData ? rowItem.modelData.text : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: (rowItem.modelData && rowItem.modelData.isDuet)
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

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        visible: root.showTranslation
                                 && rowItem.modelData !== null
                                 && rowItem.modelData !== undefined
                                 && Boolean(rowItem.modelData.translatedLyric)
                        text: rowItem.modelData && rowItem.modelData.translatedLyric
                            ? rowItem.modelData.translatedLyric
                            : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        horizontalAlignment: (rowItem.modelData && rowItem.modelData.isDuet)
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
