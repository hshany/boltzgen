# Custom Ligands in BoltzGen

## Two Ways to Specify Ligands

### 1. CCD Code (bundled molecules only)

```yaml
- ligand:
    id: Q
    ccd: WHL
```

Looks up a pre-built RDKit `Mol` object from the moldir (a directory or zip of `.pkl` files). Limited to molecules bundled in the default moldir downloaded from HuggingFace.

### 2. SMILES String (arbitrary molecules)

```yaml
- ligand:
    id: B
    smiles: 'N[C@@H](Cc1ccc(O)cc1)C(=O)O'
```

RDKit parses the SMILES, adds hydrogens, generates a 3D conformer via ETKDG. Fully independent of moldir.

---

## Bonding Custom Ligands to Designed Peptides

Bond constraints reference atoms by `[chain_id, residue_index, atom_name]`:

```yaml
constraints:
  - bond:
      atom1: [G, 4, SG]    # Cys sulfur on peptide chain G
      atom2: [Q, 1, CK]    # Named atom on ligand chain Q
```

This works regardless of whether the ligand came from CCD or SMILES. The constraint system resolves atom names via an internal `atom_idx_map`. The challenge with SMILES is **knowing the auto-generated atom names**.

---

## SMILES Atom Naming Scheme

For SMILES ligands, atom names are assigned automatically (`schema.py` lines 820-823):

```python
element_counts = defaultdict(int)
for atom in mol.GetAtoms():
    symbol = atom.GetSymbol()       # "C", "N", "S", ...
    element_counts[symbol] += 1
    atom_name = f"{symbol}{element_counts[symbol]}"  # "C1", "C2", "N1", ...
```

Names are assigned in RDKit's atom iteration order, which generally follows the SMILES string left-to-right. Atom names must be <= 4 characters.

### Finding atom names for your SMILES

Use this script to inspect the naming before writing your YAML:

```python
from rdkit.Chem import AllChem
from collections import defaultdict

smiles = "your_smiles_here"
mol = AllChem.MolFromSmiles(smiles)
mol = AllChem.AddHs(mol)

counts = defaultdict(int)
for atom in mol.GetAtoms():
    sym = atom.GetSymbol()
    counts[sym] += 1
    name = f"{sym}{counts[sym]}"
    print(f"idx={atom.GetIdx():3d}  element={sym:2s}  name={name}")
```

Then use the printed names in your bond constraints:

```yaml
entities:
  - protein:
      id: G
      sequence: 3..7C6C3..7
  - ligand:
      id: F
      smiles: 'your_smiles_here'

constraints:
  - bond:
      atom1: [G, 4, SG]
      atom2: [F, 1, C7]     # use the name from the script output
```

**Caveat**: The naming depends on RDKit's internal atom ordering. If you modify the SMILES string (even equivalently), the atom order and names may change. Always re-check after editing.

---

## Creating a Custom CCD Entry

For molecules you'll reuse across many designs, or when you need well-defined atom names (matching an existing CCD convention), you can create a custom `.pkl` file for the moldir.

### Steps

1. **Create the RDKit Mol with explicit atom names**:

```python
import pickle
from rdkit.Chem import AllChem

mol = AllChem.MolFromSmiles("your_smiles_here")
mol = AllChem.AddHs(mol)

# Assign custom atom names (match CCD conventions if desired)
atom_names = ["C1", "C2", "CK", "CH", "N1", "O1", ...]  # your naming
for atom, name in zip(mol.GetAtoms(), atom_names):
    atom.SetProp("name", name)

# Generate 3D coordinates
AllChem.EmbedMolecule(mol, AllChem.ETKDGv3())
AllChem.MMFFOptimizeMolecule(mol)

# Save
with open("MYL.pkl", "wb") as f:
    pickle.dump(mol, f)
```

2. **Set up a custom moldir**:

```bash
# Option A: Unzip the bundled moldir and add your file
# (find the cached mols.zip location, or download it)
boltzgen download moldir
# The zip is cached at ~/.cache/huggingface/...
# Unzip it to a directory
mkdir my_moldir
cd my_moldir
unzip /path/to/cached/mols.zip
cp /path/to/MYL.pkl .

# Option B: If you only need standard amino acids + your ligand,
# copy the needed .pkl files from the zip
```

3. **Use in your YAML**:

```yaml
entities:
  - ligand:
      id: Q
      ccd: MYL    # matches the filename MYL.pkl
```

4. **Point boltzgen to your moldir**:

```bash
boltzgen run spec.yaml --moldir /path/to/my_moldir ...
```

### What goes in the `.pkl`

The moldir `.pkl` files contain RDKit `Mol` objects (`rdkit.Chem.Mol`). The code loads them with `pickle.load()` and uses:
- Atom names (via `atom.GetProp("name")`)
- Bond information (from `mol.GetBonds()`)
- Element types (from `atom.GetSymbol()`)
- 3D coordinates (from conformer, used as reference positions)

---

## Which Approach to Use

| Scenario | Recommendation |
|----------|---------------|
| Quick test with a new molecule | SMILES + inspect atom names with script |
| Molecule with complex bonding topology | Custom CCD `.pkl` with explicit atom names |
| Reusing the same ligand across many designs | Custom CCD `.pkl` in a shared moldir |
| Standard staple (WHL, ATP, etc.) | Bundled CCD code |
| Molecule already in PDB CCD | Check if it's in the bundled moldir first |
