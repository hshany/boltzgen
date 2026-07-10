# BoltzGen Issues and Fixes

## Issue 1: PyTorch 2.6 checkpoint loading failure

**Date:** 2026-04-13
**Symptom:** Design step crashes with `_pickle.UnpicklingError: Weights only load failed` when loading model checkpoints.
**Root cause:** PyTorch 2.6 changed `torch.load` default to `weights_only=True`, which rejects boltzgen checkpoints using pickle protocol 5.
**Fix:** Added `weights_only=False` to `Boltz.load_from_checkpoint()` in `src/boltzgen/task/predict/predict.py:136`.
**Commit:** e37919f

## Issue 2: Leaving atoms cause design_mask / token count mismatch

**Date:** 2026-04-13
**Symptom:** Inverse folding crashes with `IndexError: boolean index did not match indexed array along axis 0; size of axis is 183 but size of corresponding boolean axis is 185` at `data_from_generated.py:379`.
**Root cause:** The design step writes NPZ metadata with token counts that include leaving atoms (e.g. BR1, BR2 from 8VY linker). But the output CIF omits those atoms (`is_present=False`). When inverse folding re-parses the CIF, it gets fewer tokens than the stored `design_mask`. The mismatch equals the number of leaving atoms (2 in the xylene staple case).
**Fix:** Filter `design_mask`, `ss_type`, and `binding_type` arrays by `token_resolved_mask` (already present in NPZ, has `False` at leaving atom positions) before using them against the re-parsed structure. Applied in `src/boltzgen/task/predict/data_from_generated.py:312-316`.
**Commit:** 9b291a1
**Affects:** Any design spec that uses `leaving_atoms` (xylene staples, exotic cyclization, etc.)

## Open question 1: `aa_constraint_mask` not filtered by `token_resolved_mask` after upstream merge

**Date:** 2026-07-10
**Context:** Merged 78 upstream commits (HannesStark/boltzgen `a3149cf`) into the local branch (merge commit `3d96a51` on branch `merge-upstream`). Upstream added a new inverse-folding feature — per-residue amino-acid constraints via `aa_constraint_mask` (NPZ key, shape `(N, 20)`) — in `data_from_generated.py` (upstream commit `6d73b21`).
**Concern:** Our leaving-atoms fix (Issue 2) filters `design_mask`, `ss_type`, and `binding_type` by `token_resolved_mask` so their length matches the re-parsed CIF (which drops leaving atoms). Upstream's `aa_constraint_mask` is read from the same NPZ but is **NOT** filtered by `token_resolved_mask`. If a design uses `leaving_atoms` **and** `aa_constraint_mask` at the same time, `aa_constraint_mask` (length `N`) would be misaligned with the resolved tokens (length `N_resolved`) — likely the same class of `IndexError`/shape mismatch as Issue 2, or worse, silent misindexing.
**Status:** UNRESOLVED — needs domain judgment on whether these two features are ever used together. If they can be, add `aa_constraint_mask = aa_constraint_mask[resolved]` alongside the existing `token_resolved_mask` filtering in `data_from_generated.py` (~line 316–354).
**Not yet changed:** upstream behavior left as-is; only flagged here.
