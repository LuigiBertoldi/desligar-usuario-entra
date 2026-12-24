<#
.SYNOPSIS
  Desliga um usuário no Microsoft Entra ID, passo a passo, e confere o resultado.

.DESCRIPTION
  Ordem: bloqueia a entrada, encerra as sessões, tira dos grupos e tira as
  licenças. No fim, lê tudo de novo e grava um relatório em CSV.
  Se um passo falhar, os outros continuam e a falha aparece no relatório.
  Pode rodar de novo: o que já foi feito não é repetido.

.EXAMPLE
  ./Desligar-Usuario.ps1 -Usuario ana@exemplo.com -WhatIf
  Mostra o que seria feito, sem mudar nada.

.EXAMPLE
  ./Desligar-Usuario.ps1 -Usuario ana@exemplo.com
  Pede confirmação antes de mudar.
#>
#Requires -Version 7.2
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[^@\s]+@[^@\s]+\.[^@\s]+$')]
    [string]$Usuario,

    [string]$Relatorio = (Join-Path $PWD "desligamento-$(Get-Date -Format yyyyMMdd-HHmmss).csv")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$linhas = [System.Collections.Generic.List[object]]::new()

function Add-Linha([string]$Passo, [string]$Resultado, [string]$Detalhe = '') {
    $linhas.Add([pscustomobject]@{
            Hora = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'; Usuario = $Usuario
            Passo = $Passo; Resultado = $Resultado; Detalhe = $Detalhe
        })
}

function Invoke-Passo([string]$Passo, [scriptblock]$Acao) {
    try {
        & $Acao
        Add-Linha $Passo 'Feito'
    }
    catch {
        Add-Linha $Passo 'Falhou' $_.Exception.Message
        Write-Warning "$Passo falhou: $($_.Exception.Message)"
    }
}

if (-not (Get-MgContext)) {
    Connect-MgGraph -NoWelcome -Scopes 'User.ReadWrite.All', 'User.EnableDisableAccount.All',
        'User.RevokeSessions.All', 'GroupMember.ReadWrite.All', 'LicenseAssignment.ReadWrite.All'
}

$campos = 'Id', 'DisplayName', 'AccountEnabled', 'AssignedLicenses'
$conta = Get-MgUser -UserId $Usuario -Property $campos

# Grupo dinâmico sai sozinho pela regra. Tentar remover na mão dá erro.
function Get-GrupoManual {
    Get-MgUserMemberOfAsGroup -UserId $conta.Id -All -Property Id, DisplayName, GroupTypes |
        Where-Object { $_.GroupTypes -notcontains 'DynamicMembership' }
}
$grupos = @(Get-GrupoManual)
$licencas = @($conta.AssignedLicenses | ForEach-Object { $_.SkuId })

Write-Host "Conta: $($conta.DisplayName)"
Write-Host "Grupos: $($grupos.Count). Licenças: $($licencas.Count)."

if (-not $PSCmdlet.ShouldProcess($Usuario, 'Bloquear, encerrar sessões, tirar grupos e licenças')) { return }

if ($conta.AccountEnabled) {
    Invoke-Passo 'Bloquear entrada' { Update-MgUser -UserId $conta.Id -AccountEnabled:$false }
}
else { Add-Linha 'Bloquear entrada' 'Já estava feito' }

# Vem depois do bloqueio. Antes, a pessoa conseguiria entrar de novo.
Invoke-Passo 'Encerrar sessões' { $null = Revoke-MgUserSignInSession -UserId $conta.Id }

foreach ($grupo in $grupos) {
    Invoke-Passo "Tirar do grupo $($grupo.DisplayName)" {
        Remove-MgGroupMemberByRef -GroupId $grupo.Id -DirectoryObjectId $conta.Id
    }
}

if ($licencas.Count) {
    Invoke-Passo 'Tirar licenças' {
        $null = Set-MgUserLicense -UserId $conta.Id -AddLicenses @() -RemoveLicenses $licencas
    }
}

# Conferência: não confia no "deu certo" de cada comando.
$depois = Get-MgUser -UserId $conta.Id -Property $campos
$sobrou = @(
    if ($depois.AccountEnabled) { 'conta ativa' }
    if (@(Get-GrupoManual).Count) { 'grupos' }
    if (@($depois.AssignedLicenses).Count) { 'licenças' }
)
if ($sobrou.Count) { Add-Linha 'Conferir' 'Falhou' "Ainda há: $($sobrou -join ', ')" }
else { Add-Linha 'Conferir' 'Feito' }

$linhas | Export-Csv -Path $Relatorio -Encoding utf8BOM -NoTypeInformation
Write-Host "Relatório: $Relatorio"

if ($linhas.Resultado -contains 'Falhou') {
    Write-Error 'O desligamento não terminou. Veja o relatório.' -ErrorAction Continue
    exit 1
}
Write-Host 'Desligamento concluído e conferido.'
