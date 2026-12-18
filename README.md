# NER Lab Team

Run named entity recognition on short text with **GLiNER2.5 Multi** or compare it with **Apple NLTagger** on a Mac. Seven samples let you check whether a multilingual memo changes how a model extracts a name, including cases where it splits a single name into two people.

## Download and run

On GitHub, open **Releases → v1.2.1 → Assets** and download **NER-Lab-Team-v1.2.1.zip**. Extract the entire folder somewhere writable. Keep the app, scripts and data together. The GitHub-generated source archives contain the code only.

| Platform | Requirements | Start |
| --- | --- | --- |
| Apple silicon Mac | macOS 14 or later build target | Open `NER-Lab-Team.app` and select a model. Apple NLTagger works immediately. |
| Windows x64 | Python 3.12 with pip, venv and Tk | Double-click `Start-Windows.cmd` or run `py -3.12 start.py`. |
| Linux x64 | Python 3.12 with pip, venv and Tk | Run `python3.12 start.py` from the extracted directory. |

For **GLiNER on Mac**, select **GLiNER2.5 Multi → Install GLiNER**. The installer needs Python 3 with pip and venv to set up uv and a project-local Python 3.12 environment. If you already have Python 3.12 with Tk, the portable Python launcher also works from the source folder.

The first GLiNER run downloads dependencies and about **1.17 GB** of model files. Allow several GB of free disk space and network access to PyPI, Hugging Face and their download hosts. The Mac installer may also download Python. No API key is required. Later inference runs locally on the CPU. Moving the installed environment can break its paths. Extract a fresh copy on each computer.

## Try the multilingual test

1. Select **GLiNER2.5 Multi**. Keep the entity types in the order `person, organization, location` and set the threshold to `0.50`.
2. Choose **Four languages** from the sample menu. Click **Extract Entities**. On Mac, you can also press **Command + Return**.
3. Repeat with **Four languages + noise**. It adds an invoice number, amount, Arabic-Indic digits, punctuation and file markers to the same text.
4. Check whether the full Arabic name appears in one `person` span. Compare **Arabic sentence** and **Arabic name** to inspect boundary errors. Use **Copy JSON** to compare offsets and scores.

The annotated name is **جدو حمدان أحمد محمد**. The surrounding memos and transactions are fictional. The name comes from a [public OFAC notice](https://ofac.treasury.gov/recent-actions/20260219) and corresponds to [record 57017](https://sanctionssearch.ofac.treas.gov/Details.aspx?id=57017). No transaction involving that person is alleged.

| Sample | Expected person span | What it tests |
| --- | --- | --- |
| Arabic name | `[0, 19)` | Whether the model splits a standalone name |
| Arabic sentence | `[36, 55)` | Whether local sentence context changes extraction |
| Four languages | `[52, 71)` | Chinese, Arabic, Korean and English together |
| Four languages + noise | `[89, 108)` | The effect of the added transaction markers |

Offsets count Unicode code points from zero. The end position is excluded. For example, slicing the noisy sample with `text[89:108]` returns the annotated name. See [samples.json](samples.json) for the exact test strings. The English, Chinese and mixed-language samples are unscored smoke tests.

**How to interpret the results.** A split or missed name is a valid test outcome. The lab uses character splitting when Han characters are present and whitespace splitting otherwise. The two four-language cases keep that choice constant. Switching from Arabic alone to a mixed-language memo changes both the context and the splitter. Extraction confidence cannot establish identity. The app does not query a watchlist or make screening decisions.

## Batch mode

Run these commands in the extracted folder. Batch mode runs GLiNER on all seven built-in samples without opening a window. It saves a timestamped `Sample-results-*.json` file alongside the launcher.

| Environment | Command |
| --- | --- |
| Windows | `py -3.12 start.py --batch` |
| Linux or portable Python | `python3.12 start.py --batch` |
| Mac after native GLiNER setup | `.local-ner/runtime/bin/python start.py --batch` |

For a quick check of the sample file and all four annotated spans without downloading a model, run `python3.12 start.py --check` or `py -3.12 start.py --check` on Windows.

## Build from source on Mac

Install the Swift compiler and macOS SDK through Xcode. From the repository root, run the following commands.

```sh
zsh build.command
open NER-Lab-Team.app
```

The build targets Apple silicon. The bundled Mac app is ad hoc signed and has not been notarized by Apple. If your device blocks it, use an approved Python environment or ask your IT team to review the source. Leave security settings in place.

## Troubleshooting and data handling

- **Installer stops on Mac.** Run `zsh Install-GLiNER.command` from the extracted folder to see the installation step that failed. Check the network and available disk space.
- **Tk is missing.** Install the Tk package for your Python 3.12 distribution or use batch mode.
- **Custom input.** Use up to 240 Unicode code points. GLiNER accepts up to eight comma-separated labels, each up to 32 characters. The Mac app displays confidence scores for GLiNER only.
- **Local data.** Use synthetic or approved examples. The app does not automatically save custom input. Copy JSON uses the system clipboard. Keep generated reports, local environments and model files out of version control.
- **Test coverage.** The native app was tested on Apple silicon using local model files. The Windows and Linux launchers have not been verified on those operating systems.

## Model and runtime

The installer retrieves [Fastino GLiNER2.5 Multi at a pinned revision](https://huggingface.co/fastino/gliner2.5-multi-v1/tree/7b005274e82da37dcf1f5fd9d6a2ef413c6a004c) and checks the SHA-256 digest of the weights. See [requirements.txt](requirements.txt) for direct dependency versions and [gliner_local.py](gliner_local.py) for the loader. The model weights are downloaded separately and are not bundled in the release.
