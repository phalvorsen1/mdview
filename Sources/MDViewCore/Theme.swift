import Foundation

public enum ThemeCSS {
    public static func css(for theme: ThemeID, textScale: Double, readingWidth: Double) -> String {
        let palette: String = switch theme {
        case .system: "--bg:light-dark(#f6f6f4,#161719);--paper:light-dark(#ffffff,#1e2023);--text:light-dark(#202124,#f2f2f0);--muted:light-dark(#686b70,#a8abb2);--accent:#2979ff;--rule:light-dark(#e4e4df,#35383d);--code:light-dark(#f4f5f7,#26292e);"
        case .paper: "--bg:#ece9e2;--paper:#fffdf8;--text:#27231d;--muted:#71695d;--accent:#1769aa;--rule:#e2ddd2;--code:#f4f0e7;"
        case .linen: "--bg:#e7e0d2;--paper:#f8f1e3;--text:#342d24;--muted:#776b5c;--accent:#9b4a2f;--rule:#d9ceba;--code:#eee5d4;"
        case .graphite: "--bg:#25272a;--paper:#303236;--text:#f2f2f2;--muted:#b5b7bd;--accent:#78a9ff;--rule:#45484e;--code:#24262a;"
        case .midnight: "--bg:#0b1020;--paper:#11182a;--text:#edf2ff;--muted:#9ba9c7;--accent:#63a4ff;--rule:#273451;--code:#0b1222;"
        case .nord: "--bg:#2e3440;--paper:#3b4252;--text:#eceff4;--muted:#d8dee9;--accent:#88c0d0;--rule:#4c566a;--code:#2e3440;"
        case .highContrast: "--bg:light-dark(#fff,#000);--paper:light-dark(#fff,#000);--text:light-dark(#000,#fff);--muted:light-dark(#222,#ddd);--accent:light-dark(#004bd6,#75b7ff);--rule:light-dark(#000,#fff);--code:light-dark(#f0f0f0,#111);"
        }

        return """
        :root { color-scheme: light dark; \(palette) --scale:\(max(0.5, min(textScale, 3))); --measure:\(max(420, min(readingWidth, 1800)))px; }
        * { box-sizing:border-box; }
        html { scroll-behavior:smooth; background:var(--bg); }
        body { margin:0; color:var(--text); background:var(--bg); font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",sans-serif; font-size:calc(17px * var(--scale)); line-height:1.68; text-rendering:optimizeLegibility; }
        main { max-width:var(--measure); min-height:100vh; margin:0 auto; padding:clamp(32px,6vw,76px) clamp(28px,6vw,84px) 96px; background:var(--paper); box-shadow:0 0 0 1px color-mix(in srgb,var(--rule) 55%,transparent); }
        h1,h2,h3,h4,h5,h6 { scroll-margin-top:32px; line-height:1.18; letter-spacing:-.025em; margin:1.7em 0 .55em; font-weight:720; }
        h1 { font-size:2.45em; margin-top:.25em; } h2 { font-size:1.72em; border-bottom:1px solid var(--rule); padding-bottom:.32em; } h3 { font-size:1.3em; }
        p { margin:.8em 0 1.05em; } a { color:var(--accent); text-decoration-thickness:.08em; text-underline-offset:.16em; }
        blockquote { margin:1.2em 0; padding:.15em 1.1em; color:var(--muted); border-left:3px solid var(--accent); background:color-mix(in srgb,var(--accent) 6%,transparent); border-radius:0 10px 10px 0; }
        .callout { border:1px solid color-mix(in srgb,var(--accent) 30%,var(--rule)); border-left:4px solid var(--accent); border-radius:12px; padding:.7em 1em; margin:1.2em 0; background:color-mix(in srgb,var(--accent) 7%,var(--paper)); }
        .callout-title { font-weight:700; text-transform:capitalize; margin-bottom:.25em; }
        code { font-family:"SFMono-Regular",Consolas,monospace; font-size:.88em; background:var(--code); border:1px solid var(--rule); border-radius:5px; padding:.12em .32em; }
        pre { position:relative; overflow:auto; background:var(--code); border:1px solid var(--rule); border-radius:12px; padding:2.45em 1.15em 1.1em; line-height:1.5; }
        pre code { border:0; padding:0; background:transparent; font-size:.84em; } .code-language { position:absolute; top:.55em; left:1em; color:var(--muted); font-size:.72em; font-weight:650; text-transform:uppercase; letter-spacing:.06em; }
        .copy-code { position:absolute; top:.42em; right:.5em; border:0; color:var(--muted); background:transparent; font:inherit; cursor:pointer; padding:.25em .45em; }
        .table-wrap { overflow:auto; border:1px solid var(--rule); border-radius:11px; margin:1.25em 0; } table { border-collapse:collapse; width:100%; font-size:.93em; } th,td { padding:.62em .8em; border-bottom:1px solid var(--rule); text-align:left; } th { position:sticky; top:0; background:var(--code); font-weight:700; }
        img,video { max-width:100%; height:auto; border-radius:10px; } hr { border:0; border-top:1px solid var(--rule); margin:2.2em 0; }
        .task { list-style:none; margin-left:-1.35em; } input[type=checkbox] { accent-color:var(--accent); }
        mark { background:color-mix(in srgb,#ffd54f 72%,transparent); color:inherit; border-radius:3px; padding:0 .08em; }
        .frontmatter { color:var(--muted); font-family:"SFMono-Regular",monospace; font-size:.78em; border:1px solid var(--rule); border-radius:10px; padding:.8em 1em; white-space:pre-wrap; }
        .math-display,.mermaid { overflow:auto; text-align:center; padding:1em; } .math-error,.mermaid-error { color:#d33; font-family:monospace; white-space:pre-wrap; }
        @media(max-width:720px){ main{padding:26px 22px 72px;box-shadow:none;} h1{font-size:2em;} }
        @media print { :root{--bg:#fff;--paper:#fff;--text:#000;--muted:#444;--rule:#ccc;--code:#f5f5f5;} main{max-width:none;padding:0;box-shadow:none;} a{color:inherit;} }
        @media (prefers-reduced-motion:reduce){ html{scroll-behavior:auto;} }
        """
    }
}

