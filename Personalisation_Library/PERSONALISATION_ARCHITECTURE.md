# Personalisation Architecture — Deterministic Compositing System

## Core Commercial Requirement
A customer on the Dancing Robin Books Shopify store selects their child's name and appearance and receives an instant preview and a print-ready personalised PDF **with zero generative AI calls at order time**.

## Layer Stack Per Spread
| Layer | File Pattern | Purpose |
|---|---|---|
| 1. Clean Master Background | `clean_master.png` | Complete permanent spread (architecture, scenery, crowd, wildlife, recurring cast) with **no personalised protagonist** and **no empty gap or silhouette** |
| 2. Grounding Shadow | `protagonist_shadow.png` (or baked into variant alpha) | Soft directional contact shadow anchoring the child's feet to the exact ground plane |
| 3. Interchangeable Protagonist Variant | `variants/variant_<id>.png` | Transparent-background RGBA asset (exact canvas dimensions or anchored bounding box) matching spread perspective, lighting, line weight, and scene-specific pose |
| 4. Foreground Occlusion Mask | `foreground_mask.png` | Optional permanent foreground elements (grass blades, fence rail, picnic basket edge, crowd shoulder) that naturally overlap the protagonist's lower edge without hiding identifying features |
| 5. Personalisation Metadata | `personalisation_config.json` | Exact anchor coordinates, bounding box, scale, safe-zone checks, and variant manifest |

## Deterministic Compositing & Verification Contract
1. Every variant is composited onto `clean_master.png` strictly within `protagonist_bbox` (`[x, y, width, height]`).
2. **Programmatic Pixel-Identity Guarantee:** Every single pixel `(px, py)` outside `protagonist_bbox` MUST have **0 RGB difference** between `clean_master.png` and every composited variant (`composited_<variant_id>.png`).
3. **Visual Seamlessness:** Inside `protagonist_bbox`, the child matches the exact pen-and-ink line weight, watercolour paper grain, ambient lighting, scale (3–6% of spread height), and ground contact shadow of the surrounding crowd.
4. **Binding & Trim Safety:** `protagonist_bbox` must never intersect the central gutter (`48%–52%` of width) or outer trim/bleed zone (`<3%` or `>97%`).
