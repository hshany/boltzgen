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
