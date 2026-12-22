---
status: Complete
priority: High
milestone: Project setup
depends_on: [T-076]
owner:
question:
reviewer:
---

## Outcome

Show where mrknlib should look for reusable Jai capabilities across the Windows parity target and what the published first-party evidence establishes.

## Scope

Audit the pinned inventory and supporting contracts, record sources and limits, and update the product specification. The user has no beta access. Use public official Jai material. Jacket is a temporary bridge until the public release. Leave implementation, release assignments and game development alone.

## Acceptance checks

- [x] Look for a public Thekla specification or distribution. Distinguish official declarations, demonstrations and unanswered questions. Do not infer a Jai API, speedup or missing feature from Jacket.
- [x] Reconcile every reference function and supporting group against the audit, including explicit gaps. Preserve existing coverage and ownership.
- [x] State the reuse decision, temporary compiler boundary and transition checks in the specification. Document a repeatable comparison and a failure it catches.
- [x] Check the links, task board and inventory on a clean copy. Record independent review, corrections and limits.

## Context

[Product specification](../Plans/Specification.md) · [Existing parity tracker](../Plans/Parity.md)

## Human input

The user confirmed that only public sources are available and requested an online search for the official specification. Use The Way to Jai as a secondary guide.

## Checkpoint

## Progress and verification

The starting board accepted 82 notes. All 15 workspace tests passed.

### Public evidence

The public search and the independent `official_sources` search found historical examples. Neither located a current public first-party specification with complete module declarations. The [source register](../Plans/Parity/Jai-sources.md) separates the 2015 demonstration and the 2018 Thekla article from the user-suggested guide. We checked the archive hashes, the article examples and all 11 cited guide files against revision `7cb2ea307ddb8594c84770c328462090093c5d43`.

### Inventory and checks

- The [audit](../Plans/Parity/Jai.md) covers 765 functions in 158 ranges. Compare 187 directly, investigate adapting 195 and keep ownership of 383 in mrknlib. These decisions assign no official compatibility credit. The previous 112 Jacket examples and effort estimate do not transfer.
- Ran the [published recount](../Plans/Parity/Audit.md). A second pass expanded the endpoints and checked every function exactly once. The audit rejected an omitted range, overlap, swapped entries, changed totals and a fabricated Confirmed label. All earlier function and support table rows matched `7e1a8c5` byte for byte.
- Rendered the Markdown and checked every comparison range. Checked links, the 26 Release 2 dependencies and four review steps on a disposable archive. Earlier tasks kept their status and scope. The board accepted 83 notes and all 15 workspace tests passed. Local evidence is under `verification/runs/T-085`.
- The public research and specification update are complete. Official compiler behavior, timing, actual reuse and compatibility remain unverified. No library or game changes.

### Independent review

`jai_evidence_review` passed the source and policy review at `6c378cae8ae51168c8c62f64d8a93b87a7ff8880`. The reviewer independently confirmed the archive digests, Thekla article, five vector examples and current extension imports.

`jai_inventory_review` found that Windows PowerShell 5.1 corrupted the range separator in the Python snippet. The original failed on CloseWindow. The corrected snippet transmits an ASCII escape. Both Windows PowerShell 5.1 and PowerShell 7.7 passed the full inventory and rejected an overlapping range. `jai_inventory_review` passed the combined revision `02250b4181feaf0e529388039f4efa535010d491` against `7e1a8c5`. Fresh reviewer `jai_portability` independently reproduced both the old failure and the positive and negative checks on the corrected revision. PASS for planning. No open planning findings.
