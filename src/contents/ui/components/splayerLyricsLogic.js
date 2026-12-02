.pragma library

function isSPlayerIdentity(identity) {
    return typeof identity === "string" && identity.toLowerCase().indexOf("splayer") !== -1;
}

function buildBaseUrl(host, port) {
    var cleanHost = typeof host === "string" ? host.trim() : "";
    if (!cleanHost) {
        cleanHost = "127.0.0.1";
    }
    cleanHost = cleanHost.replace(/^https?:\/\//i, "").replace(/\/+$/, "");
    if (!cleanHost) {
        cleanHost = "127.0.0.1";
    }

    var parsedPort = Number(port);
    var cleanPort = (Number.isInteger(parsedPort) && parsedPort >= 1 && parsedPort <= 65535)
        ? parsedPort
        : 14558;

    return "http://" + cleanHost + ":" + cleanPort;
}

function isValidNowPlayingPayload(data) {
    return Boolean(
        data
        && typeof data === "object"
        && typeof data.sendTimestamp === "number"
        && Number.isFinite(data.sendTimestamp)
        && typeof data.lyricLineCount === "number"
        && Number.isFinite(data.lyricLineCount)
    );
}

function normalizeLines(rawLines) {
    if (!Array.isArray(rawLines)) {
        return { lines: [], hasTimedLines: false };
    }

    var result = [];
    var needsSort = false;
    var prevStart = -Infinity;

    for (var i = 0; i < rawLines.length; i++) {
        var item = rawLines[i];
        if (!item || item.isBG === true) {
            continue;
        }

        var text = "";
        if (Array.isArray(item.words)) {
            var parts = [];
            for (var j = 0; j < item.words.length; j++) {
                var w = item.words[j];
                if (w && w.word !== undefined && w.word !== null) {
                    parts.push(String(w.word));
                }
            }
            text = parts.join("");
        } else if (typeof item.text === "string") {
            text = item.text;
        }

        text = text.trim();
        if (text.length === 0) {
            continue;
        }

        var translated = typeof item.translatedLyric === "string" ? item.translatedLyric.trim() : "";
        var startTime = (typeof item.startTime === "number" && Number.isFinite(item.startTime))
            ? item.startTime
            : 0;
        var endTime = (typeof item.endTime === "number" && Number.isFinite(item.endTime))
            ? item.endTime
            : 0;

        if (startTime < prevStart) {
            needsSort = true;
        }
        prevStart = startTime;

        result.push({
            text: text,
            translatedLyric: translated,
            startTime: startTime,
            endTime: endTime,
            isDuet: Boolean(item.isDuet),
            _order: result.length
        });
    }

    if (needsSort) {
        result.sort(function (a, b) {
            if (a.startTime !== b.startTime) {
                return a.startTime - b.startTime;
            }
            return a._order - b._order;
        });
    }

    var hasTimedLines = false;
    for (var k = 0; k < result.length; k++) {
        delete result[k]._order;
        if (result[k].startTime > 0 || result[k].endTime > result[k].startTime) {
            hasTimedLines = true;
        }
    }

    return {
        lines: result,
        hasTimedLines: hasTimedLines
    };
}

function pickActiveIndex(lines, positionMs, hasTimedLines) {
    if (!hasTimedLines || !Array.isArray(lines) || lines.length === 0 || !Number.isFinite(positionMs)) {
        return -1;
    }

    if (positionMs < lines[0].startTime) {
        return -1;
    }

    // Upper-bound binary search: returns the last index with startTime <= positionMs.
    var lo = 0;
    var hi = lines.length - 1;
    var ans = -1;

    while (lo <= hi) {
        var mid = (lo + hi) >> 1;
        if (lines[mid].startTime <= positionMs) {
            ans = mid;
            lo = mid + 1;
        } else {
            hi = mid - 1;
        }
    }

    return ans;
}

function computePanelTexts(lines, activeIndex, options) {
    if (!Array.isArray(lines) || activeIndex < 0 || activeIndex >= lines.length) {
        return null;
    }

    var line = lines[activeIndex];
    if (!line || typeof line.text !== "string" || line.text.length === 0) {
        return null;
    }

    var opts = options || {};
    var doubleLine = opts.doubleLine !== false;
    var showTranslation = opts.showTranslation !== false;
    var showNextLineFallback = Boolean(opts.showNextLineFallback);
    var horizontal = opts.horizontal !== false;

    if (!doubleLine || !horizontal) {
        return {
            primary: line.text,
            secondary: ""
        };
    }

    var secondary = "";
    if (showTranslation && line.translatedLyric && line.translatedLyric.length > 0) {
        secondary = line.translatedLyric;
    } else if (showNextLineFallback && activeIndex + 1 < lines.length && lines[activeIndex + 1].text) {
        secondary = lines[activeIndex + 1].text;
    }

    return {
        primary: line.text,
        secondary: secondary
    };
}

function computeSeekTargetMs(line, lyricOffsetMs, durationMs) {
    if (!line || typeof line.startTime !== "number" || !Number.isFinite(line.startTime)) {
        return 0;
    }

    var offset = (typeof lyricOffsetMs === "number" && Number.isFinite(lyricOffsetMs)) ? lyricOffsetMs : 0;
    var target = Math.max(0, Math.round(line.startTime - offset));

    if (typeof durationMs === "number" && Number.isFinite(durationMs) && durationMs > 0) {
        target = Math.min(target, Math.round(durationMs));
    }

    return target;
}
