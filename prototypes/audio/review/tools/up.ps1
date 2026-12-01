# Upload one local file into the attachment input of a preview tab (Gemini chat).
# usage: up.ps1 <tabId> <file relative to prototypes/audio> [<tabId> <file> ...]
param([Parameter(ValueFromRemainingArguments=$true)]$Args2)
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
for ($i = 0; $i -lt $Args2.Count; $i += 2) {
  $tab = $Args2[$i]; $file = Join-Path $root $Args2[$i+1]
  $j = @{action='upload'; locator='input[type="file"] >> nth=1'; paths=@($file); tabId=$tab; timeoutMs=10000} | ConvertTo-Json -Compress
  $r = $j | & $env:T3_ACP_MCP_CALL preview_act -
  if ($r -match '"isError":true') { "$tab ERR: " + $r.Substring(0, [Math]::Min(200, $r.Length)) } else { "$tab ok" }
}


