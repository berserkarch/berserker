.pragma library

// Link preview metadata from a page's HTML: OpenGraph and Twitter tags,
// the <title> fallback and the best favicon (svg > png > ico, then size),
// in the shape ClipboardService expects. Used by LocalLinkPreview.qml.

// Attributes of one tag: { name: value }, names lower-cased.
function attributes(tag) {
    const attrs = {};
    const re = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*(?:=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
    let m;
    // skip the tag name
    const body = tag.replace(/^<\s*[a-zA-Z]+/, "");
    while ((m = re.exec(body)) !== null)
        attrs[m[1].toLowerCase()] = decodeEntities(m[2] ?? m[3] ?? m[4] ?? "");
    return attrs;
}

function decodeEntities(text) {
    return String(text)
        .replace(/&#x([0-9a-f]+);/gi, (m, h) => String.fromCodePoint(parseInt(h, 16)))
        .replace(/&#(\d+);/g, (m, d) => String.fromCodePoint(parseInt(d, 10)))
        .replace(/&quot;/g, "\"").replace(/&#39;|&apos;/g, "'")
        .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ")
        .replace(/&amp;/g, "&");
}

function origin(url) {
    const m = String(url).match(/^(https?:\/\/[^\/?#]+)/i);
    return m ? m[1] : "";
}

// ref resolved against the page URL
function resolve(ref, pageUrl) {
    if (!ref)
        return "";
    if (/^[a-z][a-z0-9+.-]*:/i.test(ref))
        return ref;
    if (ref.startsWith("//"))
        return (String(pageUrl).match(/^([a-z]+:)/i) || ["", "https:"])[1] + ref;
    if (ref.startsWith("/"))
        return origin(pageUrl) + ref;
    const dir = String(pageUrl).replace(/[?#].*$/, "").replace(/\/[^\/]*$/, "/");
    return dir + ref;
}

function faviconScore(size) {
    if (size >= 32 && size <= 128)
        return size;
    if (size > 128)
        return 128 - Math.floor((size - 128) / 10);
    return size;
}

function parse(html, pageUrl, requestUrl) {
    const meta = {title: "", description: "", image: "", url: requestUrl, site_name: "", type: "website", favicon: ""};
    const page = String(html);
    const icons = [];
    const tagRe = /<(meta|link)\b[^>]*>/gi;
    let m;
    while ((m = tagRe.exec(page)) !== null) {
        const a = attributes(m[0]);
        if (m[1].toLowerCase() === "link") {
            const rel = (a.rel || "").toLowerCase();
            if (rel.indexOf("icon") === -1 || !a.href)
                continue;
            const href = a.href.toLowerCase();
            const type = (a.type || "").toLowerCase();
            const priority = href.indexOf(".svg") !== -1 || type.indexOf("svg") !== -1 ? 3
                : href.indexOf(".png") !== -1 || type.indexOf("png") !== -1 ? 2 : 1;
            const size = parseInt((a.sizes || "").split("x")[0]) || 0;
            icons.push({href: a.href, priority: priority, score: faviconScore(size)});
            continue;
        }
        const content = a.content || "";
        if (!content)
            continue;
        const prop = a.property || "";
        const name = (a.name || "").toLowerCase();
        if (prop === "og:title") meta.title = content;
        else if (prop === "og:description") meta.description = content;
        else if (prop === "og:image") meta.image = content;
        else if (prop === "og:url") meta.url = content;
        else if (prop === "og:site_name") meta.site_name = content;
        else if (prop === "og:type") meta.type = content;
        if (!meta.title && name === "twitter:title") meta.title = content;
        else if (!meta.description && (name === "twitter:description" || name === "description")) meta.description = content;
        else if (!meta.image && name === "twitter:image") meta.image = content;
    }
    if (!meta.title) {
        const t = page.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
        if (t)
            meta.title = decodeEntities(t[1]).trim();
    }
    meta.image = resolve(meta.image, pageUrl);
    if (icons.length > 0) {
        let best = icons[0];
        for (const c of icons.slice(1))
            if (c.priority > best.priority || (c.priority === best.priority && c.score > best.score))
                best = c;
        meta.favicon = resolve(best.href, pageUrl);
    } else {
        meta.favicon = origin(pageUrl) ? origin(pageUrl) + "/favicon.ico" : "";
    }
    if (!meta.site_name)
        meta.site_name = origin(pageUrl).replace(/^https?:\/\//i, "").replace(/:\d+$/, "");
    meta.request_url = requestUrl;
    return meta;
}

// YouTube video id from a watch, short or youtu.be URL, or "".
function youTubeId(url) {
    const m = String(url).match(/(?:youtube\.com\/(?:watch\?(?:.*&)?v=|shorts\/|embed\/)|youtu\.be\/)([A-Za-z0-9_-]{11})/);
    return m ? m[1] : "";
}
