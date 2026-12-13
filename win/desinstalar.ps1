# Remove o Zen do Windows: tira o bloqueio do hosts, o serviço, o app, o "abrir junto com o Windows"
# e a entrada em Aplicativos. O histórico em %LOCALAPPDATA%\Zen fica guardado (apague na mão se quiser).
param([string]$Fase = 'usuario', [string]$Log = '')
$ErrorActionPreference = 'Stop'
$Destino = Join-Path $env:ProgramFiles 'Zen'
$Servico = 'Zen'

function EhAdmin {
  $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# tira só o bloco do Zen (direto, como admin: o "off" do serviço exige o pedido e a espera de 60 s)
function TirarBloco {
  $h = Join-Path $env:WINDIR 'System32\drivers\etc\hosts'
  if (-not (Test-Path $h)) { return }
  $texto = [IO.File]::ReadAllText($h)
  if ($texto -notmatch '(?m)^\s*# >>> zen\s*$') { return }
  $saida = New-Object System.Collections.Generic.List[string]
  $dentro = $false
  foreach ($linha in ($texto -replace "`r`n", "`n").Split("`n")) {
    $s = $linha.Trim()
    if ($s -eq '# >>> zen') { $dentro = $true; continue }
    if ($dentro) {
      if ($s -eq '# <<< zen') { $dentro = $false; continue }
      if ($s -eq '' -or $s.StartsWith('0.0.0.0 ') -or $s.StartsWith(':: ') -or $s.StartsWith('# zen pedido ')) { continue }
      $dentro = $false
    }
    $saida.Add($linha)
  }
  while ($saida.Count -gt 0 -and $saida[$saida.Count - 1].Trim() -eq '') { $saida.RemoveAt($saida.Count - 1) }
  $novo = ($saida -join "`r`n") + "`r`n"
  $attrs = [IO.File]::GetAttributes($h)
  if ($attrs -band [IO.FileAttributes]::ReadOnly) { [IO.File]::SetAttributes($h, $attrs -band -bnot [IO.FileAttributes]::ReadOnly) }
  [IO.File]::WriteAllText($h, $novo, (New-Object Text.UTF8Encoding $false))
  if ($attrs -band [IO.FileAttributes]::ReadOnly) { [IO.File]::SetAttributes($h, $attrs) }
  & ipconfig.exe /flushdns | Out-Null
}

function FaseAdmin {
  Write-Host "→ serviço"
  $s = Get-Service -Name $Servico -ErrorAction SilentlyContinue
  if ($s) {
    if ($s.Status -ne 'Stopped') { Stop-Service -Name $Servico -Force; $s.WaitForStatus('Stopped', '00:00:20') }
    & sc.exe delete $Servico | Out-Null
  }
  Write-Host "→ tirando o bloqueio do hosts"
  TirarBloco
  Write-Host "→ app e entrada em Aplicativos"
  Get-Process -Name Zen -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  if (Test-Path $Destino) { Remove-Item -Recurse -Force $Destino }
  Remove-Item -Force -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Zen' -ErrorAction SilentlyContinue
}

if ($Fase -eq 'admin') {
  try { FaseAdmin *>&1 | Tee-Object -FilePath $Log; exit 0 }
  catch { "ERRO: $($_.Exception.Message)" | Add-Content -Path $Log; exit 1 }
}

Write-Host "→ fechando o Zen e tirando do 'abrir junto com o Windows'"
Get-Process -Name Zen -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Zen' -ErrorAction SilentlyContinue

if (EhAdmin) { FaseAdmin }
else {
  # roda a parte de admin a partir de uma cópia no TEMP: o script pode estar dentro do Program Files que vai sumir
  $copia = Join-Path $env:TEMP ("zen-desinstalar-" + [Guid]::NewGuid().ToString('N') + ".ps1")
  Copy-Item -Force $PSCommandPath $copia
  $log = "$copia.log"
  try { $p = Start-Process -FilePath powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$copia`" -Fase admin -Log `"$log`"" -Verb RunAs -Wait -PassThru -WindowStyle Hidden }
  catch { Write-Host "Sem a permissão de administrador não dá pra tirar o serviço nem o bloqueio."; exit 1 }
  if (Test-Path $log) { Get-Content $log | Write-Host; Remove-Item -Force $log }
  Remove-Item -Force $copia -ErrorAction SilentlyContinue
  if ($p.ExitCode -ne 0) { Write-Host "A parte de administrador falhou. Veja as linhas acima."; exit 1 }
}

Write-Host ""
Write-Host "Pronto. O histórico do foco ficou em $env:LOCALAPPDATA\Zen (apague a pasta se quiser)."
