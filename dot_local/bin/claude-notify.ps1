#requires -version 5
# claude-notify.ps1 — Windows-side speaker for claude-notify.
#
# This is the Windows analog of the macOS `say`/VOICEVOX+afplay path. It is the
# single "make sound on Windows" implementation shared by all three entry points:
#   - env1  native Windows + Git Bash : claude-notify (bash) -> powershell.exe -File ...
#   - env2  WSL2                       : claude-notify (bash) -> powershell.exe (interop)
#   - env3  Windows <- SSH <- Linux    : claude-notify-daemon (python) -> powershell.exe
#
# Two-tier, mirroring the Mac: VOICEVOX (localhost:50021) -> WAV via SoundPlayer,
# falling back to the built-in SAPI5 voice (System.Speech) when VOICEVOX is absent
# or unreachable.
#
# The message is passed base64(UTF-8) via -B64 so Japanese text survives the
# WSL/Git Bash -> Windows process boundary and the console code page unscathed.
#
# Overlap: a notification only has to turn the user's head, so one that arrives
# while another is playing, or within -QuietSec seconds after it ended, is
# dropped (exit 0, no sound). A named mutex makes Git Bash, WSL and the relay
# daemon share this, which the bash-side /tmp lock could not (different /tmp).
# -QuietSec defaults to $env:CLAUDE_NOTIFY_QUIET_SEC, then 10; 0 drops only
# while another plays.
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$B64,
  [int]$Speaker = 8,
  [string]$VoicevoxUrl = $env:VOICEVOX_URL,
  [int]$TimeoutSec = 20,
  [int]$QuietSec = -1
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($VoicevoxUrl)) { $VoicevoxUrl = 'http://localhost:50021' }
$VoicevoxUrl = $VoicevoxUrl.TrimEnd('/')

# Decode the UTF-8 message; bail quietly on garbage or emptiness.
try {
  $msg = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($B64))
} catch {
  exit 0
}
if ([string]::IsNullOrWhiteSpace($msg)) { exit 0 }

if ($QuietSec -lt 0) {
  $QuietSec = 10
  $envQuiet = 0
  if ([int]::TryParse([string]$env:CLAUDE_NOTIFY_QUIET_SEC, [ref]$envQuiet) -and $envQuiet -ge 0) { $QuietSec = $envQuiet }
}
$lastEndFile = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'claude-notify.last')

function Get-UnixNow { [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }

# Another utterance playing -> stay silent. The mutex is released by Windows when
# its holder exits, so a crashed player cannot silence later notifications.
$mutex = New-Object System.Threading.Mutex($false, 'Local\claude-notify-play')
$owned = $false
try {
  $owned = $mutex.WaitOne(0)
} catch [System.Threading.AbandonedMutexException] {
  $owned = $true
}
if (-not $owned) { exit 0 }

# The previous utterance ended moments ago -> stay silent too.
if ($QuietSec -gt 0) {
  try {
    $ended = [long]([IO.File]::ReadAllText($lastEndFile).Trim())
    if (((Get-UnixNow) - $ended) -lt $QuietSec) {
      $mutex.ReleaseMutex()
      exit 0
    }
  } catch { }
}

function Speak-Voicevox {
  param([string]$Text, [int]$Speaker, [string]$BaseUrl, [int]$TimeoutSec)

  # audio_query: text+speaker go in the query string (no body), exactly like the
  # bash/curl path. Keep the raw JSON string and hand it straight to synthesis so
  # we don't risk altering it by round-tripping through PowerShell objects.
  $enc = [uri]::EscapeDataString($Text)
  $queryResp = Invoke-WebRequest -Method Post -UseBasicParsing -TimeoutSec $TimeoutSec `
    -Uri ("{0}/audio_query?text={1}&speaker={2}" -f $BaseUrl, $enc, $Speaker)
  $query = $queryResp.Content

  $wav = [IO.Path]::Combine([IO.Path]::GetTempPath(), ("voicevox_{0}.wav" -f ([guid]::NewGuid().ToString('N'))))
  try {
    Invoke-WebRequest -Method Post -UseBasicParsing -TimeoutSec $TimeoutSec `
      -ContentType 'application/json' -Body $query `
      -Uri ("{0}/synthesis?speaker={1}" -f $BaseUrl, $Speaker) -OutFile $wav | Out-Null

    if (-not (Test-Path $wav) -or (Get-Item $wav).Length -eq 0) { throw 'empty wav' }

    $player = New-Object System.Media.SoundPlayer $wav
    $player.PlaySync()
  } finally {
    Remove-Item $wav -ErrorAction SilentlyContinue
  }
}

function Speak-Sapi {
  param([string]$Text)
  Add-Type -AssemblyName System.Speech
  $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
  # Prefer an installed Japanese voice (e.g. Haruka) so JP text is read correctly;
  # otherwise fall through to whatever the default voice is.
  $jp = $synth.GetInstalledVoices() |
    Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -like 'ja*' } |
    Select-Object -First 1
  if ($jp) { $synth.SelectVoice($jp.VoiceInfo.Name) }
  $synth.Speak($Text)
}

$rc = 0
try {
  Speak-Voicevox -Text $msg -Speaker $Speaker -BaseUrl $VoicevoxUrl -TimeoutSec $TimeoutSec
} catch {
  try { Speak-Sapi -Text $msg } catch { $rc = 1 }
}
try { [IO.File]::WriteAllText($lastEndFile, [string](Get-UnixNow)) } catch { }
$mutex.ReleaseMutex()
exit $rc
