import http from "node:http";

const args = process.argv.slice(2);
let port = 14559;
for (let i = 0; i < args.length; i++) {
    if (args[i] === "--port" && args[i + 1]) {
        port = Number(args[i + 1]) || 14559;
    }
}

let state = {
    track: {
        id: "mock-track-1",
        title: "Mock Song",
        artists: [{ name: "Mock Artist" }],
        album: { name: "Mock Album" },
        duration: 180000,
    },
    playing: true,
    state: "playing",
    speed: 1.0,
    position: 2500,
    lyricOffsetMs: 0,
    liked: false,
    lyric: [
        {
            words: [
                { startTime: 1000, endTime: 1600, word: "First " },
                { startTime: 1600, endTime: 2200, word: "mock " },
                { startTime: 2200, endTime: 3000, word: "lyric " },
                { startTime: 3000, endTime: 4000, word: "line" },
            ],
            translatedLyric: "第一句模拟歌词",
            romanLyric: "",
            startTime: 1000,
            endTime: 4000,
            isBG: false,
            isDuet: false,
        },
        {
            words: [
                { startTime: 4000, endTime: 5000, word: "Second " },
                { startTime: 5000, endTime: 6200, word: "mock " },
                { startTime: 6200, endTime: 8000, word: "lyric line" },
            ],
            translatedLyric: "第二句模拟歌词",
            romanLyric: "",
            startTime: 4000,
            endTime: 8000,
            isBG: false,
            isDuet: false,
        },
        {
            words: [{ startTime: 8000, endTime: 12000, word: "Third duet lyric line" }],
            translatedLyric: "第三句对唱模拟歌词",
            romanLyric: "",
            startTime: 8000,
            endTime: 12000,
            isBG: false,
            isDuet: true,
        },
    ],
};

function sendJson(res, statusCode, obj) {
    const body = JSON.stringify(obj);
    res.writeHead(statusCode, {
        "Content-Type": "application/json",
        "Content-Length": Buffer.byteLength(body),
    });
    res.end(body);
}

const server = http.createServer((req, res) => {
    const url = new URL(req.url || "/", `http://127.0.0.1:${port}`);

    if (req.method === "GET" && url.pathname === "/api/info") {
        return sendJson(res, 200, { name: "SPlayer-Next", version: "1.0.0-mock", wsClients: 0 });
    }

    if (req.method === "GET" && url.pathname === "/api/now-playing") {
        return sendJson(res, 200, {
            track: state.track,
            position: state.position,
            playing: state.playing,
            state: state.state,
            speed: state.speed,
            liked: state.liked,
            lyricOffsetMs: state.lyricOffsetMs,
            lyricAvailable: state.lyric.length > 0,
            lyricLineCount: state.lyric.length,
            sendTimestamp: Date.now(),
        });
    }

    if (req.method === "GET" && url.pathname === "/api/lyrics") {
        return sendJson(res, 200, {
            trackId: state.track.id,
            lyric: state.lyric,
            source: { source: "online", format: "ttml", platform: "mock", wordTimed: true },
            lyricOffsetMs: state.lyricOffsetMs,
        });
    }

    if (req.method === "POST" && url.pathname === "/api/seek") {
        let raw = "";
        req.on("data", (chunk) => {
            raw += chunk;
        });
        req.on("end", () => {
            try {
                const parsed = JSON.parse(raw || "{}");
                const pos = Number(parsed.positionMs);
                if (!Number.isFinite(pos) || pos < 0) {
                    return sendJson(res, 400, { error: "positionMs (number, >=0) required" });
                }
                state.position = pos;
                return sendJson(res, 200, { ok: true });
            } catch {
                return sendJson(res, 400, { error: "invalid json" });
            }
        });
        return;
    }

    sendJson(res, 404, { error: "not found" });
});

server.listen(port, "127.0.0.1", () => {
    console.log(`Mock SPlayer-Next server listening on http://127.0.0.1:${port}`);
});
