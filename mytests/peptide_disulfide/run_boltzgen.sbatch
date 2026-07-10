#!/bin/bash
#SBATCH --job-name=bgen_disulfide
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

cd /home/hehuang/Tools/boltzgen/mytests/peptide_disulfide

boltzgen run design.yaml \
  --output output \
  --protocol peptide-anything \
  --num_designs 1000 \
  --budget 30
