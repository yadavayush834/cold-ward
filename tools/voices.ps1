# Speaks every line of assets/lines.json with the voices built into Windows and saves them raw. tools/sounds.py (job "speech") then puts them through the radio, the loudspeakers or a mask.
param([string]$lines, [string]$out)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Wait-Op($op, $type) { $t = $asTask.MakeGenericMethod($type).Invoke($null, @($op)); $null = $t.Wait(-1); $t.Result }
$s = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$all = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
$null = New-Item -ItemType Directory -Force $out
# rate, pitch
$how = @{ m = '-13%', '-9%'; p = '-10%', '-5%'; c = '+4%', '+0%'; d = '-5%', '+0%'; c2 = '+22%', '+16%'; c5 = '+18%', '+12%'; c0 = '-8%', '-3%'; c6 = '-4%', '+8%'; m06 = '+18%', '+6%'; m24 = '+16%', '+5%'; m26 = '-22%', '-12%'; d1 = '+2%', '+5%'; d4 = '-14%', '-2%' }
$j = Get-Content -Raw -Encoding UTF8 $lines | ConvertFrom-Json
foreach ($p in $j.PSObject.Properties) {
  $id = $p.Name; $kind = $id.Substring(0, 1); $text = [System.Security.SecurityElement]::Escape($p.Value[1]).Replace('...', '<break time="350ms"/>')
  $who = if ($p.Value.Count -gt 2) { $p.Value[2] } elseif ($kind -eq 'p') { 'david' } else { 'zira' }
  $v = $all | Where-Object { $_.DisplayName -match $who } | Select-Object -First 1
  if (-not $v) { Write-Output "no voice $who"; $v = $all[0] }
  $s.Voice = $v; $h = if ($how.ContainsKey($id)) { $how[$id] } else { $how[$kind] }
  $x = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'><prosody rate='$($h[0])' pitch='$($h[1])'>$text</prosody></speak>"
  $st = Wait-Op ($s.SynthesizeSsmlToStreamAsync($x)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
  $r = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($st.GetInputStreamAt(0)); $m = New-Object System.IO.MemoryStream; $r.CopyTo($m)
  [System.IO.File]::WriteAllBytes((Join-Path $out "$id.wav"), $m.ToArray())
}
Write-Output "spoke $(@($j.PSObject.Properties).Count) lines with $(($all | ForEach-Object DisplayName) -join ', ')"
