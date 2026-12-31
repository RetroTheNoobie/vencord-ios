// Runs right after Vencord. Settings entry and back handling follow Vendroid's vendroid_script.js (GPL-3.0, https://github.com/Vencord/Vendroid).
(() => {
    const css = "@CSS@";       // Vencord's own style sheet, put in by the app
    const native = (op, more) => webkit.messageHandlers.app.postMessage({ op, ...more });

    // What Discord's page rules block, the app fetches: without cookies, https only.
    const bytes = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
    async function load(url, how = {}) {
        const r = await native("fetch", { url, method: how.method ?? "GET", headers: Object.fromEntries(new Headers(how.headers ?? {})), body: how.body ?? null });
        return new Response([204, 205, 304].includes(r.status) ? null : bytes(r.body), { status: r.status, headers: r.headers });
    }
    const plain = window.fetch;
    window.fetch = async function (what, how) {
        try { return await plain.apply(this, arguments); }
        catch (e) {
            const url = typeof what === "string" ? what : what instanceof URL ? what.href : null, body = how?.body;
            if (!(e instanceof TypeError) || !url?.startsWith("https://") || /^https:\/\/([\w-]+\.)*(discord|discordapp|sentry)\.(com|net|io|gg|media)[/:]/.test(url) || (body != null && typeof body !== "string") || how?.signal?.aborted) throw e;
            try { return await load(url, how); } catch { throw e; }
        }
    };

    // Themes: @import is blocked too, so imported sheets are put in place of their @import lines.
    const kept = new Map();
    const sheet = url => { if (!kept.has(url)) kept.set(url, (__sheets.has(url) ? __sheets.get(url).text() : load(url).then(r => { if (!r.ok) throw new Error(r.status); return r.text(); })).catch(e => { kept.delete(url); throw e; })); return kept.get(url); };
    async function expand(text, base, depth = 0) {
        text = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/@charset[^;]*;/g, "");
        if (base) text = text.replace(/url\(\s*(["']?)(?!data:|blob:|https?:|#|\/\/)([^"')]+)\1\s*\)/g, (_, q, u) => `url("${new URL(u, base)}")`);
        const parts = []; let at = 0;
        for (const m of text.matchAll(/@import\s+(?:url\(\s*)?(?:"([^"]*)"|'([^']*)'|([^\s"')]+))\s*\)?([^;]*);?/g)) {
            parts.push(text.slice(at, m.index)); at = m.index + m[0].length;
            const url = m[1] ?? m[2] ?? m[3], rule = m[4].trim();
            parts.push((async () => {
                if (depth > 5) return "";
                try {
                    const full = new URL(url, base || undefined).href, inner = await expand(await sheet(full), full.startsWith("blob:") ? "" : full, depth + 1);
                    if (!rule) return inner;
                    const layer = /^layer(?:\(([^)]*)\))?$/.exec(rule); return layer ? `@layer ${layer[1] ?? ""}{${inner}}` : `@media ${rule}{${inner}}`;
                } catch (e) { console.warn("Theme not loaded:", url, e); return ""; }
            })());
        }
        parts.push(text.slice(at)); return (await Promise.all(parts)).join("\n");
    }
    function watch(style) {
        let ours = null, turn = 0;
        const run = async () => { const text = style.textContent; if (text === ours || !text.includes("@import")) return; const t = ++turn, all = await expand(text, ""); if (t === turn && style.textContent === text) style.textContent = ours = all; };
        new MutationObserver(run).observe(style, { childList: true, characterData: true, subtree: true }); run();
    }
    window.__expand = expand;

    // Everything below needs Vencord; without it (safe mode) Discord still works.
    if (!window.Vencord) return;
    VencordNative.quickCss.openEditor = async () => { const text = await native("css", { text: await VencordNative.quickCss.get() }); if (text != null) await VencordNative.quickCss.set(text); };
    VencordNative.native.openExternal = async url => void native("open", { url });

    document.addEventListener("DOMContentLoaded", () => {
        document.documentElement.append(Object.assign(document.createElement("style"), { textContent: css }));
        const find = () => { const s = document.getElementById("vencord-themes"); if (s) watch(s); return !!s; };
        if (!find()) { const t = setInterval(() => find() && clearInterval(t), 500); }
    }, { once: true });

    const { Webpack: { findLazy, onceReady, Common }, Components: { WebsiteIcon, Button }, Plugins: { plugins } } = Vencord;
    plugins.Settings.customEntries.push({ key: "vencord_ios", title: "iPhone App", Icon: WebsiteIcon, Component: () => Common.React.createElement(Button, { onClick: () => native("settings") }, "Open app settings") });

    const Escape = findLazy(m => m.binds?.length === 1 && m.binds[0] === "esc"); let side = false;
    onceReady.then(() => { for (const [t, v] of [["OPEN", true], ["CLOSE", false]]) Common.FluxDispatcher.subscribe("MOBILE_WEB_SIDEBAR_" + t, () => { side = v; }); });
    // A swipe from the left edge: closes what is open, else shows the channel list.
    window.VencordMobile = { onBackPress() { if (Escape.action() === false) return true; if (side) return false; Common.FluxDispatcher.dispatch({ type: "MOBILE_WEB_SIDEBAR_OPEN" }); return true; } };
})();
