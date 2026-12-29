import std/unittest
import ../src/cmds/tts

suite "VoxCPM2 command arguments":
  test "includes reference and an explicit seed":
    check buildVoxCpm2Args(
      "Read this", "voice.wav", "speech.wav", "base.gguf", "acoustic.gguf",
      true, 17, 200, 10, 2.0, 1.0
    ) == @[
      "-t", "Read this",
      "-r", "voice.wav",
      "-o", "speech.wav",
      "--seed", "17",
      "--steps", "200",
      "--timesteps", "10",
      "--cfg", "2.0",
      "--temperature", "1.0",
      "base.gguf",
      "acoustic.gguf",
    ]

  test "omits reference and seed when not supplied":
    check buildVoxCpm2Args(
      "Hello", "", "speech.wav", "base.gguf", "acoustic.gguf",
      false, 0, 120, 8, 1.5, 0.8
    ) == @[
      "-t", "Hello",
      "-o", "speech.wav",
      "--steps", "120",
      "--timesteps", "8",
      "--cfg", "1.5",
      "--temperature", "0.8",
      "base.gguf",
      "acoustic.gguf",
    ]
