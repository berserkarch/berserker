pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.globals

// Text and barcode recognition for the standalone shell (X11, Hyprland),
// answering the ocr.* calls the Go daemon served. The region is grabbed by
// LocalScreenshot (from the frozen frame the selection overlay showed),
// read with tesseract (text) or zbarimg (QR codes and barcodes), and the
// result is copied to the clipboard.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    // tesseract fails on a language whose data isn't installed: keep only
    // the configured ones it lists.
    readonly property string textScript: `
img="$1"; langs="$2"
have=$(tesseract --list-langs 2>/dev/null | tail -n +2)
use=""
for l in $(printf "%s" "$langs" | tr "+" " "); do
    printf "%s\\n" "$have" | grep -qx "$l" && use="\${use:+$use+}$l"
done
[ -n "$use" ] || use=eng
tesseract "$img" - -l "$use" 2>/dev/null
`

    function recognize(kind, params, reply) {
        const path = root.runtimeDir + "/berserker-ocr-" + Date.now() + ".png";
        LocalScreenshot.grab(path, params.x, params.y, params.width, params.height, "", (grabbed, errText) => {
            if (!grabbed)
                return reply(null, "capture failed: " + String(errText || "").trim());
            const argv = kind === "barcode"
                ? ["zbarimg", "--quiet", "--raw", path]
                : ["sh", "-c", root.textScript, "sh", path, String(params.langs || "eng")];
            LocalBackend.run(argv, (code, out) => {
                LocalBackend.run(["rm", "-f", path], null);
                // zbarimg exits 4 when it finds no code
                const text = (code === 0 ? out : "").trim();
                if (text !== "")
                    LocalBackend.call("clipboard.copyText", {text: text}, null);
                reply(kind === "barcode" ? {content: text} : {text: text}, undefined);
            });
        });
    }

    function call(method, params, reply) {
        switch (method) {
        case "ocr.text":
            root.recognize("text", params, reply);
            return;
        case "ocr.barcode":
            root.recognize("barcode", params, reply);
            return;
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }
}
