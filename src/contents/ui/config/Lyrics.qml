import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../components/splayerLyricsLogic.js" as Logic

KCM.SimpleKCM {
    id: lyricsConfigPage
    Layout.preferredWidth: form.implicitWidth

    property alias cfg_splayerLyricsEnabled: splayerLyricsEnabled.checked
    property alias cfg_splayerApiHost: splayerApiHost.text
    property alias cfg_splayerApiPort: splayerApiPort.value
    property alias cfg_panelLyricsEnabled: panelLyricsEnabled.checked
    property alias cfg_panelLyricsWidth: panelLyricsWidth.value
    property alias cfg_panelLyricsDoubleLine: panelLyricsDoubleLine.checked
    property alias cfg_panelLyricsShowNextLine: panelLyricsShowNextLine.checked
    property alias cfg_fullViewLyricsEnabled: fullViewLyricsEnabled.checked
    property alias cfg_lyricsShowTranslation: lyricsShowTranslation.checked
    property alias cfg_fullViewLyricsHeight: fullViewLyricsHeight.value
    property alias cfg_lyricsClickToSeek: lyricsClickToSeek.checked

    property bool cfg_splayerLyricsEnabledDefault: true
    property string cfg_splayerApiHostDefault: "127.0.0.1"
    property int cfg_splayerApiPortDefault: 14558
    property bool cfg_panelLyricsEnabledDefault: true
    property int cfg_panelLyricsWidthDefault: 280
    property bool cfg_panelLyricsDoubleLineDefault: true
    property bool cfg_panelLyricsShowNextLineDefault: false
    property bool cfg_fullViewLyricsEnabledDefault: true
    property bool cfg_lyricsShowTranslationDefault: true
    property int cfg_fullViewLyricsHeightDefault: 180
    property bool cfg_lyricsClickToSeekDefault: true

    property bool _alive: true
    property var _testXhr: null
    property bool _testing: false
    property string _testStatusText: ""

    readonly property Timer _testTimeoutTimer: Timer {
        interval: 2500
        repeat: false
        onTriggered: {
            if (!lyricsConfigPage._alive) {
                return;
            }
            if (lyricsConfigPage._testXhr) {
                try {
                    lyricsConfigPage._testXhr.abort();
                } catch (e) {}
                lyricsConfigPage._testXhr = null;
            }
            lyricsConfigPage._testing = false;
            lyricsConfigPage._testStatusText = i18n(
                "Could not reach SPlayer-Next (%1). Make sure SPlayer-Next is running and Settings → Services → External API → Allow external control is enabled (default port 14558).",
                i18n("Timeout")
            );
        }
    }

    function runConnectionTest() {
        if (_testXhr) {
            try {
                _testXhr.abort();
            } catch (e) {}
            _testXhr = null;
        }

        _testing = true;
        _testStatusText = i18n("Testing…");

        var baseUrl = Logic.buildBaseUrl(splayerApiHost.text, splayerApiPort.value);
        var xhr = new XMLHttpRequest();
        _testXhr = xhr;
        _testTimeoutTimer.restart();

        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            _testTimeoutTimer.stop();
            if (lyricsConfigPage._testXhr === xhr) {
                lyricsConfigPage._testXhr = null;
            }
            if (!lyricsConfigPage._alive) {
                return;
            }
            lyricsConfigPage._testing = false;

            if (xhr.status === 200) {
                try {
                    var info = JSON.parse(xhr.responseText);
                    lyricsConfigPage._testStatusText = i18n(
                        "Connected: %1 %2",
                        info && info.name ? info.name : "SPlayer-Next",
                        info && info.version ? info.version : ""
                    ).trim();
                } catch (err) {
                    lyricsConfigPage._testStatusText = i18n("Unexpected response (HTTP %1).", 200);
                }
            } else if (xhr.status === 403) {
                lyricsConfigPage._testStatusText = i18n(
                    "External API is disabled in SPlayer-Next (HTTP 403). Enable Settings → Services → External API → Allow external control."
                );
            } else if (xhr.status === 0) {
                lyricsConfigPage._testStatusText = i18n(
                    "Could not reach SPlayer-Next (%1). Make sure SPlayer-Next is running and Settings → Services → External API → Allow external control is enabled (default port 14558).",
                    i18n("Connection refused / unreachable")
                );
            } else {
                lyricsConfigPage._testStatusText = i18n("Unexpected response (HTTP %1).", xhr.status);
            }
        };

        try {
            xhr.open("GET", baseUrl + "/api/info");
            xhr.send();
        } catch (err) {
            _testTimeoutTimer.stop();
            _testXhr = null;
            _testing = false;
            _testStatusText = i18n(
                "Could not reach SPlayer-Next (%1). Make sure SPlayer-Next is running and Settings → Services → External API → Allow external control is enabled (default port 14558).",
                String(err)
            );
        }
    }

    Component.onDestruction: {
        _alive = false;
        _testTimeoutTimer.stop();
        if (_testXhr) {
            try {
                _testXhr.abort();
            } catch (e) {}
            _testXhr = null;
        }
    }

    Kirigami.FormLayout {
        id: form

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("SPlayer-Next Connection")
        }

        CheckBox {
            id: splayerLyricsEnabled
            Kirigami.FormData.label: i18n("Enable SPlayer-Next lyrics:")
        }

        TextField {
            id: splayerApiHost
            enabled: splayerLyricsEnabled.checked
            placeholderText: "127.0.0.1"
            Kirigami.FormData.label: i18n("API host:")
        }

        SpinBox {
            id: splayerApiPort
            enabled: splayerLyricsEnabled.checked
            from: 1
            to: 65535
            editable: true
            Kirigami.FormData.label: i18n("API port:")
        }

        RowLayout {
            Kirigami.FormData.label: " "
            spacing: Kirigami.Units.smallSpacing

            Button {
                text: i18n("Test Connection")
                icon.name: "network-connect"
                enabled: !lyricsConfigPage._testing
                onClicked: lyricsConfigPage.runConnectionTest()
            }
        }

        Label {
            visible: lyricsConfigPage._testStatusText.length > 0
            Layout.fillWidth: true
            Layout.maximumWidth: 34 * Kirigami.Units.gridUnit
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: lyricsConfigPage._testStatusText
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Panel View")
        }

        CheckBox {
            id: panelLyricsEnabled
            enabled: splayerLyricsEnabled.checked
            Kirigami.FormData.label: i18n("Show lyrics in panel:")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Panel lyrics width (px):")
            enabled: splayerLyricsEnabled.checked && panelLyricsEnabled.checked

            SpinBox {
                id: panelLyricsWidth
                from: 120
                to: 800
                stepSize: 10
                editable: true
            }

            Kirigami.ContextualHelpButton {
                toolTipText: i18n("Fixed panel lyrics width prevents taskbar jitter when lyric line length changes.")
            }
        }

        CheckBox {
            id: panelLyricsDoubleLine
            enabled: splayerLyricsEnabled.checked && panelLyricsEnabled.checked
            Kirigami.FormData.label: i18n("Two-line display:")
        }

        CheckBox {
            id: panelLyricsShowNextLine
            enabled: splayerLyricsEnabled.checked && panelLyricsEnabled.checked && panelLyricsDoubleLine.checked
            Kirigami.FormData.label: i18n("Show next line when no translation:")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Full View / Desktop Widget")
        }

        CheckBox {
            id: fullViewLyricsEnabled
            enabled: splayerLyricsEnabled.checked
            Kirigami.FormData.label: i18n("Show synced lyrics in full view:")
        }

        CheckBox {
            id: lyricsShowTranslation
            enabled: splayerLyricsEnabled.checked && (panelLyricsEnabled.checked || fullViewLyricsEnabled.checked)
            Kirigami.FormData.label: i18n("Show translated lyrics:")
        }

        SpinBox {
            id: fullViewLyricsHeight
            enabled: splayerLyricsEnabled.checked && fullViewLyricsEnabled.checked
            from: 96
            to: 600
            stepSize: 10
            editable: true
            Kirigami.FormData.label: i18n("Lyrics area height (px):")
        }

        CheckBox {
            id: lyricsClickToSeek
            enabled: splayerLyricsEnabled.checked && fullViewLyricsEnabled.checked
            Kirigami.FormData.label: i18n("Click lyric line to seek:")
        }
    }
}
