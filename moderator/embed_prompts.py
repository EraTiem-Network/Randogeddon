"""Embeds the prompts of prompts.py with SigLIP 2's text model, in the image's build.

Usage: python embed_prompts.py <text model> <tokenizer.json> <the file to write (.npz)>
"""
import sys

import numpy as np
import onnxruntime
from tokenizers import Tokenizer

from prompts import PROMPTS, SCALE

# The model takes this many tokens, filled up with <pad> (0)
TOKENS = 64


def tokens(tokenizer, prompt):
    # In lower case, as the model learnt them
    ids = tokenizer.encode(prompt.lower()).ids
    if len(ids) > TOKENS:
        raise ValueError(f"too long: {prompt}")
    return ids + [0] * (TOKENS - len(ids))


def main(model, tokenizer_file, out):
    tokenizer = Tokenizer.from_file(tokenizer_file).compile()
    session = onnxruntime.InferenceSession(model, providers=["CPUExecutionProvider"])
    categories = [category for category, prompts in PROMPTS.items() for _ in prompts]
    ids = [tokens(tokenizer, prompt) for prompts in PROMPTS.values() for prompt in prompts]
    [found] = session.run(["pooler_output"], {"input_ids": np.array(ids, dtype=np.int64)})
    embeddings = (found / np.linalg.norm(found, axis=1, keepdims=True)).astype(np.float32)
    np.savez(out, embeddings=embeddings, categories=np.array(categories), scale=np.float32(SCALE))
    print(f"{len(ids)} prompts embedded")


if __name__ == "__main__":
    main(*sys.argv[1:])
