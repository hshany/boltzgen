#!/bin/bash
#SBATCH --job-name=bgen_xylene
#SBATCH --output=run.out
#SBATCH --error=run.out
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=20
#SBATCH --partition=oxygen
#SBATCH --gres=gpu:2

# Activate conda environment
source /home/hehuang/miniconda3/etc/profile.d/conda.sh
conda activate boltzgen

cd /home/hehuang/Tools/boltzgen/mytests/peptide_xylene_staple

boltzgen execute output
#boltzgen execute output --steps inverse_folding folding analysis filtering
