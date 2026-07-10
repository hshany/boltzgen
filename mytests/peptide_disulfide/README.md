# Peptide Design: Disulfide-Stapled Peptide Against TL1A

## Goal

Design a linear peptide binder against TL1A (tumor necrosis factor ligand 1A), closed by a disulfide bond between terminal cysteines.

## Design

### Target
- **Protein**: TL1A monomer, chain A from an AF3 prediction (`target.cif`)
- **Binding site residues**: 26 (ALA), 48 (PHE), 90 (VAL), 137 (MET), 139 (ASN)

### Binder
- **Peptide** (chain B): `C12C` — Cys at positions 1 and 14, with 12 designed residues in between

### Crosslinking Chemistry

Simple disulfide bond between Cys1-SG and Cys14-SG. No linker molecule needed.

### Comparison to Xylene Staple

This is a control experiment mirroring `peptide_xylene_staple` but replacing the m-xylylene linker (8VY) with a direct disulfide bond. Key differences:
- No ligand entity
- No leaving atoms
- Single bond constraint (SG-SG) instead of two bonds through a linker
- Shorter crosslink distance (~2 A for S-S vs ~7 A through xylene)

## Files

- `design.yaml` — design specification
- `target.cif` — target structure (same as peptide_xylene_staple)

## Usage

### Validate
```bash
boltzgen check mytests/peptide_disulfide/design.yaml
```

### Run (small test)
```bash
boltzgen run design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 100 \
  --budget 10
```

### Run (production)
```bash
boltzgen run design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 10000 \
  --budget 30
```
