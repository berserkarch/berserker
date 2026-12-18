pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "LinkPreviewParse.js" as LinkPreviewParse

// Link previews for clipboard URLs in the standalone shell (X11, Hyprland),
// answering linkpreview.fetch like the Go daemon did: YouTube and X through
// their oEmbed endpoints, any other page from its OpenGraph tags
// (LinkPreviewParse.js).
Singleton {
    id: root

    function fail(reply, message) {
        reply({error: message}, undefined);
    }

    function fetchYouTube(url, id, reply, fallback) {
        LocalBackend.httpGetJson("https://www.youtube.com/oembed?format=json&url=" + encodeURIComponent("https://www.youtube.com/watch?v=" + id), (data, error) => {
            if (error || !data)
                return fallback();
            reply({
                title: data.title || "",
                description: data.author_name || "",
                image: String(data.thumbnail_url || "").replace("hqdefault", "maxresdefault"),
                url: url,
                request_url: url,
                site_name: "YouTube",
                type: "video",
                favicon: "https://www.youtube.com/favicon.ico",
                author: data.author_name || "",
                video_id: id
            }, undefined);
        });
    }

    function fetchTwitter(url, reply, fallback) {
        LocalBackend.httpGetJson("https://publish.twitter.com/oembed?url=" + encodeURIComponent(url), (data, error) => {
            if (error || !data)
                return fallback();
            reply({
                title: data.author_name || "",
                description: String(data.html || "").replace(/<[^>]+>/g, ""),
                image: "",
                url: url,
                request_url: url,
                site_name: "X (Twitter)",
                type: "article",
                favicon: "https://abs.twimg.com/favicons/twitter.3.ico",
                author: data.author_name || ""
            }, undefined);
        });
    }

    function fetchGeneric(url, timeoutSec, reply) {
        const xhr = new XMLHttpRequest();
        xhr.timeout = Math.max(1, timeoutSec) * 1000;
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (xhr.status < 200 || xhr.status >= 300)
                return root.fail(reply, "HTTP " + xhr.status);
            const page = String(xhr.responseURL || url);
            // Only the head matters; cap the work on huge pages
            reply(LinkPreviewParse.parse(String(xhr.responseText).slice(0, 512 * 1024), page, url), undefined);
        };
        xhr.open("GET", url);
        xhr.setRequestHeader("Accept", "text/html,application/xhtml+xml;q=0.9,*/*;q=0.8");
        xhr.send();
    }

    function call(method, params, reply) {
        if (method !== "linkpreview.fetch")
            return reply(null, "not available in the standalone shell: " + method);
        const url = String(params.url || "");
        if (!/^https?:\/\//i.test(url))
            return root.fail(reply, "Invalid URL");
        const timeout = Number(params.timeout) || 5;
        const generic = () => root.fetchGeneric(url, timeout, reply);
        const ytId = LinkPreviewParse.youTubeId(url);
        if (ytId)
            return root.fetchYouTube(url, ytId, reply, generic);
        if (/:\/\/(www\.)?(twitter|x)\.com\//i.test(url))
            return root.fetchTwitter(url, reply, generic);
        generic();
    }
}
