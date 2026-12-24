#!/usr/bin/env pwsh
# Testes sem internet: um Entra ID de mentira responde no lugar do verdadeiro.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot '..' 'Desligar-Usuario.ps1'
$falhas = 0

function Reset-Mundo {
    $global:M = @{
        Ativa = $true; Ordem = [System.Collections.Generic.List[string]]::new(); GrupoQueFalha = ''
        Licencas = @('sku-1'); Grupos = @(
            [pscustomobject]@{ Id = 'g1'; DisplayName = 'Financeiro'; GroupTypes = @() }
            [pscustomobject]@{ Id = 'g2'; DisplayName = 'Projetos'; GroupTypes = @() }
            [pscustomobject]@{ Id = 'g3'; DisplayName = 'Todos'; GroupTypes = @('DynamicMembership') })
    }
}
function global:Get-MgContext { $true }
function global:Get-MgUser { [pscustomobject]@{ Id = 'u1'; DisplayName = 'Ana Exemplo'; AccountEnabled = $M.Ativa
        AssignedLicenses = @($M.Licencas | ForEach-Object { [pscustomobject]@{ SkuId = $_ } }) } }
function global:Get-MgUserMemberOfAsGroup { $M.Grupos }
function global:Update-MgUser { $M.Ordem.Add('bloquear'); $M.Ativa = $false }
function global:Revoke-MgUserSignInSession { $M.Ordem.Add('sessoes'); $true }
function global:Remove-MgGroupMemberByRef { param($GroupId, $DirectoryObjectId)
    if ($GroupId -eq $M.GrupoQueFalha) { throw 'sem permissão' }
    $M.Ordem.Add("grupo $GroupId"); $M.Grupos = @($M.Grupos | Where-Object Id -NE $GroupId) }
function global:Set-MgUserLicense { $M.Ordem.Add('licencas'); $M.Licencas = @() }

function Test-Caso([string]$Nome, [scriptblock]$Caso) {
    Reset-Mundo
    $csv = Join-Path ([IO.Path]::GetTempPath()) "teste-$([guid]::NewGuid()).csv"
    try { & $Caso $csv; Write-Host "ok     $Nome" }
    catch { $script:falhas++; Write-Host "FALHOU $Nome : $($_.Exception.Message)" }
    finally { Remove-Item $csv -ErrorAction Ignore }
}
function Assert-Igual($Esperado, $Veio) { if ("$Esperado" -ne "$Veio") { throw "esperava '$Esperado', veio '$Veio'" } }

Test-Caso 'faz tudo na ordem certa e confere' { param($csv)
    & $script -Usuario ana@exemplo.com -Relatorio $csv -Confirm:$false *> $null
    Assert-Igual 'bloquear,sessoes,grupo g1,grupo g2,licencas' ($M.Ordem -join ',')
    Assert-Igual 'Feito' (Import-Csv $csv)[-1].Resultado
}
Test-Caso 'WhatIf não muda nada' { param($csv)
    & $script -Usuario ana@exemplo.com -Relatorio $csv -WhatIf *> $null
    Assert-Igual 0 $M.Ordem.Count
    Assert-Igual $false (Test-Path $csv)
}
Test-Caso 'uma falha não para o resto e aparece no relatório' { param($csv)
    $M.GrupoQueFalha = 'g1'
    & $script -Usuario ana@exemplo.com -Relatorio $csv -Confirm:$false *> $null
    Assert-Igual 1 $LASTEXITCODE
    Assert-Igual 'bloquear,sessoes,grupo g2,licencas' ($M.Ordem -join ',')
    Assert-Igual 'Ainda há: grupos' (Import-Csv $csv)[-1].Detalhe
}
Test-Caso 'rodar de novo não repete o que já foi feito' { param($csv)
    & $script -Usuario ana@exemplo.com -Relatorio $csv -Confirm:$false *> $null
    $M.Ordem.Clear()
    & $script -Usuario ana@exemplo.com -Relatorio $csv -Confirm:$false *> $null
    Assert-Igual 'sessoes' ($M.Ordem -join ',')
}
Test-Caso 'recusa e-mail inválido' { param($csv)
    $recusou = $false
    try { & $script -Usuario 'ana' -Relatorio $csv *> $null } catch { $recusou = $true }
    Assert-Igual $true $recusou
}
exit $falhas
