---
title: MDView Showcase
author: MDView
---

# Markdown, beautifully rendered

MDView is a **fast**, private, native reader for the documents already on your Mac. It handles technical documentation, research notes, AI-generated plans, and long-form writing without importing them into a library.

> [!NOTE] Private by design
> Remote content is blocked until you explicitly trust it. Rendering, search, and reading tools stay on your Mac.

## A complete reading experience

- [x] GitHub Flavored Markdown
- [x] Mermaid diagrams and $\LaTeX$ math
- [x] Syntax highlighting for 190+ languages
- [x] Live reload that preserves your place
- [ ] Distractions

| Capability | MDView approach |
| --- | --- |
| Files | Read in place |
| Privacy | No analytics or accounts |
| Navigation | Outline, folder, and search |
| Intelligence | Optional and on-device |

## Diagrams that belong in the document

```mermaid
flowchart LR
    A[Local Markdown] --> B[Swift parser]
    B --> C[Secure renderer]
    C --> D[Beautiful reading]
```

## Code worth reading

```swift
let request = RenderRequest(
    source: markdown,
    theme: .system,
    resourcePolicy: .blocked
)
let result = try await RenderPipeline().render(request)
```

## Details that add up

Duplicate headings receive stable anchors, tables keep their headers visible, code blocks are copyable, and external edits re-render automatically. Wikilinks such as [[Architecture]] remain useful without locking files into a proprietary database.

### Footnotes

MDView reads at the speed of a focused Mac utility.[^speed]

[^speed]: The renderer has automated performance and memory measurements in the test suite.

