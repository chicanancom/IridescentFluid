import Cocoa
import WebKit

final class CaptureDelegate: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    let outputPath: String

    init(webView: WKWebView, outputPath: String) {
        self.webView = webView
        self.outputPath = outputPath
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let js = """
            (() => {
                const c = document.getElementById('glCanvas');
                if (!c) return null;
                c.width = 3024;
                c.height = 1964;
                gl.viewport(0, 0, 3024, 1964);
                gl.useProgram(program);
                gl.uniform2f(uniforms.resolution, 3024, 1964);
                gl.uniform1f(uniforms.time, accumulatedTime || 12.5);
                gl.uniform2f(uniforms.mouse, state.mouse.x, state.mouse.y);
                gl.uniform1f(uniforms.waveScale, state.waveScale);
                gl.uniform1f(uniforms.blur, state.blur);
                gl.uniform1f(uniforms.darkness, state.darkness);
                gl.uniform1f(uniforms.grain, state.grain);
                gl.uniform1f(uniforms.iridescence, state.iridescence);
                gl.uniform3fv(uniforms.c0, state.currentColors.c0);
                gl.uniform3fv(uniforms.c1, state.currentColors.c1);
                gl.uniform3fv(uniforms.c2, state.currentColors.c2);
                gl.uniform3fv(uniforms.c3, state.currentColors.c3);
                gl.uniform3fv(uniforms.c4, state.currentColors.c4);
                gl.drawArrays(gl.TRIANGLES, 0, 6);
                return c.toDataURL('image/png');
            })();
            """
            self.webView.evaluateJavaScript(js) { result, error in
                if let error = error {
                    fputs("JS error: \(error)\n", stderr)
                    NSApp.terminate(nil)
                    return
                }
                guard let dataURL = result as? String,
                      let commaIdx = dataURL.firstIndex(of: ",") else {
                    fputs("Invalid dataURL\n", stderr)
                    NSApp.terminate(nil)
                    return
                }
                let base64Str = String(dataURL[dataURL.index(after: commaIdx)...])
                guard let data = Data(base64Encoded: base64Str) else {
                    fputs("Base64 decode failed\n", stderr)
                    NSApp.terminate(nil)
                    return
                }
                do {
                    try data.write(to: URL(fileURLWithPath: self.outputPath))
                    print("Saved wallpaper: \(self.outputPath)")
                } catch {
                    fputs("Write error: \(error)\n", stderr)
                }
                NSApp.terminate(nil)
            }
        }
    }
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: capture_wallpaper <html_path> <output_png>\n", stderr)
    exit(1)
}
let htmlPath = args[1]
let outputPath = args[2]

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

// 1512x982 on 2x Retina = 3024x1964 pixels; fallback to 1512x982 if 1x
let scale = NSScreen.main?.backingScaleFactor ?? 2.0
let logicalW = 3024.0 / scale
let logicalH = 1964.0 / scale

let window = NSWindow(
    contentRect: NSRect(x: -10000, y: -10000, width: logicalW, height: logicalH),
    styleMask: [.borderless],
    backing: .buffered,
    defer: false
)

let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: logicalW, height: logicalH))
window.contentView = webView
window.orderBack(nil)

let delegate = CaptureDelegate(webView: webView, outputPath: outputPath)
webView.navigationDelegate = delegate

let url = URL(fileURLWithPath: htmlPath)
webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())

DispatchQueue.main.asyncAfter(deadline: .now() + 15.0) {
    fputs("Timed out waiting for WebGL capture\n", stderr)
    NSApp.terminate(nil)
}

app.run()
