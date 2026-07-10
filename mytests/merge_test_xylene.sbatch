#!/bin/bash
#SBATCH --job-name=bgen_mergetest
#SBATCH --output=/home/hehuang/Tools/boltzgen/mytests/merge_test.out
#SBATCH --error=/home/hehuang/Tools/boltzgen/mytests/merge_test.out
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=10
#SBATCH --partition=oxygen
#SBATCH --gres=gpu:1

# ---------------------------------------------------------------------------
# Smoke test for the upstream merge (merge commit 3d96a51 on branch
# merge-upstream). Uses the xylene-staple case on purpose: it has leaving
# atoms (8VY BR1/BR2), so it exercises the merged token_resolved_mask path in
# data_from_generated.py -- the exact code that was involved in the merge
# conflict resolution. A clean end-to-end run (design -> inverse_folding ->
# folding -> analysis -> filtering) that finishes without the Issue-2
# IndexError means the merge is runnable.
#
# NOTE: `boltzgen` is an EDITABLE install pointing at /home/hehuang/Tools/boltzgen,
# so this job runs whatever branch is checked out AT JOB RUNTIME. Keep the repo
# on `merge-upstream` until this job finishes. The log records the exact commit.
# ---------------------------------------------------------------------------

set -eo pipefail

REPO=/home/hehuang/Tools/boltzgen
CASE=$REPO/mytests/peptide_xylene_staple
OUT=$REPO/scratch/mergetest_xylene          # under scratch/ -> git-ignored

source /home/hehuang/miniconda3/etc/profile.d/conda.sh
conda activate boltzgen

echo "==================== merge smoke test ===================="
echo "host      : $(hostname)"
echo "gpu       : ${CUDA_VISIBLE_DEVICES:-none}"
echo "branch    : $(git -C "$REPO" rev-parse --abbrev-ref HEAD)"
echo "commit    : $(git -C "$REPO" rev-parse --short HEAD)  $(git -C "$REPO" log -1 --format=%s)"
if [ "$(git -C "$REPO" rev-parse --abbrev-ref HEAD)" != "merge-upstream" ]; then
  echo "WARNING: repo is NOT on 'merge-upstream' -- this test may not reflect the merge!"
fi
echo "output    : $OUT"
echo "=========================================================="

# Fresh output each run so nothing is resumed from a previous state.
rm -rf "$OUT"
cd "$CASE"

# Small smoke-test sizes (bump --num_designs / --budget for a fuller run).
boltzgen run design.yaml \
  --output "$OUT" \
  --protocol peptide-anything \
  --num_designs 50 \
  --budget 5

echo "==================== boltzgen run finished (exit $?) ===================="
echo "If you see this line with no IndexError above, the merged pipeline ran"
echo "end-to-end through inverse folding on the leaving-atoms path."
