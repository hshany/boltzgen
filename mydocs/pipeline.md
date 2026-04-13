# BoltzGen Pipeline

## Overview

BoltzGen runs a multi-step pipeline that generates protein binder designs, validates them structurally, and selects the best candidates. The pipeline is orchestrated by `src/boltzgen/cli/boltzgen.py`.

---

## Architecture: Configure-then-Execute

The pipeline has a two-phase design:

1. **`configure_command()`** -- Parses the design spec, builds a `BinderDesignPipeline` object, resolves all configs, and writes them to `output/config/<step>.yaml` plus a `steps.yaml` manifest. No computation happens here.

2. **`execute_command()`** -- Reads `steps.yaml`, iterates through each step, and runs `python main.py <config.yaml>` as a subprocess for each one.

`boltzgen run` calls both in sequence. The separation exists so users can edit the resolved configs between configure and execute.

### Execution Model

Each step runs as a **separate Python subprocess** by default. This:
- Isolates GPU memory between steps (important since design, inverse folding, and folding each load different model checkpoints)
- Enables multi-GPU via PyTorch DDP
- Allows re-running individual steps by calling `boltzgen execute --steps <step_name>`

The `--no_subprocess` flag runs in-process instead (Hydra instantiates the `Task` class and calls `.run()` directly). This can cause issues with multi-GPU.

---

## Pipeline Steps

### Step 1: Design (GPU)

- **Task**: `Predict` with `FromYamlDataModule`
- **Input**: Design specification YAML (target + binder constraints)
- **Output**: `intermediate_designs/` -- CIF files (backbone structures) + NPZ metadata
- **What it does**: Runs the Boltz diffusion model to generate candidate 3D backbone structures from noise, conditioned on the design spec
- **Key params**: `sampling_steps` (500), `diffusion_samples` (batch size), step/noise scale schedules
- **Checkpoint mixing**: By default uses two checkpoints (diverse + adherence), each generating half the designs. The `first_checkpoint_num_samples` fraction controls the split.

#### How the diffusion process works (co-folding, not binder-only)

The diffusion model generates coordinates for the **entire complex** (binder + target), not just the designed binder.

**Coordinate initialization**: All atom coordinates -- both designed binder and target -- are initialized as pure Gaussian noise (`init_sigma * randn`). There is no mechanism that keeps target coordinates fixed while only noising the binder.

**Feature masking distinguishes designed vs. target regions**:
- **Designed residues**: `res_type` is set to UNK, reference positions zeroed, MSA features masked. The model does not know their amino acid identity.
- **Target residues**: Full sequence identity, reference positions, and structural features are provided unmasked.

This masking is controlled by `masker_args: {mask: true}` in the design config. The `design_mask` derived from the YAML spec tells the masker which residues to mask.

**Denoising loop**: The diffusion runs for 500 steps over all atoms uniformly. The network receives:
- Noised coordinates of the full complex
- Unmasked input features for target residues (strong structural prior)
- Masked features (UNK) for designed residues
- Pairwise interaction features between all tokens

The model reconstructs the target structure faithfully (driven by its unmasked features) while generating a novel binder structure (guided only by spatial context and binding constraints). This is **conditional co-folding**.

**Why the folding step matters**: Because the design step co-folds everything from noise, the target structure is reconstructed rather than held fixed. The folding step (step 3) independently re-folds the designed sequence to verify that a separate model agrees the binder adopts the proposed structure when complexed with the target.

### Step 2: Inverse Folding (GPU)

- **Task**: `Predict` with `FromGeneratedDataModule`
- **Input**: `intermediate_designs/` (backbone-only structures from step 1)
- **Output**: `intermediate_designs_inverse_folded/` -- CIF files with designed sequences
- **What it does**: Assigns amino acid sequences to the generated backbones using an autoregressive inverse folding head
- **Key params**: `inverse_fold_num_sequences` (sequences per backbone), `inverse_fold_restriction` (residues to avoid)
- **Cysteine avoidance**: For peptide and nanobody protocols, cysteines are excluded by default

### Step 3: Folding (GPU)

- **Task**: `Predict` with `FromGeneratedDataModule`
- **Input**: `intermediate_designs_inverse_folded/` (designed sequences + target)
- **Output**: `refold_cif/` subfolder within the input directory -- refolded complex structures + confidence NPZ files
- **What it does**: Re-folds the designed sequences (binder + target complex) to check if they adopt the intended structure. This is the key self-consistency check.
- **Key params**: `recycling_steps` (3), `sampling_steps` (200), `diffusion_samples` (5)

### Step 4: Design Folding (GPU, conditional)

- **Runs only for**: `protein-anything`, `protein-small_molecule` protocols
- **Same task as folding**, but folds the designed binder **alone** (without target)
- **Purpose**: Checks if the binder is independently stable or only folds in the presence of the target
- **Output**: `refold_design_cif/` subfolder + design folding NPZ files
- **Config**: Uses `fold.yaml` with `writer.designfolding=True` and `data.cfg.return_designfolding=True`

### Step 5: Affinity (GPU, conditional)

- **Runs only for**: `protein-small_molecule` protocol
- **Task**: `Predict` with affinity prediction head
- **Purpose**: Predicts binding affinity for small molecule binder designs
- **Config**: `affinity.yaml`

### Step 6: Analysis (CPU)

- **Task**: `Analyze`
- **Input**: All intermediate outputs from previous steps
- **Output**: `aggregate_metrics_analyze.csv` in the design directory
- **Metrics computed**:
  - **Structural**: Backbone RMSD, all-atom RMSD (designed vs refolded)
  - **Confidence**: pLDDT, PAE, pTM, ipTM scores from folding NPZ files
  - **Interface**: Delta SASA (buried surface area), PLIP hydrogen bonds, clashes
  - **Sequence**: Amino acid composition, largest hydrophobic patch
  - **Stability**: Design folding RMSD (binder alone vs in complex)
  - **Optional**: Novelty (FoldSeek), diversity (sequence distance), secondary structure match, liability analysis
- **Parallelism**: Uses `num_processes` (default: 32) for CPU multiprocessing

### Step 7: Filtering (CPU)

- **Task**: `Filter`
- **Input**: `aggregate_metrics_analyze.csv` + structure files
- **Output**:
  - `final_ranked_designs/` -- top designs by quality ranking
  - `final_budget_designs/` -- diversity-optimized subset
  - `all_designs_metrics.csv` -- full metrics table
  - `results_overview.pdf` -- summary plots and tables
- **Process**:
  1. **Hard filtering**: Pass/fail thresholds (RMSD, cysteine content, amino acid bias, custom filters)
  2. **Quality ranking**: Worst-rank aggregation across all metrics (each design is ranked per-metric, final score = worst rank)
  3. **Diversity selection**: Lazy-greedy optimization of `(1-alpha)*quality + alpha*(1-seq_identity)` to select `budget` designs
- **Key params**: `budget` (30), `alpha` (0.001), `metrics_override`, `additional_filters`, `size_buckets`

---

## Data Flow

```
design_spec.yaml
    │
    ▼
[Design] ──→ intermediate_designs/
    │              *.cif (backbones)
    │              *.npz (metadata)
    ▼
[Inverse Folding] ──→ intermediate_designs_inverse_folded/
    │                       *.cif (backbones + sequences)
    │                       *.npz (metadata)
    ▼
[Folding] ──→ intermediate_designs_inverse_folded/refold_cif/
    │              *.cif (refolded complexes)
    │         intermediate_designs_inverse_folded/*.npz (confidence metrics appended)
    ▼
[Design Folding] ──→ intermediate_designs_inverse_folded/refold_design_cif/  (optional)
    │
    ▼
[Affinity] ──→ intermediate_designs_inverse_folded/*.npz (affinity appended)  (optional)
    │
    ▼
[Analysis] ──→ intermediate_designs_inverse_folded/aggregate_metrics_analyze.csv
    │
    ▼
[Filtering] ──→ output/
                    ├── final_ranked_designs/    (top by quality)
                    ├── final_budget_designs/    (diversity-optimized)
                    ├── all_designs_metrics.csv
                    └── results_overview.pdf
```

---

## Task Framework

All steps are implementations of the abstract `Task` base class (`src/boltzgen/task/task.py`):

```python
class Task(ABC):
    @abstractmethod
    def run(self, config: OmegaConf) -> None: ...
```

Three concrete task types:
- **`Predict`** (`task/predict/predict.py`) -- GPU inference using PyTorch Lightning. Used by design, inverse folding, folding, design folding, and affinity steps.
- **`Analyze`** (`task/analyze/analyze.py`) -- CPU metric computation with multiprocessing.
- **`Filter`** (`task/filter/filter.py`) -- CPU ranking, diversity selection, and output generation.

Each step's config YAML specifies `_target_` to tell Hydra which class to instantiate.

---

## `BinderDesignPipeline` Class

Defined in `boltzgen.py` (line 845). Constructs the ordered list of `PipelineStep` objects based on:
- Protocol selection (gates optional steps, sets defaults)
- CLI arguments (num_designs, devices, checkpoints, etc.)
- User config overrides

Each `PipelineStep` is a lightweight container:
```python
@dataclass
class PipelineStep:
    name: str           # e.g. "design", "folding"
    config_path: str    # base template from resources/config/
    args: List[str]     # Hydra dot-list overrides
```

The pipeline does not execute anything -- it only produces the configuration. Execution is handled by `execute_command()`.

---

## Auxiliary Commands

### `boltzgen check`
Validates a design spec YAML without running the pipeline. Outputs a colored CIF file for visualization (B-factor encodes designed/binding residues).

### `boltzgen merge`
Combines multiple completed pipeline runs into a single output directory. Renames design IDs with run-specific prefixes to avoid collisions, merges metrics CSVs and sequence data. The merged output can then be re-filtered with `boltzgen execute --steps filtering`.

### `boltzgen download`
Downloads model checkpoints and molecule data from HuggingFace. Artifacts: `design-diverse`, `design-adherence`, `inverse-fold`, `folding`, `affinity`, `moldir`.
