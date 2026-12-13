# Compila o Zen do Windows com o csc.exe que já vem no Windows (.NET Framework 4.8), sem instalar nada.
# Uso: powershell -ExecutionPolicy Bypass -File win\build.ps1 [pasta-de-saida] [-Testes]
# Só chama executáveis (nada de Add-Type): funciona mesmo com o PowerShell em modo restrito.
param([string]$Saida = (Join-Path $PSScriptRoot 'saida'), [switch]$Testes)
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw "Não achei o compilador do .NET Framework 4.8 em $env:WINDIR\Microsoft.NET" }
New-Item -ItemType Directory -Force -Path $Saida | Out-Null
$f = Join-Path $PSScriptRoot 'Fontes'
$icone = Join-Path $PSScriptRoot 'zen.ico'
$refs = @('/r:System.Core.dll', '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll', '/r:System.Web.Extensions.dll', '/r:System.ServiceProcess.dll')
$app = @('App.cs', 'Painel.cs', 'Controle.cs', 'Sistema.cs', 'Nucleo.cs', 'Flor.cs', 'Ajudante.cs', 'Servico.cs') | ForEach-Object { Join-Path $f $_ }

function Compilar($nome, $args2) {
  Write-Host "→ compilando $nome"
  & $csc /nologo /optimize+ /warn:4 /platform:anycpu /codepage:65001 @args2
  if ($LASTEXITCODE -ne 0) { throw "o compilador falhou em $nome ($LASTEXITCODE)" }
}
Compilar 'o ajudante' (@('/target:exe', "/out:$(Join-Path $Saida 'zen-hosts.exe')", '/r:System.Core.dll', (Join-Path $f 'Ajudante.cs')))
Compilar 'o serviço' (@('/target:exe', '/main:Zen.Servico', "/out:$(Join-Path $Saida 'ZenServico.exe')", '/r:System.Core.dll', '/r:System.ServiceProcess.dll', (Join-Path $f 'Servico.cs'), (Join-Path $f 'Ajudante.cs')))
Compilar 'o app' (@('/target:winexe', '/main:Zen.App', "/win32icon:$icone", "/out:$(Join-Path $Saida 'Zen.exe')") + $refs + $app)
if ($Testes) {
  Compilar 'o autoteste' (@('/target:exe', '/main:Zen.Autoteste', "/out:$(Join-Path $Saida 'ZenAutoteste.exe')") + $refs + $app + @(Join-Path $f 'Autoteste.cs'))
}
Write-Host "→ pronto em $Saida"
