# Desligar um usuário no Entra ID

Script em PowerShell para quando alguém sai da empresa. Bloqueia a conta, encerra as sessões, tira dos grupos e das licenças, confere tudo e grava um relatório.

## Usar

Primeiro veja o que seria feito, sem mudar nada:

```powershell
./Desligar-Usuario.ps1 -Usuario ana@exemplo.com -WhatIf
```

Depois rode de verdade. Ele pede confirmação:

```powershell
./Desligar-Usuario.ps1 -Usuario ana@exemplo.com
```

Precisa do PowerShell 7.2 ou mais novo e do módulo `Microsoft.Graph`. Teste antes em uma conta de teste.

## Decisões

| Decisão | Motivo |
| --- | --- |
| Bloqueia antes de encerrar as sessões | Na ordem contrária, a pessoa conseguiria entrar de novo |
| Lê a conta de novo no fim | "O comando não deu erro" não prova que o acesso saiu |
| Uma falha não para os outros passos | O pior caso é parar no meio com acesso aberto |
| Pula grupos dinâmicos | A regra do grupo decide quem entra. Remover na mão dá erro |
| Rodar de novo não repete o que já foi feito | Dá para corrigir uma permissão e continuar |
| Não apaga a conta | Apagar é outra decisão, com outro prazo |

## O que ele não faz

- Não trata grupos sincronizados do Active Directory local, nem os do Exchange. Eles aparecem como falha no relatório.
- Licença que vem de um grupo sai quando a pessoa sai do grupo, e isso pode demorar. O relatório avisa se ainda houver licença.
- Não mexe em e-mail, arquivos nem no notebook.

## Testes

Rodam sem internet, com um Entra ID de mentira. O script ainda não foi testado aqui contra um ambiente real.

```powershell
./testes/Testar.ps1
```

## In English

PowerShell script that offboards a Microsoft Entra ID user: blocks sign-in, revokes sessions, removes groups and licenses, then reads everything back and writes a CSV report. Supports `-WhatIf`.

Feito com apoio do Claude.
