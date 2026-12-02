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

function wordProgress(word, positionMs) {
    if (!word || !Number.isFinite(positionMs) || positionMs <= word.startTime) {
        return 0;
    }
    if (word.endTime <= word.startTime || positionMs >= word.endTime) {
        return 1;
    }
    return (positionMs - word.startTime) / (word.endTime - word.startTime);
}

function normalizeLines(rawLines, source) {
    if (!Array.isArray(rawLines)) {
        return { lines: [], hasTimedLines: false, hasWordTimedLines: false };
    }

    var sourceWordTimed = !(source && typeof source === "object" && source.wordTimed === false);
    var result = [];
    var needsSort = false;
    var prevStart = -Infinity;

    for (var i = 0; i < rawLines.length; i++) {
        var item = rawLines[i];
        if (!item || item.isBG === true) {
            continue;
        }

        var startTime = (typeof item.startTime === "number" && Number.isFinite(item.startTime))
            ? item.startTime
            : 0;
        var endTime = (typeof item.endTime === "number" && Number.isFinite(item.endTime))
            ? item.endTime
            : 0;

        var rawWords = [];
        var text = "";

        if (Array.isArray(item.words)) {
            for (var j = 0; j < item.words.length; j++) {
                var w = item.words[j];
                if (!w || w.word === undefined || w.word === null) {
                    continue;
                }
                var wordText = String(w.word);
                if (wordText.length === 0) {
                    continue;
                }
                var wStart = (typeof w.startTime === "number" && Number.isFinite(w.startTime))
                    ? w.startTime
                    : startTime;
                var wEnd = (typeof w.endTime === "number" && Number.isFinite(w.endTime))
                    ? w.endTime
                    : endTime;
                rawWords.push({
                    word: wordText,
                    startTime: wStart,
                    endTime: wEnd
                });
            }

            // Trim leading/trailing whitespace-only tokens and edge spaces so joined text === words.join("")
            while (rawWords.length > 0 && rawWords[0].word.trim().length === 0) {
                rawWords.shift();
            }
            while (rawWords.length > 0 && rawWords[rawWords.length - 1].word.trim().length === 0) {
                rawWords.pop();
            }
            if (rawWords.length > 0) {
                rawWords[0].word = rawWords[0].word.replace(/^\s+/, "");
                rawWords[rawWords.length - 1].word = rawWords[rawWords.length - 1].word.replace(/\s+$/, "");
            }

            var parts = [];
            for (var t = 0; t < rawWords.length; t++) {
                if (t > 0 && rawWords[t].word.trim().length === 0 && rawWords[t].startTime === 0 && rawWords[t].endTime === 0) {
                    rawWords[t].startTime = rawWords[t - 1].endTime;
                    rawWords[t].endTime = rawWords[t - 1].endTime;
                }
                parts.push(rawWords[t].word);
            }
            text = parts.join("");
        } else if (typeof item.text === "string") {
            text = item.text.trim();
        }

        if (text.length === 0) {
            continue;
        }

        var hasWordDuration = false;
        var firstWordStart = rawWords.length > 0 ? rawWords[0].startTime : 0;
        var hasDistinctStarts = false;
        for (var m = 0; m < rawWords.length; m++) {
            if (rawWords[m].endTime > rawWords[m].startTime) {
                hasWordDuration = true;
            }
            if (rawWords[m].startTime !== firstWordStart) {
                hasDistinctStarts = true;
            }
        }

        var lineWordTimed = sourceWordTimed
            && rawWords.length > 1
            && hasWordDuration
            && (hasDistinctStarts || rawWords[0].endTime < endTime);

        var translated = typeof item.translatedLyric === "string" ? item.translatedLyric.trim() : "";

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
            wordTimed: lineWordTimed,
            words: lineWordTimed ? rawWords : [],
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
    var hasWordTimedLines = false;
    for (var k = 0; k < result.length; k++) {
        delete result[k]._order;
        if (result[k].startTime > 0 || result[k].endTime > result[k].startTime) {
            hasTimedLines = true;
        }
        if (result[k].wordTimed) {
            hasWordTimedLines = true;
        }
    }

    return {
        lines: result,
        hasTimedLines: hasTimedLines,
        hasWordTimedLines: hasWordTimedLines
    };
}

function isListLike(v) {
    return Boolean(v && typeof v === "object" && typeof v.length === "number");
}

function wrapWordsIntoRows(words, maxWidth, measureWidth) {
    if (!isListLike(words) || words.length === 0) {
        return [];
    }
    if (!Number.isFinite(maxWidth) || maxWidth <= 0 || typeof measureWidth !== "function") {
        return [Array.prototype.slice.call(words)];
    }

    var rows = [];
    var currentRow = [];
    var currentWidth = 0;

    function trimTrailingSpaceTokens(row) {
        while (row.length > 0 && row[row.length - 1].word.trim().length === 0) {
            row.pop();
        }
        if (row.length > 0 && /\s+$/.test(row[row.length - 1].word)) {
            var last = row[row.length - 1];
            row[row.length - 1] = {
                word: last.word.replace(/\s+$/, ""),
                startTime: last.startTime,
                endTime: last.endTime
            };
        }
    }

    for (var i = 0; i < words.length; i++) {
        var token = words[i];
        if (!token || typeof token.word !== "string") {
            continue;
        }

        if (currentRow.length === 0 && token.word.trim().length === 0) {
            continue;
        }

        var wWidth = Math.max(0, Number(measureWidth(token.word)) || 0);
        if (currentRow.length > 0 && currentWidth + wWidth > maxWidth) {
            trimTrailingSpaceTokens(currentRow);
            if (currentRow.length > 0) {
                rows.push(currentRow);
            }
            currentRow = [];
            currentWidth = 0;
            if (token.word.trim().length === 0) {
                continue;
            }
        }

        currentRow.push(token);
        currentWidth += wWidth;
    }

    if (currentRow.length > 0) {
        trimTrailingSpaceTokens(currentRow);
        if (currentRow.length > 0) {
            rows.push(currentRow);
        }
    }

    return rows;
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
