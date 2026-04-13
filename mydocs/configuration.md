# BoltzGen Configuration

## Two Orthogonal Parameter Sets

BoltzGen has two independent sets of parameters:

### 1. Design Specification (`spec.yaml`) -- *what* to build

User-written YAML describing the design problem:
- Target structure (PDB/CIF file, chain selection)
- Binder entity (protein, peptide, nanobody, ligand)
- Binder length / sequence constraints
- Binding sites
- Structural constraints (disulfides, cyclicity, secondary structure)

### 2. Pipeline Configuration -- *how* to run the computation

Controls the computational machinery:
- Model checkpoints
- Diffusion parameters (sampling steps, noise/step scale schedules)
- Trainer settings (devices, precision, batch size)
- Inverse folding settings (residue avoidance, decoding)
- Analysis flags (which metrics to compute)
- Filtering parameters (budget, alpha, RMSD thresholds)

The design spec path is injected into the pipeline config at runtime as `data.cfg.yaml_path`.

---

## Configuration Layers (merge order)

Pipeline config is built from three layers, merged in order (later wins):

1. **Base config templates** (`src/boltzgen/resources/config/*.yaml`) -- baked into the package, not user-editable
2. **Protocol + pipeline overrides** -- `BinderDesignPipeline` fills in paths, devices, checkpoints, and protocol-specific defaults
3. **User CLI overrides** (`--config step_name key=value`)

The merged result is written to `output/config/<step>.yaml` for each step.

---

## Protocols

A protocol is a **CLI-only keyword** (`--protocol`, default: `protein-anything`) that maps to a small set of override values and step-gating logic. It is not a field in any YAML file.

Available protocols:

| Protocol | Effect |
|----------|--------|
| `protein-anything` | Base config, no overrides. Enables `design_folding` step. |
| `peptide-anything` | Avoids cysteines in inverse fold, tighter RMSD threshold (2), `alpha=0.01`, no hydrophobic analysis. |
| `protein-small_molecule` | Enables `affinity` step and affinity metrics in analysis/filtering. |
| `nanobody-anything` | Avoids cysteines, no hydrophobic analysis. |

After `configure` runs, the protocol's effects are baked into the resolved config YAMLs -- the protocol name itself is not stored anywhere.

---

## Pipeline Steps

Ordered steps, each backed by a base config template:

| Step | Config template | Task class | Runs on | Conditional |
|------|----------------|------------|---------|-------------|
| `design` | `design.yaml` | `Predict` | GPU | Always (unless `--only_inverse_fold`) |
| `inverse_folding` | `inverse_fold.yaml` | `Predict` | GPU | Unless `--skip_inverse_folding` |
| `folding` | `fold.yaml` | `Predict` | GPU | Always |
| `design_folding` | `fold.yaml` | `Predict` | GPU | Only `protein-anything`, `protein-small_molecule` |
| `affinity` | `affinity.yaml` | `Predict` | GPU | Only `protein-small_molecule` |
| `analysis` | `analysis.yaml` | `Analyze` | CPU | Always |
| `filtering` | `filtering.yaml` | `Filter` | CPU | Always |

Steps can also be selected manually with `--steps step1 step2 ...`.

---

## Two Workflows for Customization

### Quick: `boltzgen run` with `--config`

```bash
boltzgen run spec.yaml \
  --output my_run \
  --protocol protein-anything \
  --num_designs 10000 \
  --budget 30 \
  --config folding recycling_steps=8 trainer.devices=2
```

All overrides are dot-list args on the CLI. Suitable for simple tweaks.

### Power-user: `configure` + edit + `execute`

```bash
# 1. Generate resolved config YAMLs
boltzgen configure spec.yaml --output my_run --protocol protein-anything

# 2. Edit any YAML in my_run/config/ with full control
#    e.g., my_run/config/design.yaml, my_run/config/filtering.yaml

# 3. Run from edited configs
boltzgen execute my_run
```

This gives full access to every parameter in each step's config.

---

## Key CLI Arguments (selected)

### Design
- `--num_designs` (default: 10000) -- total candidate structures to generate
- `--diffusion_batch_size` -- samples per trunk run (auto: 1 if <100 designs, else 10)
- `--design_checkpoints` -- one or more model checkpoints (default: diverse + adherence)
- `--step_scale`, `--noise_scale` -- fixed values override the schedule

### Inverse Folding
- `--skip_inverse_folding` -- skip this step entirely
- `--inverse_fold_num_sequences` (default: 1) -- sequences per backbone
- `--inverse_fold_avoid` -- disallowed residues (default: `C` for peptide/nanobody)

### Filtering
- `--budget` (default: 30) -- final number of selected designs
- `--alpha` -- quality vs diversity trade-off (0=quality, 1=diversity)
- `--metrics_override` -- per-metric weighting (`metric=weight`)
- `--additional_filters` -- hard thresholds (`feature>val` or `feature<val`)
- `--size_buckets` -- constrain designs per length range (`min-max:count`)

### General
- `--devices` -- number of GPUs (default: all available)
- `--reuse` -- skip recomputation for existing results
- `--use_kernels` -- CUDA kernel usage (`auto`/`true`/`false`)
