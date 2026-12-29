import std/[math, os, osproc, streams, strformat, strutils]
import ../[av, cli, log]
import ./help

const ttsArgumentOptions = {
  coTtsText, coTtsTextFile, coTtsReference, coTtsOutput, coTtsSeed,
  coTtsSteps, coTtsTimesteps, coTtsCfg, coTtsTemperature,
}

assertArgumentOptions(ttsOptions, ttsArgumentOptions)

func buildVoxCpm2Args*(
    text, reference, output, baseModel, acousticModel: string,
    hasSeed: bool, seed: int, steps, timesteps: int,
    cfg, temperature: float64): seq[string] =
  ## Build an argv vector; no shell quoting or shell evaluation is involved.
  result = @["-t", text]
  if reference.len > 0:
    result.add @["-r", reference]
  result.add @["-o", output]
  if hasSeed:
    result.add @["--seed", $seed]
  result.add @[
    "--steps", $steps,
    "--timesteps", $timesteps,
    "--cfg", $cfg,
    "--temperature", $temperature,
    baseModel,
    acousticModel,
  ]

proc requiredFileFromEnv(name, label: string): string =
  let value = getEnv(name).strip()
  if value.len == 0:
    error &"Set {name} to the local {label} file"
  result = absolutePath(value)
  if not fileExists(result):
    error &"{label} file from {name} does not exist: {value}"

proc requiredExecutableFromEnv(name: string): string =
  let value = getEnv(name).strip()
  if value.len == 0:
    error &"Set {name} to the local voxcpm2-cli executable"
  if fileExists(value):
    return absolutePath(value)
  result = findExe(value)
  if result.len == 0:
    error &"VoxCPM2 executable from {name} was not found: {value}"

proc validateAudioFile(path, label: string) =
  var input = (try: av.open(path) except: error &"{label} is not a readable media file: {path}")
  defer: input.close()
  if input.audio.len == 0:
    error &"{label} contains no audio stream: {path}"

proc parseIntOption(value, option: string): int =
  try:
    result = parseInt(value)
  except ValueError:
    error &"{option} expects an integer, got: {value}"

proc parseFloatOption(value, option: string): float64 =
  try:
    result = parseFloat(value)
  except ValueError:
    error &"{option} expects a number, got: {value}"

proc main*(cArgs: seq[string]) =
  var text = ""
  var textFile = ""
  var hasTextArgument = false
  var hasTextFileArgument = false
  var reference = ""
  var output = ""
  var seed = 0
  var hasSeed = false
  var steps = 200
  var timesteps = 10
  var cfg = 2.0
  var temperature = 1.0

  parseArgs(cArgs, ttsOptions,
      "(--text TEXT | --text-file FILE) --output FILE [options]", "-"):
    case expecting:
    of coNone:
      error &"Unexpected argument: {key}"
    of coTtsText:
      text = key
      hasTextArgument = true
    of coTtsTextFile:
      textFile = key
      hasTextFileArgument = true
    of coTtsReference:
      reference = key
    of coTtsOutput:
      output = key
    of coTtsSeed:
      seed = parseIntOption(key, "--seed")
      hasSeed = true
    of coTtsSteps:
      steps = parseIntOption(key, "--steps")
    of coTtsTimesteps:
      timesteps = parseIntOption(key, "--timesteps")
    of coTtsCfg:
      cfg = parseFloatOption(key, "--cfg")
    of coTtsTemperature:
      temperature = parseFloatOption(key, "--temperature")
    else:
      discard
    expecting = coNone

  if expecting != coNone:
    error &"{expectingKey} needs a value"

  if hasTextArgument == hasTextFileArgument:
    error "Provide exactly one of --text or --text-file"

  if textFile.len > 0:
    if not fileExists(textFile):
      error &"Text file does not exist: {textFile}"
    try:
      text = readFile(textFile)
    except IOError as e:
      error &"Could not read text file '{textFile}': {e.msg}"

  text = text.strip()
  if text.len == 0:
    error "Text to synthesize is empty"
  # Windows CreateProcess has a 32,767-character command-line limit. Keep
  # enough room for the executable and model paths; the CLI accepts text as
  # one argument, so a text file does not bypass this operating-system limit.
  if text.len > 28000:
    error "Text exceeds the 28,000-byte command-line safety limit; split it into smaller chunks"

  if output.len == 0:
    error "An output WAV path is required with --output"
  let outputPath = absolutePath(output)
  if splitFile(outputPath).ext.toLowerAscii() != ".wav":
    error "--output must use a .wav extension"
  if dirExists(outputPath):
    error &"Output path is a directory: {outputPath}"
  if fileExists(outputPath):
    error &"Refusing to overwrite an existing output file: {outputPath}"
  if not dirExists(parentDir(outputPath)):
    error &"Output directory does not exist: {parentDir(outputPath)}"

  let logPath = outputPath & ".log"
  if fileExists(logPath) or dirExists(logPath):
    error &"Refusing to overwrite an existing log file: {logPath}"

  if steps < 1:
    error "--steps must be greater than zero"
  if timesteps < 1:
    error "--timesteps must be greater than zero"
  if hasSeed and seed < 0:
    error "--seed must be zero or greater"
  if classify(cfg) in {fcNan, fcInf, fcNegInf} or cfg < 0:
    error "--cfg must be a finite number greater than or equal to zero"
  if classify(temperature) in {fcNan, fcInf, fcNegInf} or temperature <= 0:
    error "--temperature must be a finite number greater than zero"

  var referencePath = ""
  if reference.len > 0:
    referencePath = absolutePath(reference)
    if splitFile(referencePath).ext.toLowerAscii() != ".wav":
      error "--reference must be a WAV file"
    if not fileExists(referencePath):
      error &"Reference WAV does not exist: {referencePath}"
    validateAudioFile(referencePath, "Reference WAV")

  let executable = requiredExecutableFromEnv("AUTOACTOR_VOXCPM2_CLI")
  let baseModel = requiredFileFromEnv(
      "AUTOACTOR_VOXCPM2_BASE_GGUF", "VoxCPM2 BaseLM GGUF")
  let acousticModel = requiredFileFromEnv(
      "AUTOACTOR_VOXCPM2_ACOUSTIC_GGUF", "VoxCPM2 Acoustic GGUF")

  let cliArgs = buildVoxCpm2Args(
    text, referencePath, outputPath, baseModel, acousticModel,
    hasSeed, seed, steps, timesteps, cfg, temperature)

  var capturedOutput = ""
  var exitCode = -1
  try:
    let process = startProcess(executable, args = cliArgs,
        options = {poUsePath, poStdErrToStdOut})
    try:
      capturedOutput = process.outputStream.readAll()
      exitCode = process.waitForExit()
    finally:
      process.close()
  except CatchableError as e:
    try:
      writeFile(logPath, "Could not complete the VoxCPM2 process.\n" & e.msg & "\n")
    except IOError:
      discard
    error &"Could not run VoxCPM2: {e.msg}"

  try:
    writeFile(logPath, &"VoxCPM2 exit code: {exitCode}\n\n{capturedOutput}")
  except IOError as e:
    error &"Could not write VoxCPM2 log '{logPath}': {e.msg}"

  if exitCode != 0:
    error &"VoxCPM2 exited with code {exitCode}. See log: {logPath}"
  if not fileExists(outputPath) or getFileSize(outputPath) == 0:
    error &"VoxCPM2 returned success but did not create a non-empty WAV. See log: {logPath}"

  validateAudioFile(outputPath, "Generated WAV")
  echo &"Generated WAV: {outputPath}"
  echo &"VoxCPM2 log: {logPath}"
