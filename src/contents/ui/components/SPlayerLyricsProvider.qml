import QtQuick
import "splayerLyricsLogic.js" as Logic

QtObject {
    id: root

    // Explicit configuration & player inputs (bound by main.qml)
    property bool enabled: false
    property string apiHost: "127.0.0.1"
    property int apiPort: 14558
    property string playerIdentity: ""
    property string playerTitle: ""
    property int playerPlaybackStatus: 0
    property bool panelDoubleLine: true
    property bool showTranslation: true
    property bool showNextLineFallback: false
    property bool panelHorizontal: true

    // Public state outputs
    readonly property bool isSPlayerActive: Logic.isSPlayerIdentity(playerIdentity)
    readonly property bool connected: _connected
    readonly property bool active: enabled && isSPlayerActive && _connected
    readonly property bool loadingLyrics: _loadingLyrics
    readonly property var lines: _lines
    readonly property bool hasTimedLines: _hasTimedLines
    readonly property bool hasWordTimedLines: _hasWordTimedLines
    readonly property double currentPositionMs: _currentPositionMs
    readonly property int currentIndex: _currentIndex
    readonly property int lyricOffsetMs: _lyricOffsetMs
    readonly property var currentLineWords: (_currentIndex >= 0
                                             && _currentIndex < _lines.length
                                             && _lines[_currentIndex].wordTimed)
                                            ? _lines[_currentIndex].words
                                            : []

    readonly property var _panelTexts: Logic.computePanelTexts(_lines, _currentIndex, {
        doubleLine: root.panelDoubleLine,
        showTranslation: root.showTranslation,
        showNextLineFallback: root.showNextLineFallback,
        horizontal: root.panelHorizontal
    })
    readonly property string currentPrimaryText: _panelTexts ? _panelTexts.primary : ""
    readonly property string currentSecondaryText: _panelTexts ? _panelTexts.secondary : ""
    readonly property bool hasCurrentLyric: active
                                            && _hasTimedLines
                                            && _playState !== "stopped"
                                            && _playState !== "idle"
                                            && _currentIndex >= 0
                                            && currentPrimaryText.length > 0

    signal seekCompleted()

    // Internal state
    property bool _alive: true
    property bool _connected: false
    property bool _loadingLyrics: false
    property var _lines: []
    property bool _hasTimedLines: false
    property bool _hasWordTimedLines: false
    property double _currentPositionMs: 0
    property int _currentIndex: -1
    property int _lyricOffsetMs: 0
    property bool _playing: false
    property string _playState: "idle"
    property real _speed: 1.0
    property double _durationMs: 0

    property double _anchorPosMs: 0
    property double _anchorClockMs: 0
    property bool _anchorInitialized: false
    property string _lastAnchorTrackId: ""

    property double _seekHoldUntil: 0
    property double _seekHoldTargetMs: -1
    property bool _pausedSeekAnchorActive: false

    property string _loadedTrackId: ""
    property int _loadedLineCount: -1
    property string _confirmPendingTrackId: ""
    property string _confirmFetchedTrackId: ""

    property var _nowPlayingXhr: null
    property double _nowPlayingPendingSince: 0
    property var _lyricsXhr: null
    property double _lyricsPendingSince: 0
    property var _seekXhr: null
    property int _reqSeq: 0
    property int _lyricsReqSeq: 0

    readonly property Timer _pollTimer: Timer {
        interval: !root._connected ? 5000 : (root._playing ? 1000 : 2500)
        repeat: true
        running: root.enabled && root.isSPlayerActive
        onTriggered: root._pollNowPlaying()
    }

    readonly property Timer _tickTimer: Timer {
        interval: root._hasWordTimedLines ? 16 : 100
        repeat: true
        running: root.active
                 && root._hasTimedLines
                 && root._playing
                 && root._playState !== "stopped"
                 && root._playState !== "idle"
        onTriggered: root._updateCurrentIndex()
    }

    readonly property Timer _confirmFetchTimer: Timer {
        interval: 1800
        repeat: false
        onTriggered: {
            if (!root._alive || !root.enabled || !root.isSPlayerActive || !root._connected) {
                return;
            }
            if (root._loadedTrackId.length > 0 && root._loadedTrackId === root._confirmPendingTrackId) {
                root._confirmFetchedTrackId = root._loadedTrackId;
                root._fetchLyrics(root._loadedTrackId, root._loadedLineCount);
            }
        }
    }

    onEnabledChanged: {
        if (enabled && isSPlayerActive) {
            _pollNowPlaying();
        } else if (!enabled) {
            _resetAndAbort();
        }
    }

    onIsSPlayerActiveChanged: {
        if (enabled && isSPlayerActive) {
            _pollNowPlaying();
        } else {
            _resetAndAbort();
        }
    }

    onPlayerTitleChanged: {
        if (enabled && isSPlayerActive) {
            _pollNowPlaying();
        }
    }

    onPlayerPlaybackStatusChanged: {
        if (enabled && isSPlayerActive) {
            _pollNowPlaying();
        }
    }

    onApiHostChanged: {
        if (enabled && isSPlayerActive) {
            _resetLyricCache();
            _pollNowPlaying();
        }
    }

    onApiPortChanged: {
        if (enabled && isSPlayerActive) {
            _resetLyricCache();
            _pollNowPlaying();
        }
    }

    Component.onCompleted: {
        if (enabled && isSPlayerActive) {
            _pollNowPlaying();
        }
    }

    Component.onDestruction: {
        _alive = false;
        _abortAllXhrs();
        _pollTimer.stop();
        _tickTimer.stop();
        _confirmFetchTimer.stop();
    }

    function seekToLine(index) {
        if (!root.active || !root._hasTimedLines) {
            return;
        }
        if (index < 0 || index >= root._lines.length) {
            return;
        }

        var line = root._lines[index];
        var targetMs = Logic.computeSeekTargetMs(line, root._lyricOffsetMs, root._durationMs);
        var now = Date.now();

        root._anchorPosMs = targetMs;
        root._anchorClockMs = now;
        root._anchorInitialized = true;
        root._seekHoldTargetMs = targetMs;
        root._seekHoldUntil = now + 1500;
        root._pausedSeekAnchorActive = !root._playing;
        root._updateCurrentIndex();

        if (root._seekXhr) {
            try {
                root._seekXhr.abort();
            } catch (e) {}
            root._seekXhr = null;
        }

        var xhr = new XMLHttpRequest();
        root._seekXhr = xhr;
        var url = Logic.buildBaseUrl(root.apiHost, root.apiPort) + "/api/seek";

        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (root._seekXhr === xhr) {
                root._seekXhr = null;
            }
            if (!root._alive) {
                return;
            }
            if (xhr.status === 200) {
                root.seekCompleted();
            }
        };

        try {
            xhr.open("POST", url);
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.send(JSON.stringify({ positionMs: targetMs }));
        } catch (err) {
            if (root._seekXhr === xhr) {
                root._seekXhr = null;
            }
        }
    }

    function _abortAllXhrs() {
        var list = [_nowPlayingXhr, _lyricsXhr, _seekXhr];
        for (var i = 0; i < list.length; i++) {
            if (list[i]) {
                try {
                    list[i].abort();
                } catch (e) {}
            }
        }
        _nowPlayingXhr = null;
        _lyricsXhr = null;
        _seekXhr = null;
        _nowPlayingPendingSince = 0;
        _lyricsPendingSince = 0;
    }

    function _resetLyricCache() {
        _lines = [];
        _hasTimedLines = false;
        _hasWordTimedLines = false;
        _currentPositionMs = 0;
        _currentIndex = -1;
        _loadingLyrics = false;
        _loadedTrackId = "";
        _loadedLineCount = -1;
        _confirmPendingTrackId = "";
        _confirmFetchedTrackId = "";
        _confirmFetchTimer.stop();
    }

    function _resetAndAbort() {
        _reqSeq += 1;
        _lyricsReqSeq += 1;
        _abortAllXhrs();
        _connected = false;
        _playing = false;
        _playState = "idle";
        _speed = 1.0;
        _lyricOffsetMs = 0;
        _durationMs = 0;
        _anchorPosMs = 0;
        _anchorClockMs = 0;
        _anchorInitialized = false;
        _lastAnchorTrackId = "";
        _seekHoldUntil = 0;
        _seekHoldTargetMs = -1;
        _pausedSeekAnchorActive = false;
        _resetLyricCache();
    }

    function _markDisconnected() {
        _connected = false;
        _playing = false;
        _playState = "idle";
        _anchorInitialized = false;
        _seekHoldUntil = 0;
        _seekHoldTargetMs = -1;
        _pausedSeekAnchorActive = false;
        _resetLyricCache();
    }

    function _updateCurrentIndex() {
        if (!_connected || !_hasTimedLines || _playState === "stopped" || _playState === "idle" || _lines.length === 0) {
            if (_currentPositionMs !== 0) {
                _currentPositionMs = 0;
            }
            if (_currentIndex !== -1) {
                _currentIndex = -1;
            }
            return;
        }

        var estimatedPos = _anchorPosMs;
        if (_anchorInitialized && _playing) {
            estimatedPos += Math.max(0, Date.now() - _anchorClockMs) * _speed;
        }
        var effectiveMs = estimatedPos + _lyricOffsetMs;
        if (_currentPositionMs !== effectiveMs) {
            _currentPositionMs = effectiveMs;
        }
        var idx = Logic.pickActiveIndex(_lines, effectiveMs, _hasTimedLines);
        if (idx !== _currentIndex) {
            _currentIndex = idx;
        }
    }

    function _pollNowPlaying() {
        if (!_alive || !root.enabled || !root.isSPlayerActive) {
            return;
        }

        var now = Date.now();
        if (_nowPlayingXhr) {
            if (now - _nowPlayingPendingSince < 2000) {
                return;
            }
            try {
                _nowPlayingXhr.abort();
            } catch (e) {}
            _nowPlayingXhr = null;
        }

        var xhr = new XMLHttpRequest();
        var seq = ++_reqSeq;
        _nowPlayingXhr = xhr;
        _nowPlayingPendingSince = now;

        var url = Logic.buildBaseUrl(root.apiHost, root.apiPort) + "/api/now-playing";
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (root._nowPlayingXhr === xhr) {
                root._nowPlayingXhr = null;
                root._nowPlayingPendingSince = 0;
            }
            if (!root._alive || seq !== root._reqSeq || !root.enabled || !root.isSPlayerActive) {
                return;
            }

            if (xhr.status !== 200) {
                root._markDisconnected();
                return;
            }

            var data = null;
            try {
                data = JSON.parse(xhr.responseText);
            } catch (err) {
                root._markDisconnected();
                return;
            }

            if (!Logic.isValidNowPlayingPayload(data)) {
                root._markDisconnected();
                return;
            }

            root._applyNowPlaying(data);
        };

        try {
            xhr.open("GET", url);
            xhr.send();
        } catch (err) {
            if (_nowPlayingXhr === xhr) {
                _nowPlayingXhr = null;
                _nowPlayingPendingSince = 0;
            }
        }
    }

    function _applyNowPlaying(data) {
        _connected = true;

        var trackObj = (data.track && typeof data.track === "object") ? data.track : null;
        var trackId = (trackObj && trackObj.id !== undefined && trackObj.id !== null) ? String(trackObj.id) : "";
        var durationMs = (trackObj && typeof trackObj.duration === "number" && Number.isFinite(trackObj.duration))
            ? trackObj.duration
            : 0;
        var lyricAvailable = Boolean(data.lyricAvailable);
        var lyricLineCount = Number(data.lyricLineCount || 0);

        var nextPlaying = Boolean(data.playing);
        var nextPlayState = typeof data.state === "string" ? data.state : "idle";
        var nextSpeed = (typeof data.speed === "number" && Number.isFinite(data.speed) && data.speed > 0)
            ? data.speed
            : 1.0;
        var nextOffset = (typeof data.lyricOffsetMs === "number" && Number.isFinite(data.lyricOffsetMs))
            ? Math.trunc(data.lyricOffsetMs)
            : 0;

        var now = Date.now();
        if (trackId !== _lastAnchorTrackId) {
            _lastAnchorTrackId = trackId;
            _confirmFetchedTrackId = "";
            _pausedSeekAnchorActive = false;
            _seekHoldUntil = 0;
            _seekHoldTargetMs = -1;
            _anchorInitialized = false;
        }

        var wasPlaying = _playing;
        if (nextSpeed !== _speed) {
            if (_anchorInitialized && _playing) {
                _anchorPosMs += Math.max(0, now - _anchorClockMs) * _speed;
                _anchorClockMs = now;
            }
            _speed = nextSpeed;
        }

        _playing = nextPlaying;
        _playState = nextPlayState;
        _lyricOffsetMs = nextOffset;
        _durationMs = durationMs;

        var rawPos = (typeof data.position === "number" && Number.isFinite(data.position)) ? data.position : 0;
        var sendTs = (typeof data.sendTimestamp === "number" && Number.isFinite(data.sendTimestamp))
            ? data.sendTimestamp
            : now;
        var delayMs = Math.max(0, now - sendTs);
        var candidatePos = rawPos + (nextPlaying ? delayMs * _speed : 0);

        if (nextPlaying) {
            _pausedSeekAnchorActive = false;
        }

        if (_pausedSeekAnchorActive && !nextPlaying) {
            // Preserve local seek anchor while paused until playback resumes or track changes.
        } else if (now < _seekHoldUntil) {
            if (Math.abs(rawPos - _seekHoldTargetMs) < 750) {
                _seekHoldUntil = 0;
                _anchorPosMs = candidatePos;
                _anchorClockMs = now;
                _anchorInitialized = true;
            }
        } else {
            if (!_anchorInitialized || !nextPlaying || wasPlaying !== nextPlaying) {
                _anchorPosMs = candidatePos;
                _anchorClockMs = now;
                _anchorInitialized = true;
            } else {
                var projectedPos = _anchorPosMs + Math.max(0, now - _anchorClockMs) * _speed;
                if (Math.abs(candidatePos - projectedPos) > 300) {
                    _anchorPosMs = candidatePos;
                    _anchorClockMs = now;
                }
            }
        }

        if (!trackId || !lyricAvailable || lyricLineCount <= 0) {
            _lines = [];
            _hasTimedLines = false;
            _hasWordTimedLines = false;
            _currentPositionMs = 0;
            _currentIndex = -1;
            _loadingLyrics = false;
            _loadedTrackId = trackId;
            _loadedLineCount = 0;
            _confirmFetchTimer.stop();
        } else if (trackId !== _loadedTrackId || lyricLineCount !== _loadedLineCount) {
            _fetchLyrics(trackId, lyricLineCount);
            if (trackId !== _confirmFetchedTrackId) {
                _confirmPendingTrackId = trackId;
                _confirmFetchTimer.restart();
            }
        }

        _updateCurrentIndex();
    }

    function _fetchLyrics(expectedTrackId, expectedLineCount) {
        if (!_alive || !root.enabled || !root.isSPlayerActive) {
            return;
        }

        var now = Date.now();
        if (_lyricsXhr) {
            try {
                _lyricsXhr.abort();
            } catch (e) {}
            _lyricsXhr = null;
        }

        var xhr = new XMLHttpRequest();
        var seq = ++_lyricsReqSeq;
        _lyricsXhr = xhr;
        _lyricsPendingSince = now;
        _loadingLyrics = true;

        var url = Logic.buildBaseUrl(root.apiHost, root.apiPort) + "/api/lyrics";
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (root._lyricsXhr === xhr) {
                root._lyricsXhr = null;
                root._lyricsPendingSince = 0;
            }
            if (!root._alive || seq !== root._lyricsReqSeq || !root.enabled || !root.isSPlayerActive) {
                return;
            }

            root._loadingLyrics = false;
            if (xhr.status !== 200) {
                return;
            }

            var data = null;
            try {
                data = JSON.parse(xhr.responseText);
            } catch (err) {
                return;
            }

            if (!data || typeof data !== "object") {
                return;
            }

            var respTrackId = (data.trackId !== undefined && data.trackId !== null) ? String(data.trackId) : "";
            if (expectedTrackId && respTrackId && respTrackId !== expectedTrackId) {
                return;
            }

            root._loadedTrackId = respTrackId || expectedTrackId;
            root._loadedLineCount = Array.isArray(data.lyric) ? data.lyric.length : expectedLineCount;
            if (typeof data.lyricOffsetMs === "number" && Number.isFinite(data.lyricOffsetMs)) {
                root._lyricOffsetMs = Math.trunc(data.lyricOffsetMs);
            }

            var normalized = Logic.normalizeLines(data.lyric, data.source);
            root._lines = normalized.lines;
            root._hasTimedLines = normalized.hasTimedLines;
            root._hasWordTimedLines = normalized.hasWordTimedLines;
            root._updateCurrentIndex();
        };

        try {
            xhr.open("GET", url);
            xhr.send();
        } catch (err) {
            if (_lyricsXhr === xhr) {
                _lyricsXhr = null;
                _lyricsPendingSince = 0;
            }
            _loadingLyrics = false;
        }
    }
}
