# Instala o Zen no Windows (beta): compila aqui mesmo com o compilador que já vem no Windows,
# instala o serviço que escreve no hosts e liga o "abrir junto com o Windows".
# Rodar pelo instalar.cmd (na pasta do projeto). Pede permissão de administrador uma vez.
param([string]$Fase = 'usuario', [string]$Sid = '', [string]$Origem = '', [switch]$SemAbrir)
$ErrorActionPreference = 'Stop'
$Raiz = Split-Path -Parent $PSScriptRoot
$Destino = Join-Path $env:ProgramFiles 'Zen'
$Servico = 'Zen'
$Chave = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Zen'

function EhAdmin {
  $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ---------- parte do administrador: serviço, Program Files, entrada em "Aplicativos" ----------
function FaseAdmin([string]$sid, [string]$origem) {
  Write-Host "→ parando a versão anterior (se tiver)"
  $s = Get-Service -Name $Servico -ErrorAction SilentlyContinue
  if ($s -and $s.Status -ne 'Stopped') { Stop-Service -Name $Servico -Force; $s.WaitForStatus('Stopped', '00:00:20') }
  Get-Process -Name Zen -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500

  Write-Host "→ copiando pra $Destino"
  New-Item -ItemType Directory -Force -Path $Destino | Out-Null
  foreach ($a in 'Zen.exe', 'ZenServico.exe', 'zen-hosts.exe') { Copy-Item -Force (Join-Path $origem $a) (Join-Path $Destino $a) }
  Copy-Item -Force (Join-Path $PSScriptRoot 'desinstalar.ps1') (Join-Path $Destino 'desinstalar.ps1')

  Write-Host "→ serviço do Zen (o único que escreve no hosts; só você fala com ele)"
  # cmdlet e registro, não sc.exe: o PowerShell 5.1 engole as aspas do caminho com espaço ao chamar programa
  $bin = "`"$Destino\ZenServico.exe`" $sid"
  $descricao = "Zen: tranca os sites que distraem (bloco do Zen no hosts) enquanto o Modo Code está ligado."
  if (Get-Service -Name $Servico -ErrorAction SilentlyContinue) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$Servico" -Name ImagePath -Value $bin
    Set-Service -Name $Servico -StartupType Automatic
  } else {
    New-Service -Name $Servico -BinaryPathName $bin -DisplayName 'Zen' -Description $descricao -StartupType Automatic | Out-Null
  }
  & sc.exe failure $Servico reset= 86400 actions= restart/5000/restart/5000/restart/30000 | Out-Null
  Start-Service -Name $Servico
  (Get-Service -Name $Servico).WaitForStatus('Running', '00:00:15')

  # aparece em Configurações → Aplicativos, com o desinstalar que mora no Program Files
  New-Item -Force -Path $Chave | Out-Null
  Set-ItemProperty -Path $Chave -Name DisplayName -Value 'Zen (beta)'
  Set-ItemProperty -Path $Chave -Name DisplayVersion -Value '0.3.0-beta'
  Set-ItemProperty -Path $Chave -Name Publisher -Value 'Zen (open source)'
  Set-ItemProperty -Path $Chave -Name DisplayIcon -Value "$Destino\Zen.exe"
  Set-ItemProperty -Path $Chave -Name InstallLocation -Value $Destino
  Set-ItemProperty -Path $Chave -Name UninstallString -Value "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Destino\desinstalar.ps1`""
  Set-ItemProperty -Path $Chave -Name NoModify -Value 1 -Type DWord
  Set-ItemProperty -Path $Chave -Name NoRepair -Value 1 -Type DWord
}

if ($Fase -eq 'admin') {
  $log = Join-Path $Origem 'admin.log'
  try { FaseAdmin $Sid $Origem *>&1 | Tee-Object -FilePath $log; exit 0 }
  catch { "ERRO: $($_.Exception.Message)" | Add-Content -Path $log; exit 1 }
}

# ---------- parte do usuário ----------
Write-Host "Zen para Windows (beta)"
$v = [Environment]::OSVersion.Version
if ($v.Major -lt 10) { Write-Host "Precisa do Windows 10 ou 11."; exit 1 }

# Smart App Control em modo de bloqueio barra programa sem assinatura, inclusive o compilado aqui mesmo
$sac = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -Name VerifiedAndReputablePolicyState -ErrorAction SilentlyContinue).VerifiedAndReputablePolicyState
if ($sac -eq 1) {
  Write-Host ""
  Write-Host "O 'Controle inteligente de aplicativos' do Windows 11 está no modo de bloqueio."
  Write-Host "Nesse modo ele não deixa rodar programa sem assinatura paga, nem o que é compilado aqui mesmo,"
  Write-Host "e não dá pra liberar um app só. O Zen vai ganhar uma versão assinada; por enquanto, não dá pra instalar aqui."
  exit 1
}

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$tmp = Join-Path $env:TEMP ("zen-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
  Write-Host "→ compilando (com o compilador que já vem no Windows)"
  & (Join-Path $PSScriptRoot 'build.ps1') $tmp

  Write-Host "→ pedindo permissão de administrador (uma vez)"
  if (EhAdmin) {
    FaseAdmin $sid $tmp
  } else {
    $argumentos = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Fase admin -Sid $sid -Origem `"$tmp`""
    try { $p = Start-Process -FilePath powershell.exe -ArgumentList $argumentos -Verb RunAs -Wait -PassThru -WindowStyle Hidden }
    catch { Write-Host "Sem a permissão de administrador não dá pra instalar (o hosts é do sistema)."; exit 1 }
    if (Test-Path (Join-Path $tmp 'admin.log')) { Get-Content (Join-Path $tmp 'admin.log') | Write-Host }
    if ($p.ExitCode -ne 0) { Write-Host "A parte de administrador falhou. Veja as linhas acima."; exit 1 }
  }

  Write-Host "→ abrir junto com o Windows"
  # perfil novo pode não ter a chave ainda; New-Item -Force apagaria as entradas dos outros programas, então só cria se faltar
  $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  if (-not (Test-Path $run)) { New-Item -Path $run | Out-Null }
  Set-ItemProperty -Path $run -Name 'Zen' -Value "`"$Destino\Zen.exe`""
  if (-not $SemAbrir) { Start-Process -FilePath (Join-Path $Destino 'Zen.exe') }
}
finally {
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "Pronto. O Zen está perto do relógio."
Write-Host "  1. Não achou a florzinha? O Windows esconde ícone novo no ^ ao lado do relógio: arrasta ela pra barra."
Write-Host "  2. Clica nela e liga o Modo Code."
Write-Host "  3. Abas que já estavam abertas: recarrega. No Firefox com DNS seguro, fecha e abre ele."
