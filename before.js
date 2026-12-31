// Runs before Vencord. Remembers style sheets kept as blobs, since Discord's page rules do not let a page import them.
window.__sheets = new Map();
{
    const make = URL.createObjectURL, drop = URL.revokeObjectURL;
    URL.createObjectURL = b => { const u = make.call(URL, b); if (b?.type === "text/css") __sheets.set(u, b); return u; };
    URL.revokeObjectURL = u => { __sheets.delete(u); drop.call(URL, u); };
}
