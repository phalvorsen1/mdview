# MDView app icon

`MDView-AppIcon.svg` is the Ink Fold vector source. The flat folded-paper
silhouette and heavy Markdown mark keep their contrast at small sizes.

`MDView-AppIcon-Master.png` is the opaque, unmasked 1024 × 1024 render of
the SVG. The existing macOS asset catalog uses raster sizes from 16 through
1024 pixels. To regenerate them from the exported master:

```sh
catalog=Sources/MDView/Resources/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
  sips -z "$size" "$size" Design/AppIcon/MDView-AppIcon-Master.png \
    --out "$catalog/AppIcon-$size.png"
done
```
