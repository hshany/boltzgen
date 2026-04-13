# BoltzGen Design Specification (YAML)

The design spec YAML describes **what** to design. It is the primary user input, separate from pipeline configuration.

All residue indices are **1-based** and use the canonical mmCIF `label_seq_id` (not the author `auth_seq_id`). File paths inside the YAML are relative to the YAML file's directory.

After writing a spec, validate it with `boltzgen check spec.yaml` and visualize the output CIF.

---

## Top-Level Structure

```yaml
entities:
  - protein: ...
  - ligand: ...
  - file: ...

constraints:
  - bond: ...
  - total_len: ...

leaving_atoms:
  - atom: ...
```

---

## Entities

### Protein

Defines a designed or fixed protein/peptide chain.

```yaml
- protein:
    id: B                        # unique chain ID
    sequence: 12..20             # see sequence notation below
    cyclic: true                 # optional, head-to-tail cyclization
    binding_types: uuuBBBuuu     # optional, see binding types below
    secondary_structure:         # optional, on designed residues only
      helix: 2..5
      sheet: 8..12
      loop: 1
```

**Sequence notation:**
- `18` — design exactly 18 residues
- `12..20` — design a random number between 12 and 20 (inclusive)
- `AAVTTT` — fixed amino acid sequence (not designed)
- `3..5C6C3` — 3-5 designed residues, then fixed Cys, then 6 designed, then fixed Cys, then 3 designed
- A fully literal sequence (e.g. `GGGILPWKWPWWPWRRGGG`) makes a **non-designed** chain

### Ligand

Defines a small molecule, specified by CCD code or SMILES.

```yaml
# By CCD code
- ligand:
    id: F
    ccd: WHL
    binding_types: B             # optional

# By SMILES
- ligand:
    id: [E, F]                   # list of IDs creates copies
    smiles: 'N[C@@H](Cc1ccc(O)cc1)C(=O)O'
```

### File

Imports chains from an existing PDB/mmCIF structure file.

```yaml
- file:
    path: target.cif
    use_assembly: true           # optional, load biological assembly

    include:                     # which chains/residues to use
      - chain: {id: A}
      - chain: {id: B, res_index: 24..}

    include: "all"               # alternative: include everything

    exclude:                     # remove specific regions from included chains
      - chain: {id: A, res_index: ..5}

    include_proximity:           # include residues near a reference region
      - chain: {id: A, res_index: 26..31, radius: 28}

    binding_types:               # binding site specification
      - chain: {id: A, binding: 5..7,13}
      - chain: {id: B, not_binding: "all"}

    structure_groups: "all"      # shorthand: all residues visible
    structure_groups:            # or explicit per-residue visibility
      - group: {visibility: 1, id: A}
      - group: {visibility: 0, id: A, res_index: 494..}
      - group: {visibility: 2, id: B}

    design:                      # redesign specific target residues
      - chain: {id: A, res_index: 14..19}

    secondary_structure:         # constrain SS on designed target residues
      - chain: {id: A, helix: 15..17, sheet: 19, loop: 14}

    design_insertions:           # insert new designed residues into target
      - insertion:
          id: A
          res_index: 20          # insert after this residue
          num_residues: 2..9
          secondary_structure: HELIX   # UNSPECIFIED, LOOP, HELIX, or SHEET

    fuse: A                      # fuse subsequent protein entity onto chain A

    reset_res_index:             # reset residue numbering
      - chain: {id: A}
```

---

## Constraints

### Bond

Creates a covalent bond between two atoms. Residue indices use the **minimum-length** numbering (as if all variable ranges took their minimum value).

```yaml
constraints:
  - bond:
      atom1: [chain_id, residue_index, atom_name]
      atom2: [chain_id, residue_index, atom_name]
```

### Total Length

Constrains the total number of residues across all designed polymeric chains.

```yaml
constraints:
  - total_len:
      min: 10
      max: 20
```

---

## Leaving Atoms

Used for exotic cyclization — removes an atom after a bond is formed (e.g. the extra oxygen when using a glutamate side chain for backbone cyclization).

```yaml
leaving_atoms:
  - atom: [chain_id, residue_index, atom_name]
```

---

## Binding Types

Control which residues the designed binder should interact with.

**On protein entities** — as a string:
```yaml
binding_types: uuuuBBBuNNNuBuu
```
- `B` = binding, `N` = non-binding, `u` = unspecified (default)

**On protein entities** — as ranges:
```yaml
binding_types:
  binding: 5..7,13
  not_binding: 9..11
```

**On file entities** — per-chain:
```yaml
binding_types:
  - chain: {id: A, binding: 5..7,13}
  - chain: {id: B, not_binding: "all"}
```

---

## Structure Groups (Visibility)

Controls how much structural information the model has about target regions:

| Visibility | Meaning |
|-----------|---------|
| `1` | Structure is known and fixed (default) |
| `2` | Structure is known but position is flexible relative to group 1 |
| `0` | Structure is unknown (disordered / unresolved) |

Groups are applied in order — later entries override earlier ones for the same residues. Useful for marking disordered tails or flexible domains.

---

## Residue Index Notation

Used in `res_index`, `binding`, `not_binding`, `helix`, `sheet`, `loop`:

| Syntax | Meaning |
|--------|---------|
| `5` | Residue 5 only |
| `5..10` | Residues 5 through 10 inclusive |
| `..5` | Residues 1 through 5 |
| `20..` | Residue 20 to end of chain |
| `5..7,13` | Residues 5-7 and 13 |
| `1,3..11` | Residue 1 and 3 through 11 |
| `"all"` | All residues |

---

## Common Peptide Design Patterns

### Linear peptide with binding site
```yaml
entities:
  - protein: {id: G, sequence: 12..20}
  - file:
      path: target.cif
      include: [{chain: {id: A}}]
      binding_types: [{chain: {id: A, binding: 343,344,251}}]
      structure_groups: "all"
```

### Cyclic peptide
```yaml
entities:
  - protein: {id: C, sequence: 8..18, cyclic: true}
  - file: {path: target.cif, include: [{chain: {id: A}}]}
```

### Disulfide-stapled peptide
```yaml
entities:
  - protein: {id: B, sequence: 1..5C6C1..5}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [B, 2, SG], atom2: [B, 9, SG]}
```

### Double disulfide
```yaml
entities:
  - protein: {id: B, sequence: 1..3CC4C1..3C1..3}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [B, 2, SG], atom2: [B, 10, SG]}
  - bond: {atom1: [B, 3, SG], atom2: [B, 8, SG]}
```

### Helicon (WHL-stapled peptide)
A peptide crosslinked to a WHL ligand through two cysteines:
```yaml
entities:
  - protein: {id: G, sequence: 3..7C6C3..7}
  - ligand: {id: F, ccd: WHL}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [G, 4, SG], atom2: [F, 1, CK]}
  - bond: {atom1: [G, 11, SG], atom2: [F, 1, CH]}
```

### Cyclotide (cyclic + 3 disulfides)
```yaml
entities:
  - protein: {id: B, sequence: 3C8C6C5C3C1C2, cyclic: true}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [B, 4, SG], atom2: [B, 26, SG]}
  - bond: {atom1: [B, 13, SG], atom2: [B, 30, SG]}
  - bond: {atom1: [B, 20, SG], atom2: [B, 32, SG]}
```

### Exotic cyclization (e.g. glutamate side chain)
```yaml
entities:
  - protein: {id: C, sequence: 8..11E1..4}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [C, 1, N], atom2: [C, 9, CD]}
leaving_atoms:
  - atom: [C, 9, OE2]
```

### Beta-hairpin with secondary structure conditioning
```yaml
entities:
  - protein:
      id: B
      sequence: 1C11..16C1
      secondary_structure: {sheet: 1,3..11}
  - file: {path: target.cif, ...}
constraints:
  - bond: {atom1: [B, 2, SG], atom2: [B, 14, SG]}
```

### Peptide against disordered target region
Mark the disordered region as visibility 0 and set it as binding site:
```yaml
entities:
  - protein: {id: B, sequence: 12..20}
  - file:
      path: target.cif
      include: [{chain: {id: A}}]
      structure_groups:
        - group: {visibility: 1, id: A}
        - group: {visibility: 0, id: A, res_index: 494..}
      binding_types: [{chain: {id: A, binding: 494..507}}]
```

### Design a protein binder against a fixed peptide
Roles reversed — the designed entity is large, the target is a short fixed sequence:
```yaml
entities:
  - protein: {id: A, sequence: 120..140}
  - protein: {id: B, sequence: GGGILPWKWPWWPWRRGGG}
```

### Partially flexible target
Some target residues have unknown positions (e.g. a flexible loop):
```yaml
entities:
  - protein: {id: C, sequence: 8..18}
  - file:
      path: target.cif
      include: [{chain: {id: A}}]
      structure_groups:
        - group: {id: A, visibility: 1}
        - group: {id: A, visibility: 0, res_index: 32..42}
```

### Full biological assembly as target
```yaml
entities:
  - protein: {id: C, sequence: 8..18}
  - file:
      path: target.cif
      use_assembly: true
      include:
        - chain: {id: A1}
        - chain: {id: B1}
        - chain: {id: A2}
        - chain: {id: B2}
```

### Target with proximity-based cropping
Include only residues near the binding site to reduce system size:
```yaml
entities:
  - protein: {id: B, sequence: 1C11..16C1}
  - file:
      path: target.cif
      include: [{chain: {id: A, res_index: 24..}}]
      binding_types: [{chain: {id: A, binding: 26..31,381,408}}]
      include_proximity:
        - chain: {id: A, res_index: 26..31,381,408, radius: 28}
```
