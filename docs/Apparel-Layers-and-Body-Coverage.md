# Apparel Layers and Body Coverage

This document defines the shared design rules for apparel layer selection, body-part coverage, and body rendering suppression in RimWorld 1.7 mods.

It records confirmed project requirements separately from implementation details that must be checked against the target mod's actual XML Defs and C# code. It is a design reference, not a claim that every setting is already implemented by the base template.

## 1. Apparel layer rules

### 1.1 Hat-type apparel

- Hat-type apparel uses the `Overhead` apparel layer.
- Hat-type apparel is treated as covering `FullHead`.
- Its draw priority must be higher than other hat-type apparel so that it is rendered at the top of the hat group.
- The priority rule is relative. Do not invent or hard-code a numeric value without checking the target mod's existing draw-order scale and collision behavior.

### 1.2 Body clothing

- Body clothing is configured to cover the whole body, rather than only the torso by default.
- The apparel layer and body-part coverage are separate concepts: selecting a wear layer does not, by itself, define which body parts are covered.
- Select the appropriate RimWorld body-part groups for the target race and apparel Def. Do not assume that one universal list of body-part groups exists for every race.

### 1.3 Existing and manually added layers

- Preserve the IDs of existing apparel layers.
- Do not rename an existing layer ID merely to change its display or draw priority.
- A manually added apparel layer must expose a separately configurable visibility/draw priority.
- Changing the priority of a manually added layer must not rewrite or replace the layer's ID.
- When priorities collide, resolve ordering deterministically and document the tie-break rule in the implementing mod.

## 2. Body coverage

Body coverage determines which body parts an apparel item is considered to cover. It is independent from the apparel wear layer.

- Hat-type apparel uses the `FullHead` coverage designation.
- Body clothing is intended to cover the whole body.
- Coverage must be expressed using the target pawn race's actual body-part groups and the RimWorld 1.7 apparel Def schema.
- Do not substitute a graphic-layer setting for body-part coverage. A garment may render on a particular layer while covering a different set of body parts.

When implementing coverage for a custom race, inspect that race's body definition and available body-part groups first. Avoid adding nonexistent groups or assuming that all races share the same anatomy.

## 3. Hiding the pawn body graphic

Body-graphic suppression is a rendering behavior, not a change to the apparel's body-part coverage.

The configuration must distinguish these decisions:

1. Whether the pawn's body graphic is hidden while the relevant apparel is worn.
2. Whether body hiding is restricted to apparel that explicitly opts in, or is applied to all apparel.

The all-apparel scope must be an explicit option. Do not silently make body hiding global when the option is disabled.

The implementation must preserve the distinction between:
- apparel coverage data;
- the apparel's wear layer and draw priority; and
- the decision to suppress the pawn's underlying body graphic.

If several apparel items are worn at once, determine the effective body-hiding result consistently. Removing one item must not leave the body hidden when no remaining item or global option requires it.

## 4. Configuration and implementation boundaries

The following rules apply when translating this design into XML and C#:

- Use RimWorld 1.7 definitions and APIs only.
- Confirm the actual field names and value types in the target mod's Defs and the RimWorld 1.7 reference source before writing XML or C#.
- Keep wear-layer selection, draw priority, body-part coverage, and body-graphic suppression as separate settings or concepts.
- Do not encode a user-adjustable priority as a hard-coded special case.
- Do not rename existing layer IDs to implement priority changes.
- Keep the all-apparel body-hiding scope independently configurable.

## 5. Confirmed design decisions

| Area | Confirmed rule |
|---|---|
| Hat wear layer | `Overhead` |
| Hat body coverage | `FullHead` |
| Hat draw priority | Highest within the hat group |
| Body clothing coverage | Whole body |
| Body graphic hiding scope | Provide an option to apply hiding to all apparel |
| Manually added layer priority | Configurable independently |
| Existing layer IDs | Preserve; priority changes must not rename IDs |

## 6. Values that must be verified per implementation

The following are deliberately not assigned universal numeric or XML values in this document:

- Numeric draw-order values and spacing between priorities.
- Exact body-part-group lists for each race.
- The XML field or C# setting used by a particular mod to enable body-graphic suppression.
- The default state of the body-hiding options.

These values depend on the target mod's existing implementation and the RimWorld 1.7 Def schema. Verify them in the actual repository before implementation; do not infer them from this design document.
