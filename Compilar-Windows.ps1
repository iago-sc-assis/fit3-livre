# Creates a NEW private repo only after explicit confirmation. No credentials stored by this script.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Run([scriptblock]$command) { & $command; if ($LASTEXITCODE -ne 0) { throw "Comando falhou: $LASTEXITCODE" } }
if (!(Get-Command git -ErrorAction SilentlyContinue) -or !(Get-Command gh -ErrorAction SilentlyContinue)) { throw 'Instale Git e GitHub CLI conforme README, depois abra novo terminal.' }
Run { gh auth status --hostname github.com }
if (Test-Path .git) { throw 'Esta pasta ja tem repositorio Git. Use o GitHub Actions existente ou extraia o ZIP novamente.' }
$repoName = 'fit3-livre-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
Write-Host "Sera criado repositorio PRIVADO $repoName; GitHub Actions consumira minutos da sua conta."
if ((Read-Host 'Confirme digitando SIM') -cne 'SIM') { Write-Host 'Cancelado.'; exit 0 }
Run { git init -b main }
# Local commit identity only; no change to global settings.
Run { git -c user.name='Fit3 Livre' -c user.email='fit3-livre@users.noreply.github.com' add . }
Run { git -c user.name='Fit3 Livre' -c user.email='fit3-livre@users.noreply.github.com' commit -m 'Fit3 Livre 0.1: prototipo aberto' }
Run { gh repo create $repoName --private --source . --remote origin --push }
Write-Host 'Aguardando execucao de compilacao...'
$runId = $null
for ($n=0; $n -lt 24 -and !$runId; $n++) {
    Start-Sleep -Seconds 5
    $json = gh run list --workflow build.yml --branch main --limit 1 --json databaseId 2>$null
    if ($LASTEXITCODE -eq 0 -and $json) { $items = @($json | ConvertFrom-Json); if ($items.Count -gt 0) { $runId = $items[0].databaseId } }
}
if (!$runId) { throw 'Nenhuma execucao localizada. Abra a aba Actions do repositorio e rode Compilar Fit3 Livre manualmente.' }
Run { gh run watch $runId --exit-status }
$dest = Join-Path $PSScriptRoot 'saida'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
Run { gh run download $runId --name Fit3Livre-ipa --dir $dest }
Write-Host "IPA produzido em $dest. Consulte o README para instalar pelo SideStore."
