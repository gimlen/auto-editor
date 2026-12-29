# Local text-to-speech

The `tts` command generates a standalone WAV with a local VoxCPM2 CLI runtime. It does not upload text or audio to a hosted API. The VoxCPM2 executable and GGUF model files are external runtime assets; Auto-Editor does not download or bundle them.

## Configure the local runtime

Set these environment variables to existing local files:

- `AUTOACTOR_VOXCPM2_CLI` — VoxCPM2 CLI executable (or an executable name available on `PATH`).
- `AUTOACTOR_VOXCPM2_BASE_GGUF` — BaseLM GGUF model.
- `AUTOACTOR_VOXCPM2_ACOUSTIC_GGUF` — Acoustic GGUF model.

PowerShell example:

```powershell
$env:AUTOACTOR_VOXCPM2_CLI = "E:\\Tools\\voxcpm2-cli.exe"
$env:AUTOACTOR_VOXCPM2_BASE_GGUF = "E:\\Models\\base.gguf"
$env:AUTOACTOR_VOXCPM2_ACOUSTIC_GGUF = "E:\\Models\\acoustic.gguf"
```

## Generate speech

Pass text directly:

```powershell
auto-editor tts --text "A short narration example." --output narration.wav
```

Or read UTF-8 text from a file:

```powershell
auto-editor tts --text-file script.txt --output narration.wav
```

An optional reference WAV can be supplied for voice conditioning:

```powershell
auto-editor tts --text-file script.txt --reference voice.wav --output narration.wav
```

Generation options:

| Option | Default | Description |
| --- | ---: | --- |
| `--seed N` | unset | Set the random seed. |
| `--steps N` | `200` | Number of generation steps. |
| `--timesteps N` | `10` | Number of generation timesteps. |
| `--cfg NUM` | `2.0` | Classifier-free guidance scale. |
| `--temperature NUM` | `1.0` | Sampling temperature. |

Exactly one of `--text` and `--text-file` is required. The output path must end in `.wav`; its parent directory must already exist. Existing output and log files are never overwritten. VoxCPM2 output and exit information are written to `narration.wav.log`. A successful process must produce a non-empty WAV that Auto-Editor's media reader can open.

For Windows command-line compatibility, text is limited to 28,000 UTF-8 bytes per invocation. Split longer scripts into smaller chunks and synthesize separate WAV files.

## Current scope

This command only creates a WAV asset. It does not yet add narration to an Auto-Editor timeline, modify edit decisions, synchronize script text to video, or change the existing render pipeline. Those are later integration steps after this isolated generation path is validated.
