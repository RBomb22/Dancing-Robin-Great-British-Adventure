# High-Resolution Print Production Workflow (300 ppi Feasibility)

## Print Specification Target
- **Trimmed Spread:** 560 × 280 mm (280 × 280 mm square hardback)
- **With 3 mm Bleed:** 566 × 286 mm
- **Target Resolution (300 ppi):** ~6,685 × 3,378 px

## Native Generation vs. Tiled Detail Synthesis
Standard single-pass image generation typically outputs around ~1,408–2,048 px on the long edge (roughly 65–95 ppi at 560 mm width — suitable for web previews, NOT 300 ppi hardback print).

### Honest Distinction of Resolution Types
1. **Interpolation (Bicubic/Lanczos Upscale):** Increases pixel dimensions mathematically without adding genuine pen-and-ink line detail or legible distant faces. **Unacceptable alone** for 300 ppi search-and-find spreads.
2. **Tiled Detail Synthesis (Our Phase 4 Prototype):**
   - Step 1: Lock the approved master composition (`clean_master.png`) to guarantee global perspective, scale, lighting, and narrative placement.
   - Step 2: Divide the master into an overlapping tile grid (e.g., 2×2 = 4 tiles or 4×2 = 8 tiles, with ~12–15% overlap between adjacent tiles).
   - Step 3: Upscale each tile crop as a structural guide and run an image-to-image refinement pass at native max resolution per tile, preserving exact layout while synthesizing crisp pen-and-ink outlines, legible miniature faces, authentic wildlife detail, and architectural stonework.
   - Step 4: Stitch all refined tiles onto the high-resolution master canvas (`tools/image_ops.ps1 -Action stitch-tiles`) using smooth linear alpha feathering across the overlap zones.
   - Step 5: Inspect 100% actual-print-size crops (faces, wildlife, architecture, seam boundaries) side-by-side against simple bicubic upscaling to verify genuine detail gain and absence of seams or character drift.
