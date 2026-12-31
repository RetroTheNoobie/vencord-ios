// Only in the simulator test build: looks at the real page from inside and prints what it finds. Never signs in.
import WebKit
@MainActor func steps() async {
    func js(_ s: String) async -> String { do { return "\(try await Page.now!.web.callAsyncJavaScript(s, contentWorld: .page) ?? "nil")" } catch { return "ERROR \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)" } }
    func note(_ n: String, _ s: String) async { print("STEP \(n): \(await js(s))"); fflush(stdout) }
    func wait(_ s: String) async -> Bool { for _ in 0..<90 { if await js("try{return !!(\(s))}catch{return false}") == "1" { return true }; try? await Task.sleep(nanoseconds: 1_000_000_000) }; return false }
    print("STEP login page: \(await wait("document.querySelector('input[type=password]')"))")
    print("STEP shot login"); fflush(stdout); try? await Task.sleep(nanoseconds: 20_000_000_000)
    await note("address", "return location.pathname"); await note("agent", "return navigator.userAgent")
    await note("vencord", "return typeof Vencord + ' ' + Object.keys(Vencord.Plugins.plugins).length + ' plugins'")
    await note("patched", "const p=Vencord.Plugins.patches; return Vencord.Webpack.wreq ? 'webpack found, modules '+Object.keys(Vencord.Webpack.wreq.m).length : 'no webpack'")
    await note("entry", "return Vencord.Plugins.plugins.Settings.customEntries.some(e=>e.key==='vencord_ios')")
    await note("css", "return [...document.querySelectorAll('style')].some(s=>s.textContent.includes('.vc-'))")
    await note("blocked fetch", "const r=await fetch('https://raw.githubusercontent.com/Vendicated/Vencord/main/package.json'); return r.status+' '+(await r.json()).name")
    await note("home network refused", "try{await webkit.messageHandlers.app.postMessage({op:'fetch',url:'https://192.168.1.1/'});return 'NOT refused'}catch(e){return 'refused'}")
    await note("theme", "Vencord.Settings.themeLinks=['https://raw.githubusercontent.com/refact0r/system24/main/theme/system24.theme.css']; await new Promise(r=>setTimeout(r,6000)); const s=document.getElementById('vencord-themes'); return s ? s.textContent.length+' characters, imports left '+(s.textContent.match(/@import/g)||[]).length+', rules '+s.sheet.cssRules.length : 'no style'")
    print("STEP ready"); fflush(stdout); try? await Task.sleep(nanoseconds: 20_000_000_000)
    await note("theme off", "Vencord.Settings.themeLinks=[]; await new Promise(r=>setTimeout(r,1000)); return document.getElementById('vencord-themes').textContent.length")
    do { print("STEP update: \(try await Bundle_.update())") } catch { print("STEP update: \(error)") }
    await note("settings", "webkit.messageHandlers.app.postMessage({op:'settings'}); return 'asked'"); try? await Task.sleep(nanoseconds: 2_000_000_000); print("STEP settings open: \(Page.now!.presentedViewController != nil)"); print("STEP shot settings"); fflush(stdout); try? await Task.sleep(nanoseconds: 20_000_000_000)
    Page.now!.dismiss(animated: false); set.set(true, forKey: "safe"); Page.now!.start(); try? await Task.sleep(nanoseconds: 3_000_000_000)
    print("STEP safe mode login page: \(await wait("document.querySelector('input[type=password]')"))"); await note("safe mode", "return typeof Vencord"); set.removeObject(forKey: "safe"); print("STEP end"); fflush(stdout); exit(0)
}
