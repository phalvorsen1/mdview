# MDView

MDView is a fast, private, read-only Markdown viewer for macOS 26 and later. It opens local Markdown documents as a native document app, renders entirely on-device, includes Finder Quick Look previews, and never collects document or usage data.

It includes CommonMark and GFM reading, tables and tasks, footnotes, front matter,
callouts, wikilinks, Mermaid, KaTeX, highlighted code, a live outline, private
folder search, live reload, themes, safe custom CSS, PDF/HTML export, printing,
App Shortcuts, and optional document-grounded Apple Intelligence tools.

## Build

```sh
xcodegen generate
xcodebuild -project MDView.xcodeproj -scheme MDView -destination 'platform=macOS' build
xcodebuild -project MDView.xcodeproj -scheme MDView -destination 'platform=macOS' test
```

Open `MDView.xcodeproj` to select your Apple Development team before archiving for distribution.

The current local release build is installed at `/Applications/MDView.app`.
Use Finder's **Open With > MDView**, then **Change All**, to make it the default
for Markdown files.

## Privacy

Documents stay on the Mac. Remote resources are blocked until the user explicitly trusts a host. MDView contains no analytics, advertising, account system, cloud service, or third-party AI provider.
