# BoltzGen Capabilities and Limits

Running log of what special design systems BoltzGen **can** and **cannot** do, established by reading the code (not just docs). Complements `issues_and_fixes.md` (which records bugs and patches) — this file records capability boundaries.

Each entry states the verdict, the per-stage evidence with `file:line` citations, and (if unsupported) what a workaround would require.

## Summary

| System | Verdict | Blocking stage |
|--------|---------|----------------|
| Homo-oligomer (symmetric self-assembly) | ❌ Not native | Inverse folding (no sequence tying) |

---

## Homo-oligomer design

**Verdict: NOT supported natively.** The data/feature layer is homomer-aware and the design step may produce an approximately symmetric backbone, but the sequence-design stage assigns each chain an independent sequence — so you cannot obtain N identical chains (a synthesizable homo-oligomer).

**Analyzed:** 2026-07-10 (design step focus)

### Stage 1 — Spec / featurization: ✅ can express N identical designed chains

- `id: [A, B]` (list) creates one chain per id, all pointing to the **same `parsed_chain` object** (`schema.py:952-953`). The random length is drawn once in `parse_polymer` (`schema.py:535`, `num = np.random.randint(start, end+1)`), so id-list copies share identical length and `design_mask`.
- `Structure.concatenate` assigns entity identity by comparing seqres strings (`data.py:428-431`): equal seqres → same `entity_id`, incremented `sym_id`. All-UNK designed chains of equal length compare equal, so they are featurized as symmetric copies of one entity (same signal a co-folding model uses for homomers).
- **Pitfall:** two *separate* protein entities each written `sequence: 80..140` draw lengths independently → different seqres → different `entity_id` → treated as unrelated chains. To guarantee identical copies you must use an **id-list** (or a fixed length).

### Stage 2 — Design (diffusion): ⚠️ joint co-fold, no hard symmetry

- The full complex is denoised jointly from Gaussian noise; there is no C_n symmetry operator. The `symmetry` references in `boltz.py` (`minimum_lddt_symmetry_dist`, confidence `symmetry_correction`) are **atom-permutation symmetry for lDDT/confidence scoring only**, not symmetric generation.
- The model does receive `entity_id`/`sym_id` relative encodings, so it *can* build a plausible multi-chain assembly and may lean toward symmetry as a soft prior — but symmetry is not enforced and would need an empirical run to confirm.

### Stage 3 — Inverse folding: ❌ decisive blocker, sequences are NOT tied across copies

- `InverseFoldingDecoder.sample()` (`inverse_fold.py:537-634`) decodes designed residues in a **random order**, each position sampled **independently** via `torch.multinomial` from its kNN structural neighborhood (`inverse_fold.py:605`).
- There is **no constraint** linking "chain A position i" to "chain B position i", and no logits aggregation across symmetric positions — nothing in the predict pipeline ties or shares sequences.
- Consequence: even a perfectly symmetric backbone receives **different sequences per copy** → a pseudo-symmetric hetero-oligomer, not a homo-oligomer.

### Stage 4 — Docs / examples: no oligomer or symmetry support

README and `example/` contain no oligomer/homodimer/self-assembly case. `id`-lists are documented only for **copying ligands** (`design_spec.md:67`); no designed protein uses an id-list. BoltzGen is fundamentally a **binder-design** tool (design a binder against a fixed / co-folded target).

### Workarounds to reach a homo-oligomer

1. **External design→tie→refold loop:** use an id-list so design produces a (roughly symmetric) N-chain backbone → in inverse folding mark only **one** copy as designed and the rest as fixed → decode that chain → copy its sequence onto the other copies → use the folding step to check the symmetric assembly holds. Post-processing on top of the tool, not native.
2. **Modify the decoder:** change `sample()` to aggregate/share logits across same-`entity_id` positions so symmetric positions are decoded as tied. Requires a code change.
