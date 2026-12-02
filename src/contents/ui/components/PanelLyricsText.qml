pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import "splayerLyricsLogic.js" as Logic

Item {
    id: root

    property string primaryText: ""
    property string secondaryText: ""
    property var primaryWords: []
    property double positionMs: 0
    property font textFont: Kirigami.Theme.defaultFont
    property color textColor: Kirigami.Theme.textColor
    property int textAlignment: Qt.AlignLeft
    property int maxWidth: 200
    property bool useFixedWidth: false
    property bool horizontal: true
    property bool playing: true
    property bool scrollingEnabled: true
    property real availableHeight: 32

    readonly property bool _hasSecondary: horizontal && secondaryText.length > 0
    readonly property real _basePx: textFont.pixelSize > 0
        ? textFont.pixelSize
        : (textFont.pointSize > 0 ? textFont.pointSize * 1.33 : 13)
    readonly property real _lineUnits: _hasSecondary ? 1.82 : 1.0
    readonly property real _maxPrimaryPx: Math.max(9, (Math.max(16, availableHeight) - 2) / (1.3 * _lineUnits))
    readonly property int _primaryPx: Math.max(9, Math.round(Math.min(_basePx, _maxPrimaryPx)))
    readonly property int _secondaryPx: Math.max(8, Math.round(_primaryPx * 0.82))

    readonly property font _primaryFont: Qt.font(Object.assign({}, textFont, {
        pixelSize: _primaryPx,
        weight: Font.DemiBold
    }))
    readonly property font _secondaryFont: Qt.font(Object.assign({}, textFont, {
        pixelSize: _secondaryPx,
        weight: Font.Normal
    }))

    readonly property real _naturalWidth: Math.ceil(Math.max(
        primaryLine.visible ? primaryLine.contentImplicitWidth : 0,
        secondaryLine.visible ? secondaryLine.contentImplicitWidth : 0
    ))

    width: useFixedWidth
        ? Math.max(1, maxWidth)
        : Math.min(Math.max(1, maxWidth), Math.max(1, _naturalWidth))
    height: column.implicitHeight
    implicitWidth: width
    implicitHeight: column.implicitHeight

    component LyricLineItem: Item {
        id: lineBox

        property string text: ""
        property var words: []
        property double positionMs: 0
        property font lineFont: root._primaryFont
        property color lineColor: root.textColor
        property real lineOpacity: 1.0

        readonly property bool hasWords: Boolean(words && typeof words.length === "number" && words.length > 0)
        readonly property real contentImplicitWidth: label.implicitWidth
        readonly property bool overflow: lineBox.width > 0 && label.implicitWidth > lineBox.width
        readonly property real overflowDistance: Math.max(0, label.implicitWidth - lineBox.width)
        readonly property bool shouldScroll: root.visible
                                             && root.scrollingEnabled
                                             && root.playing
                                             && overflow
                                             && overflowDistance > 2
                                             && !hasWords

        FontMetrics {
            id: lineMetrics
            font: lineBox.lineFont
        }

        readonly property real highlightWidth: {
            if (!hasWords) {
                return 0;
            }
            var sum = 0;
            for (var i = 0; i < words.length; i++) {
                var w = words[i];
                var p = Logic.wordProgress(w, lineBox.positionMs);
                if (p > 0) {
                    sum += lineMetrics.advanceWidth(w.word) * p;
                }
            }
            return Math.min(label.implicitWidth, Math.max(0, sum));
        }

        readonly property real targetRestX: {
            if (hasWords && overflow) {
                return -Math.max(0, Math.min(overflowDistance, highlightWidth - lineBox.width * 0.6));
            }
            if (overflow || lineBox.width <= 0) {
                return 0;
            }
            if (root.textAlignment === Qt.AlignCenter || root.textAlignment === Qt.AlignHCenter) {
                return Math.max(0, (lineBox.width - label.implicitWidth) / 2);
            }
            if (root.textAlignment === Qt.AlignRight) {
                return Math.max(0, lineBox.width - label.implicitWidth);
            }
            return 0;
        }

        function resetScroll() {
            scrollAnim.stop();
            label.x = targetRestX;
            if (shouldScroll) {
                scrollAnim.start();
            }
        }

        Layout.fillWidth: true
        implicitHeight: label.implicitHeight
        height: label.implicitHeight
        clip: true

        Component.onCompleted: resetScroll()
        onTextChanged: resetScroll()
        onWidthChanged: resetScroll()
        onHasWordsChanged: resetScroll()
        onShouldScrollChanged: resetScroll()
        onTargetRestXChanged: {
            if (!scrollAnim.running) {
                label.x = targetRestX;
            }
        }

        PlasmaComponents3.Label {
            id: label
            text: lineBox.text
            font: lineBox.lineFont
            color: lineBox.lineColor
            opacity: lineBox.hasWords ? (lineBox.lineOpacity * 0.45) : lineBox.lineOpacity
            textFormat: Text.PlainText
        }

        Item {
            x: label.x
            y: label.y
            width: lineBox.highlightWidth
            height: lineBox.height
            clip: true
            visible: lineBox.hasWords && width > 0

            PlasmaComponents3.Label {
                text: lineBox.text
                font: lineBox.lineFont
                color: lineBox.lineColor
                opacity: lineBox.lineOpacity
                textFormat: Text.PlainText
            }
        }

        SequentialAnimation {
            id: scrollAnim
            loops: Animation.Infinite

            PauseAnimation { duration: 900 }
            NumberAnimation {
                target: label
                property: "x"
                from: 0
                to: -lineBox.overflowDistance
                duration: Math.max(900, Math.round(lineBox.overflowDistance * 28))
                easing.type: Easing.InOutSine
            }
            PauseAnimation { duration: 900 }
            NumberAnimation {
                target: label
                property: "x"
                from: -lineBox.overflowDistance
                to: 0
                duration: Math.max(700, Math.round(lineBox.overflowDistance * 22))
                easing.type: Easing.InOutSine
            }
        }
    }

    ColumnLayout {
        id: column
        width: root.width
        spacing: 0

        LyricLineItem {
            id: primaryLine
            visible: root.primaryText.length > 0
            text: root.primaryText
            words: root.primaryWords
            positionMs: root.positionMs
            lineFont: root._primaryFont
            lineColor: root.textColor
            lineOpacity: 1.0
        }

        LyricLineItem {
            id: secondaryLine
            visible: root._hasSecondary
            text: root.secondaryText
            lineFont: root._secondaryFont
            lineColor: root.textColor
            lineOpacity: 0.72
        }
    }
}
