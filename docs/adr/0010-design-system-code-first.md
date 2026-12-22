---
status: accepted
date: 2026-12-21
deciders: maintainer
---
# 0010. The design system lives in code; Figma mirrors it

## Context and problem statement

SmartTube's look (colours, spacing, radii, type, icons, buttons) is partly tokenised in
`SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/` and partly hard-coded in views. A December 2026
count found, outside `DesignSystem/`: 70 raw colours, 55 literal corner radii, 137 literal
opacities, 55 literal font sizes and 27 SF Symbol strings, most of them in the player. Token-like
enums also live outside the design system (`AppSymbol` in `ViewHelpers.swift`, `PlayerDMetrics`,
`TOSDMetrics`). The maintainer wants one consistent visual language and a way to edit it
visually (Figma) without the two drifting apart.

A design system needs exactly one source of truth. Large teams often make Figma the source and
export tokens to code. This project is built mostly by one maintainer with AI agents that edit
code, and every visual change already ships through a reviewed pull request.

## Decision

Code is the source of truth. Tokens and components are Swift in `DesignSystem/`, organised in
three layers: primitives (raw palette values), semantic tokens (what a value is for) and
component tokens (one component's parts). Views use only semantic and component tokens.

Figma is a generated mirror. Variables, styles and components are produced from the Swift tokens
and linked back with Code Connect. Edits made in Figma are a proposal: an agent reads them
through the Figma MCP server and turns them into a pull request that changes the Swift tokens.
The mirror is then regenerated from code.

Lint rules, contrast tests and a component gallery guard the system.

## Consequences

- Good: one place to change a colour or radius, reviewed like any other code, with tests.
- Good: agents and the maintainer edit the same artefact; nothing is exported by hand.
- Good: Figma stays useful for visual exploration without becoming a second source of truth.
- Bad: designers cannot ship a change from Figma alone; every change goes through a PR.
- Bad: the Figma mirror can lag behind code until it is regenerated.

## Alternatives considered

- Figma as the source, tokens exported to Swift (Tokens Studio or Style Dictionary): standard for
  teams with dedicated designers, but adds an export pipeline and a second review surface for a
  one-maintainer project.
- No Figma at all: simplest, but leaves no free-form visual editing, which the maintainer asked
  for.
