# Converts a Godot movie (.avi: MJPEG + PCM) to .mp4 (H.264 + AAC) with the encoder built into Windows
# (Media Foundation, through the WinRT MediaTranscoder): nothing to install.
#   powershell -File tools/avi_to_mp4.ps1 <in.avi> [out.mp4] [-Mbps 12]
# Without out.mp4 it writes next to the input with the .mp4 extension.
param([Parameter(Mandatory = $true)][string]$In, [string]$Out = "", [int]$Mbps = 12)
$ErrorActionPreference = "Stop"
$In = (Resolve-Path $In).Path
if (-not $Out) { $Out = [IO.Path]::ChangeExtension($In, ".mp4") }
$Out = [IO.Path]::GetFullPath($Out)

Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Transcoding.MediaTranscoder, Windows.Media.Transcoding, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media.MediaProperties, ContentType = WindowsRuntime]

$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq "AsTask" -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTaskAction = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq "AsTask" -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' } | Select-Object -First 1
function Wait-Op($op, [Type]$type) {
    $task = $asTask.MakeGenericMethod($type).Invoke($null, @($op))
    $task.Wait(-1) | Out-Null
    $task.Result
}

$src = Wait-Op ([Windows.Storage.StorageFile]::GetFileFromPathAsync($In)) ([Windows.Storage.StorageFile])
$dir = Wait-Op ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync((Split-Path $Out))) ([Windows.Storage.StorageFolder])
$dst = Wait-Op ($dir.CreateFileAsync((Split-Path $Out -Leaf), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])

# Same size and frame rate as the source, H.264 at $Mbps, AAC 192 kbps.
$info = Wait-Op ([Windows.Media.MediaProperties.MediaEncodingProfile]::CreateFromFileAsync($src)) ([Windows.Media.MediaProperties.MediaEncodingProfile])
$profile = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp4([Windows.Media.MediaProperties.VideoEncodingQuality]::HD1080p)
$profile.Video.Width = $info.Video.Width
$profile.Video.Height = $info.Video.Height
$profile.Video.FrameRate.Numerator = $info.Video.FrameRate.Numerator
$profile.Video.FrameRate.Denominator = $info.Video.FrameRate.Denominator
$profile.Video.Bitrate = [uint32]($Mbps * 1000000)
$profile.Audio.Bitrate = 192000

$tc = New-Object Windows.Media.Transcoding.MediaTranscoder
$prep = Wait-Op ($tc.PrepareFileTranscodeAsync($src, $dst, $profile)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
if (-not $prep.CanTranscode) { throw "Can't convert: $($prep.FailureReason)" }
$task = $asTaskAction.MakeGenericMethod([double]).Invoke($null, @($prep.TranscodeAsync()))
$task.Wait(-1) | Out-Null
"mp4: $Out ($([math]::Round((Get-Item $Out).Length / 1MB, 1)) MB)"
