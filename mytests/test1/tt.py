import requests
import huggingface_hub
import os


#os.environ['HF_ENDPOINT'] = 'https://hf-mirror.com'
os.environ['HTTPS_PROXY'] = 'http://127.0.0.1:12375'
os.environ['HTTP_PROXY'] = 'http://127.0.0.1:12375'

repo_id = 'boltzgen/inference-data'
filename = 'mols.zip'
repo_type = 'dataset'

result = huggingface_hub.hf_hub_download(
    repo_id,
    filename,
    repo_type=repo_type,
    library_name="boltzgen",
    force_download=False,
    token=None,
    cache_dir=None
)
