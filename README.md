# deor-seed-template

Drop files into `payload/` and get back one signed, self-decoding
[deor](https://github.com/fitzyracing1/deor) seed per file. A GitHub Actions
workflow builds and verifies the seeds with your own signing key, which lives
only in a repository secret and is never committed.

## What's here

| Path | Purpose |
| --- | --- |
| `payload/` | Put the files you want to sign here. `hello.txt` is an example. |
| `.github/workflows/build-seed.yml` | Builds the seeds on push to `payload/**` or on manual run, verifies them, uploads them as an artifact. |
| `scripts/build.sh` | The same build, offline, on your own machine. |
| `.gitignore` | Keeps keys (`*.pem`, `*.key`, ...) and build output (`dist/`, `*.seed.py`) out of git. |

**Several files:** you get **one seed per file**. `payload/a.txt` becomes
`a.txt.seed.py`. Files in subfolders are included too, and their path separators
become `__`: `payload/docs/a.txt` becomes `docs__a.txt.seed.py`. If two files
would end up with the same seed name, the build stops with an error. To ship a
whole folder as a single seed, zip it and put the zip in `payload/`.

## Setup

### 1. Use this template

Click **Use this template** > **Create a new repository** on GitHub, then clone
your new repo.

### 2. Create a signing key (locally, once)

You need a clone of deor for the builder:

```
git clone https://github.com/fitzyracing1/deor
pip install cryptography
mkdir -p ~/.deor/keys && chmod 700 ~/.deor/keys
cd deor
PYTHONPATH=src python3 -m deor keygen ~/.deor/keys/signing.pem
chmod 600 ~/.deor/keys/signing.pem
```

`keygen` prints only the public **fingerprint**, like `ed25519:0123456789abcdef`.
Write it down. That's what you (and people you send seeds to) pin with `--trust`.
Keep the `.pem` file private. Never commit it, paste it into an issue, or put it
on a command line.

### 3. Add the `DEOR_SIGNING_KEY` secret

From your template repo's directory:

```
gh secret set DEOR_SIGNING_KEY < ~/.deor/keys/signing.pem
```

Or in the GitHub UI: **Settings > Secrets and variables > Actions > New
repository secret**, name `DEOR_SIGNING_KEY`, and paste the whole PEM file,
including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines.

If the secret is missing, the workflow fails right away with a message telling
you how to add it.

### 4. (Optional) Pin your signer with `DEOR_SIGNER_FP`

Add a repository **variable** named `DEOR_SIGNER_FP` with your fingerprint
(`ed25519:...`). When it's set, every seed is checked against it, so a build
signed with the wrong key fails. Set it with
`gh variable set DEOR_SIGNER_FP --body ed25519:<your fingerprint>` or under
**Settings > Secrets and variables > Actions > Variables**.

## Build

**On GitHub:** add, change or remove files in `payload/` and push (or run the
**Build signed deor seeds** workflow from the **Actions** tab). The workflow:

1. checks that `DEOR_SIGNING_KEY` is set,
2. checks out deor at a pinned commit,
3. writes the secret to a mode-600 temp file without printing it,
4. builds one seed per file in `payload/` and verifies each with the trusted
   verifier (`python3 -m deor verify`, plus `--trust` if `DEOR_SIGNER_FP` is set),
5. checks that the seeds contain no network imports,
6. uploads the seeds plus `SHA256SUMS.txt` as the **deor-seeds** artifact,
7. deletes the key file, even if an earlier step failed.

**Download:** open the workflow run in the **Actions** tab and download the
**deor-seeds** artifact at the bottom of the run page.

**Offline, on your machine:**

```
DEOR_HOME=/path/to/deor scripts/build.sh ~/.deor/keys/signing.pem
# optional: pin the signer
DEOR_HOME=/path/to/deor DEOR_SIGNER_FP=ed25519:<fp> scripts/build.sh ~/.deor/keys/signing.pem
```

The output goes to `dist/` (git-ignored). The key is given as a file path only.

## For people who receive a seed

Check the seed with a copy of the verifier **you already trust**, not with the
seed's own built-in decoder:

```
python3 -m deor verify name.seed.py --trust ed25519:<sender's fingerprint>
```

A decoder can only vouch for itself. If someone rewrote it, it could print "OK"
anyway. The signature still fails under the independent check in
`python3 -m deor verify`. The key inside a seed proves the file hasn't changed
since it was signed. It doesn't prove *who* signed it, so compare the
fingerprint with one you got from the sender through a channel you trust.

Once the trusted check passes, unpack it (standard-library Python only, offline):

```
python3 name.seed.py unpack name.out
```

`unpack` refuses to write anything if the signature is invalid.

## License

Copyright (c) 2026 Joshua Martin Almeida. All rights reserved.

This template is provided for use with deor, which is all rights reserved. No
open-source license is granted. No permission is granted to use, copy, modify,
merge, publish, distribute, sublicense, or sell copies of this software, in
whole or in part, without prior written permission from the copyright holder.
