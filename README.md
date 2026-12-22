# Dancing Robin Books — *Where's [Child's Name]? The Great British Adventure*

A premium, commercially viable personalised search-and-find children's book project for **Dancing Robin Books**, featuring hand-drawn pen-and-ink & watercolour British storybook illustrations and a deterministic, zero-AI-at-order-time Shopify personalisation pipeline.

## Quick Start — Interactive Customiser
Open `Personalisation_Library/shopify_preview_prototype.html` in any browser (or `index.html` if hosted on GitHub Pages) to test:
- Live child's name & dedication personalisation on the hardback cover
- Instant 5-variant character swapping on **Spread 06: The White Cliffs of Dover** (programmatically verified **0 changed background pixels** outside the character zone)
- Multi-spread preview across **Dover**, **Stonehenge**, and **Welsh Castle**

## Project Structure
- `Style_Guide/` — Visual identity, technique rules, and binding safety specs
- `Character_Bible/` — Recurring cast bible (Sidney, Ruby, Biscuit, Hazel, The Three Quackers, Barnaby Bear, Professor Puddle)
- `Personalisation_Library/` — Deterministic compositing architecture, appearance matrix, and Shopify customiser prototype
- `Spread_06_Dover/` — Clean master, 5 interchangeable child variants, transparent RGBA assets, `personalisation_config.json`, and 6-panel verification grid
- `Spread_07_Stonehenge/` — Clean master (100% recurring cast complete)
- `Spread_08_Welsh_Castle/` — Clean master
- `Print_Masters/` — High-resolution tiled detail synthesis workflow and bicubic vs. tiled comparison sheets
- `Answer_Keys/` — Verified Levels 1–3 answer keys for completed spreads
- `QA_Reports/` — Master QA checklist
- `tools/` — Deterministic compositing, pixel-diff verification, and local preview server scripts
