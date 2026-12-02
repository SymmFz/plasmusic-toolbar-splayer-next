import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const logicPath = path.resolve(__dirname, "../src/contents/ui/components/splayerLyricsLogic.js");
const rawSource = fs.readFileSync(logicPath, "utf8");
const runnableSource = rawSource.replace(/^\s*\.pragma\s+library\s*/m, "");

const Logic = new Function(
    runnableSource + "\nreturn { isSPlayerIdentity, buildBaseUrl, isValidNowPlayingPayload, wordProgress, normalizeLines, wrapWordsIntoRows, pickActiveIndex, computePanelTexts, computeSeekTargetMs };"
)();

test("isSPlayerIdentity matches SPlayer-Next case-insensitively and rejects others", () => {
    assert.equal(Logic.isSPlayerIdentity("SPlayer-Next"), true);
    assert.equal(Logic.isSPlayerIdentity("splayer"), true);
    assert.equal(Logic.isSPlayerIdentity("Firefox"), false);
    assert.equal(Logic.isSPlayerIdentity(""), false);
    assert.equal(Logic.isSPlayerIdentity(null), false);
});

test("buildBaseUrl sanitizes host and port with safe defaults", () => {
    assert.equal(Logic.buildBaseUrl("127.0.0.1", 14558), "http://127.0.0.1:14558");
    assert.equal(Logic.buildBaseUrl("  http://localhost/// ", 23333), "http://localhost:23333");
    assert.equal(Logic.buildBaseUrl("", 0), "http://127.0.0.1:14558");
    assert.equal(Logic.buildBaseUrl("192.168.1.10", 70000), "http://192.168.1.10:14558");
});

test("isValidNowPlayingPayload validates SPlayer-Next snapshot shape", () => {
    assert.equal(Logic.isValidNowPlayingPayload({ sendTimestamp: 1700000000000, lyricLineCount: 12 }), true);
    assert.equal(Logic.isValidNowPlayingPayload({ status: "ok" }), false);
    assert.equal(Logic.isValidNowPlayingPayload(null), false);
});

test("wordProgress computes word sweep progress across boundaries", () => {
    const word = { word: "Hello", startTime: 1000, endTime: 1500 };
    assert.equal(Logic.wordProgress(word, 900), 0);
    assert.equal(Logic.wordProgress(word, 1000), 0);
    assert.equal(Logic.wordProgress(word, 1250), 0.5);
    assert.equal(Logic.wordProgress(word, 1500), 1);
    assert.equal(Logic.wordProgress(word, 2000), 1);

    const zeroDur = { word: " ", startTime: 1200, endTime: 1200 };
    assert.equal(Logic.wordProgress(zeroDur, 1199), 0);
    assert.equal(Logic.wordProgress(zeroDur, 1200), 0);
    assert.equal(Logic.wordProgress(zeroDur, 1201), 1);
});

test("normalizeLines filters isBG, preserves word timing for TTML, and detects LRC fallback", () => {
    const { lines, hasTimedLines, hasWordTimedLines } = Logic.normalizeLines([
        {
            words: [
                { word: "  Hel", startTime: 1000, endTime: 1200 },
                { word: "lo", startTime: 1200, endTime: 1500 },
                { word: " ", startTime: 0, endTime: 0 },
                { word: "world  ", startTime: 1500, endTime: 1900 },
            ],
            translatedLyric: " 你好世界 ",
            startTime: 1000,
            endTime: 1900,
            isBG: false,
            isDuet: false,
        },
        { words: [{ word: "(ooh)" }], translatedLyric: "", startTime: 1200, endTime: 1500, isBG: true, isDuet: false },
        { words: [{ word: "   " }], translatedLyric: "", startTime: 1800, endTime: 2000, isBG: false, isDuet: false },
        { words: [{ word: "Plain LRC" }], translatedLyric: "逐行", startTime: 2000, endTime: 2800, isBG: false, isDuet: true },
    ], { format: "ttml", wordTimed: true });

    assert.equal(hasTimedLines, true);
    assert.equal(hasWordTimedLines, true);
    assert.equal(lines.length, 2);
    assert.deepEqual(lines[0], {
        text: "Hello world",
        translatedLyric: "你好世界",
        startTime: 1000,
        endTime: 1900,
        isDuet: false,
        wordTimed: true,
        words: [
            { word: "Hel", startTime: 1000, endTime: 1200 },
            { word: "lo", startTime: 1200, endTime: 1500 },
            { word: " ", startTime: 1500, endTime: 1500 },
            { word: "world", startTime: 1500, endTime: 1900 },
        ],
    });
    assert.deepEqual(lines[1], {
        text: "Plain LRC",
        translatedLyric: "逐行",
        startTime: 2000,
        endTime: 2800,
        isDuet: true,
        wordTimed: false,
        words: [],
    });

    // Respects source.wordTimed === false
    const lrcOverride = Logic.normalizeLines([
        {
            words: [
                { word: "A", startTime: 1000, endTime: 1200 },
                { word: "B", startTime: 1200, endTime: 1400 },
            ],
            startTime: 1000,
            endTime: 1400,
        },
    ], { format: "lrc", wordTimed: false });
    assert.equal(lrcOverride.hasWordTimedLines, false);
    assert.equal(lrcOverride.lines[0].wordTimed, false);
    assert.deepEqual(lrcOverride.lines[0].words, []);
});

test("wrapWordsIntoRows wraps cleanly and trims boundary spaces", () => {
    const words = [
        { word: "One", startTime: 0, endTime: 500 },
        { word: " ", startTime: 500, endTime: 500 },
        { word: "Two", startTime: 500, endTime: 1000 },
        { word: " ", startTime: 1000, endTime: 1000 },
        { word: "Three", startTime: 1000, endTime: 1500 },
    ];
    const measure = (txt) => txt.length * 10;

    const single = Logic.wrapWordsIntoRows(words, 200, measure);
    assert.equal(single.length, 1);
    assert.equal(single[0].map((w) => w.word).join(""), "One Two Three");

    const wrapped = Logic.wrapWordsIntoRows(words, 80, measure);
    assert.equal(wrapped.length, 2);
    assert.equal(wrapped[0].map((w) => w.word).join(""), "One Two");
    assert.equal(wrapped[1].map((w) => w.word).join(""), "Three");

    // Simulate Qt 6 QVariantList / array-like non-Array object
    const variantListLike = {
        0: { word: "Alpha", startTime: 0, endTime: 400 },
        1: { word: " ", startTime: 400, endTime: 400 },
        2: { word: "Beta", startTime: 400, endTime: 900 },
        length: 3,
    };
    const fromVariant = Logic.wrapWordsIntoRows(variantListLike, 80, measure);
    assert.equal(fromVariant.length, 2);
    assert.equal(fromVariant[0].map((w) => w.word).join(""), "Alpha");
    assert.equal(fromVariant[1].map((w) => w.word).join(""), "Beta");

    const fromVariantUnwrapped = Logic.wrapWordsIntoRows(variantListLike, 0, null);
    assert.equal(Array.isArray(fromVariantUnwrapped[0]), true);
    assert.equal(fromVariantUnwrapped[0].length, 3);
});

test("normalizeLines sorts out-of-order lines stably and detects untimed lyrics", () => {
    const untimed = Logic.normalizeLines([
        { words: [{ word: "Line 1" }], translatedLyric: "", startTime: 0, endTime: 0, isBG: false },
        { words: [{ word: "Line 2" }], translatedLyric: "", startTime: 0, endTime: 0, isBG: false },
    ]);
    assert.equal(untimed.hasTimedLines, false);
    assert.equal(untimed.hasWordTimedLines, false);
    assert.equal(untimed.lines.length, 2);

    const outOfOrder = Logic.normalizeLines([
        { words: [{ word: "B" }], startTime: 2000, endTime: 3000 },
        { words: [{ word: "A1" }], startTime: 1000, endTime: 1500 },
        { words: [{ word: "A2" }], startTime: 1000, endTime: 1500 },
    ]);
    assert.deepEqual(
        outOfOrder.lines.map((l) => l.text),
        ["A1", "A2", "B"]
    );
});

test("pickActiveIndex handles intro, boundaries, duplicate timestamps, last line, and untimed", () => {
    const lines = [
        { text: "L0", startTime: 1000, endTime: 2000 },
        { text: "L1a", startTime: 2000, endTime: 3000 },
        { text: "L1b", startTime: 2000, endTime: 3000 },
        { text: "L3", startTime: 5000, endTime: 7000 },
    ];

    assert.equal(Logic.pickActiveIndex(lines, 500, true), -1);
    assert.equal(Logic.pickActiveIndex(lines, 1000, true), 0);
    assert.equal(Logic.pickActiveIndex(lines, 1999, true), 0);
    assert.equal(Logic.pickActiveIndex(lines, 2000, true), 2);
    assert.equal(Logic.pickActiveIndex(lines, 99999, true), 3);
    assert.equal(Logic.pickActiveIndex(lines, 2500, false), -1);
    assert.equal(Logic.pickActiveIndex([], 2500, true), -1);
});

test("computePanelTexts handles single-line, translation, next-line fallback, vertical panel, and intro", () => {
    const lines = [
        { text: "First line", translatedLyric: "第一行" },
        { text: "Second line", translatedLyric: "" },
        { text: "Final line", translatedLyric: "" },
    ];

    assert.equal(Logic.computePanelTexts(lines, -1, { doubleLine: true }), null);

    assert.deepEqual(
        Logic.computePanelTexts(lines, 0, { doubleLine: true, showTranslation: true, showNextLineFallback: true, horizontal: true }),
        { primary: "First line", secondary: "第一行" }
    );

    assert.deepEqual(
        Logic.computePanelTexts(lines, 0, { doubleLine: false, showTranslation: true, horizontal: true }),
        { primary: "First line", secondary: "" }
    );

    assert.deepEqual(
        Logic.computePanelTexts(lines, 1, { doubleLine: true, showTranslation: true, showNextLineFallback: true, horizontal: true }),
        { primary: "Second line", secondary: "Final line" }
    );

    assert.deepEqual(
        Logic.computePanelTexts(lines, 2, { doubleLine: true, showTranslation: true, showNextLineFallback: true, horizontal: true }),
        { primary: "Final line", secondary: "" }
    );

    assert.deepEqual(
        Logic.computePanelTexts(lines, 0, { doubleLine: true, showTranslation: true, horizontal: false }),
        { primary: "First line", secondary: "" }
    );
});

test("computeSeekTargetMs applies lyricOffsetMs and clamps to [0, durationMs]", () => {
    assert.equal(Logic.computeSeekTargetMs({ startTime: 5000 }, 500, 120000), 4500);
    assert.equal(Logic.computeSeekTargetMs({ startTime: 200 }, 1000, 120000), 0);
    assert.equal(Logic.computeSeekTargetMs({ startTime: 119000 }, -2000, 120000), 120000);
    assert.equal(Logic.computeSeekTargetMs({ startTime: 119000 }, -2000, 0), 121000);
});
