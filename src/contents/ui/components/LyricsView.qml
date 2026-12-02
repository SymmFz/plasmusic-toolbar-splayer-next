pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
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
    property bool loadingLyrics: false
    property bool connected: false

    signal seekRequested(int index)

    readonly property bool _hasLines: Array.isArray(lines) && lines.length > 0
    readonly property real _basePx: textFont.pixelSize > 0
        ? textFont.pixelSize
        : (textFont.pointSize > 0 ? textFont.pointSize * 1.33 : 13)
    readonly property int _primaryPx: Math.max(10, Math.round(_basePx))
    readonly property int _translationPx: Math.max(9, Math.round(_primaryPx * 0.85))

    property bool _userScrolling: false

    readonly property Timer _resumeFollowTimer: Timer {
        interval: 4000
        repeat: false
        onTriggered: {
            root._userScrolling = false;
            root._centerOnIndex(root.currentIndex);
        }
    }

    function _pauseAutoFollow() {
        _userScrolling = true;
        _resumeFollowTimer.restart();
    }

    function _centerOnIndex(idx) {
        if (!root.visible || !root._hasLines || !root.hasTimedLines) {
            return;
        }
        if (idx < 0 || idx >= listView.count) {
            return;
        }
        listView.positionViewAtIndex(idx, ListView.Center);
        Qt.callLater(function () {
            if (root.visible && !root._userScrolling && idx >= 0 && idx < listView.count) {
                listView.positionViewAtIndex(idx, ListView.Center);
            }
        });
    }

    onCurrentIndexChanged: {
        if (!_userScrolling && currentIndex >= 0) {
            _centerOnIndex(currentIndex);
        }
    }

    onLinesChanged: {
        if (visible && !_userScrolling && currentIndex >= 0) {
            _centerOnIndex(currentIndex);
        }
    }

    onVisibleChanged: {
        if (visible) {
            _userScrolling = false;
            _resumeFollowTimer.stop();
            if (currentIndex >= 0) {
                _centerOnIndex(currentIndex);
            }
        } else {
            _resumeFollowTimer.stop();
        }
    }

    Rectangle {
        id: topDivider
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.16
    }

    PlasmaComponents3.Label {
        id: emptyLabel
        anchors.centerIn: parent
        width: Math.max(0, parent.width - Kirigami.Units.largeSpacing * 2)
        visible: !root._hasLines
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        opacity: 0.6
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

    ListView {
        id: listView
        anchors.top: topDivider.bottom
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root._hasLines
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 400
        spacing: Kirigami.Units.smallSpacing
        model: root._hasLines ? root.lines : []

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
            height: rowColumn.implicitHeight + Kirigami.Units.smallSpacing

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: Kirigami.Theme.textColor
                opacity: rowMouseArea.containsMouse && rowItem.canSeekRow ? 0.08 : 0.0
            }

            ColumnLayout {
                id: rowColumn
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Kirigami.Units.smallSpacing
                anchors.rightMargin: Kirigami.Units.smallSpacing
                spacing: 2

                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: rowItem.modelData ? rowItem.modelData.text : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    horizontalAlignment: (rowItem.modelData && rowItem.modelData.isDuet)
                        ? Text.AlignRight
                        : Text.AlignHCenter
                    font.family: root.textFont.family
                    font.pixelSize: root._primaryPx
                    font.bold: rowItem.isActive
                    color: rowItem.isActive ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    opacity: !root.hasTimedLines ? 0.88 : (rowItem.isActive ? 1.0 : 0.55)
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
                    color: rowItem.isActive ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    opacity: !root.hasTimedLines ? 0.68 : (rowItem.isActive ? 0.88 : 0.42)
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
