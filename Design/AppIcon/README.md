# MDView icon source

`MDView-AppIcon-Master.png` is the unmasked 1024-point master artwork for the
Folded Markdown identity. The asset catalog contains rasterized production
sizes from 16 through 1024 pixels. Keep the master unmasked so macOS can apply
the current system shape and material treatment.

The visual layers are intentionally separable for a future Icon Composer pass:

1. deep ink-to-cobalt background field;
2. frosted warm-white folded document plane;
3. cobalt glass M/downward ribbon;
4. cyan specular accent.

Do not add text, a baked rounded-square mask, or document-content glyphs to the
source image. The icon should remain recognizable at Finder, Dock, Quick Look,
and App Store sizes while letting macOS apply the current platform mask.
