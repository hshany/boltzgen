# Peptide Design: Xylene-Stapled Peptide Against TL1A

## Goal

Design a linear peptide binder against TL1A (tumor necrosis factor ligand 1A), crosslinked by a m-xylylene staple via two cysteine thioether bonds.

## Design

### Target
- **Protein**: TL1A monomer, chain A from an AF3 prediction (`monomer_model.cif`)
- **Binding site residues**: 26 (ALA), 48 (PHE), 90 (VAL), 137 (MET), 139 (ASN)
- **Other chains in CIF**: Chain L (ligand) and chain P (15-mer peptide) are excluded via `include: [{chain: {id: A}}]`

### Binder
- **Peptide** (chain B): `C12C` — Cys at positions 1 and 14, with 12 designed residues in between
- **Linker** (chain L): CCD `8VY` — 1,3-bis(bromomethyl)benzene

### Crosslinking Chemistry

The m-xylylene linker (8VY) bridges the two terminal cysteines via thioether bonds:

```
Cys1-SG — CH2-benzene-CH2 — SG-Cys14
            (C1')      (C3')
```

In the CCD entry, 8VY has bromine leaving groups (BR1, BR2) on the CH2 carbons. These are removed via `leaving_atoms` to represent the reacted (bound) state.

**8VY atom names** (from the moldir pkl):
```
C1-C6     benzene ring carbons
C1'       CH2 on position 1 (bonds to Cys1 SG)
C3'       CH2 on position 3 (bonds to Cys14 SG)
BR1       bromine on C1' (leaving group)
BR2       bromine on C3' (leaving group)
```

### Why 8VY Instead of Custom Ligand

The actual intended linker is 1,3-bis(bromomethyl)**pyridine** (nitrogen in ring). 8VY (1,3-bis(bromomethyl)**benzene**) is used as a substitution because it is already in the PDB CCD and bundled in boltzgen's moldir. The two molecules have nearly identical geometry and bonding topology — the only difference is one ring CH vs N.

## Files

- `design.yaml` — design specification
- `target.cif` — target structure (TL1A monomer, copied from AF3 prediction)

## Usage

### Validate
```bash
boltzgen check mytests/peptide_xylene_staple/design.yaml
```

### Run (one-shot, small test)
```bash
boltzgen run design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 100 \
  --budget 10
```

### Run (one-shot, production)
```bash
boltzgen run design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 10000 \
  --budget 30
```

### Run (two-step: configure, inspect, then execute)

Use this when you want to inspect or edit the resolved pipeline configs before running.

**Step 1: Generate configs**
```bash
boltzgen configure design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 100 \
  --budget 10
```

This writes resolved YAML configs to `output/config/` and a step manifest to `output/steps.yaml`. No computation happens.

**Step 2: Inspect and edit**

Check what was generated:
```bash
ls output/config/
# design.yaml  inverse_folding.yaml  folding.yaml  analysis.yaml  filtering.yaml

cat output/steps.yaml
# shows the ordered list of steps and their config file paths
```

Edit any config file as needed. For example, to change diffusion sampling steps:
```bash
vi output/config/design.yaml
# edit sampling_steps, step_scale_schedule, noise_scale_schedule, etc.
```

Or to adjust filtering thresholds:
```bash
vi output/config/filtering.yaml
# edit budget, alpha, filter_cysteine, etc.
```

**Step 3: Execute**
```bash
boltzgen execute output
```

This reads `output/steps.yaml` and runs each step in order. To re-run only specific steps (e.g. after editing filtering config):
```bash
boltzgen execute output --steps filtering
```

## Protocol Notes

`peptide-anything` protocol applies these defaults:
- Avoids cysteines in inverse folding (won't introduce extra Cys in the 12 designed positions)
- Tighter refolding RMSD threshold (2 A)
- Higher diversity weight (`alpha=0.01`)
- No hydrophobic patch analysis
- Filters out designs with unintended cysteines
