# DEC-003: Cherry Milk visual identity

Status: accepted, December 2026.

## Decision

Pinus has one visual identity, Cherry Milk, with a light and a dark theme. Its tokens live in
`apps/mobile/lib/app/cherry_milk.dart`, and rendered screens are in
[docs/design/cherry-milk](../design/cherry-milk). The app has two destinations, Map and Space,
with composition available from both.

## What this replaces

- The Path, Orbit, and Bloom World Styles, including choosing a style for a Space.
- The Living Canvas rule that Map must be the primary canvas.
- The dark amber palette in `docs/design/design_handoff_pinus_shared_world`.

These documents remain for history. Where they conflict with this decision, this decision applies:

- `docs/design/ui-direction.md`
- `docs/design/ui-generation-rules.md`
- `docs/design/ai-ui-generation-checklist.md`
- `docs/design/screen-generation-checklists.md`
- `openspec/specs/mobile-ui-generation-rules/spec.md`
- World Style passages in `docs/product/product-proposal.md` and `docs/product/roadmap.md`

Their guidance on accessibility, privacy, and avoiding romantic or social-network conventions
still applies.
