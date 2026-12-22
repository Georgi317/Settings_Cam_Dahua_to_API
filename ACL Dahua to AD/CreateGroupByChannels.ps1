<#
CreateGroupByChannels.ps1  (v5.3)

Создаёт OU-структуру в AD по каналам Dahua NVR.

Базовый путь: OU=Dahua,OU=NVR,OU=Группы,<домен>
Внутри — подпапка с именем регистратора (имя устройства или -Alias).
#
# Изменения v5.3:
#  - в OU=Sys создаётся по одной группе на каждое системное право устройства:
#    DAH-<алиас>-SYS-<Право> с описанием dahua://<алиас>/sys@<Право>;
#  - каждое право выдаётся отдельно — составом групп в AD;
#  - FullAdmin больше не создаётся: «все права сразу» противоречит схеме
#    выдачи по одному (старый формат sys;right=full синхронизатор ещё понимает).

Реквизиты регистраторов задаются в секции $NvrList ниже.
Пароль в файле хранится открытым текстом — ограничьте доступ к файлу.

Usage:
  .\CreateGroupByChannels.ps1                          # меню выбора NVR, dry-run
  .\CreateGroupByChannels.ps1 -Nvr NVR2-MP1            # dry-run по одному
  .\CreateGroupByChannels.ps1 -Nvr NVR2-MP1 -Apply     # создать
  .\CreateGroupByChannels.ps1 -Nvr 33.11               # по части IP
  .\CreateGroupByChannels.ps1 -All                     # все из списка, dry-run
  .\CreateGroupByChannels.ps1 -All -Apply              # все из списка, создать
#>

param(
    [string]$Nvr,
    [string]$Alias,
    [switch]$All,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'

# ================= Реквизиты регистраторов =================
$NvrList = @(
    [pscustomobject]@{ Name = 'MP1-NVR1'; Uri = 'http://192.168.33.10'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP1-NVR2'; Uri = 'http://192.168.33.11'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP1-NVR3'; Uri = 'http://192.168.33.12'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP2-NVR1'; Uri = 'http://192.168.34.10'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP2-NVR2'; Uri = 'http://192.168.34.11'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP2Parking-NVR3'; Uri = 'http://192.168.34.12'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'MP2Parking-NVR4'; Uri = 'http://192.168.34.13'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'NSN109-3-NVR1'; Uri = 'http://192.168.3.40'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'NSN109-3-NVR2'; Uri = 'http://192.168.3.41'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'NSN109-4-NVR1'; Uri = 'http://192.168.4.20'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'NSN109-4-NVR2'; Uri = 'http://192.168.4.21'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'NSN109-4-NVR3'; Uri = 'http://192.168.4.22'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'PHK-NVR2'; Uri = 'http://192.168.10.11'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'PHK-NVR3'; Uri = 'http://192.168.10.12'; User = 'admin'; Pass = 'sk10registr@tor';}
    [pscustomobject]@{ Name = 'KSM-NVR2'; Uri = 'http://10.2.6.131'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'KSM-NVR3'; Uri = 'http://10.2.6.132'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'KTL-NVR1'; Uri = 'http://10.2.2.130'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'KTL-NVR2'; Uri = 'http://10.2.2.131'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'KTL-NVR3'; Uri = 'http://10.2.2.132'; User = 'admin'; Pass = 'SK10-Reg-1998';}
    [pscustomobject]@{ Name = 'ERN10-NVR1'; Uri = 'http://10.2.17.130'; User = 'zbx'; Pass = 'h3pQ973W-v';}
    [pscustomobject]@{ Name = 'LNK-NVR2'; Uri = 'http://192.168.0.103'; User = 'admin'; Pass = 'SK10reg$12' }
    # Новые регистраторы добавляйте сюда по образцу:
    # [pscustomobject]@{ Name = 'NVR4-...'; Uri = 'http://192.168.34.10'; User = 'admin'; Pass = '...'; Alias = '' }
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $scriptDir 'DahuaModule.psm1') -Force
Import-Module ActiveDirectory -ErrorAction Stop

function Get-AdSafeName([string]$s) {
    $s = ($s -replace '[\\/:;|=\+\*\?<>"{}\[\],]', '-').Trim()
    if ($s.Length -gt 60) { $s = $s.Substring(0, 60) }
    return $s
}

function Get-AdParentDn([string]$Dn) {
    $i = $Dn.IndexOf(',')
    if ($i -lt 0) { throw "Invalid DN: $Dn" }
    return $Dn.Substring($i + 1)
}

function Test-AdObjectExists([string]$Identity) {
    try { Get-ADObject -Identity $Identity | Out-Null; return $true } catch { return $false }
}

# ================= Выбор регистратора =================
$targets = @()
if ($All) {
    $targets = $NvrList
} elseif ($Nvr) {
    $n = $Nvr.Trim()
    $targets = @($NvrList | Where-Object { $_.Name -eq $n -or $_.Uri -match [regex]::Escape($n) })
    if ($targets.Count -eq 0) {
        throw "Не найден регистратор по запросу '$Nvr'. Доступные: $($NvrList.Name -join ', ')"
    }
} else {
    Write-Host 'Выберите регистратор:' -ForegroundColor Cyan
    for ($i = 0; $i -lt $NvrList.Count; $i++) {
        Write-Host ("  [{0}] {1,-12} {2}" -f ($i + 1), $NvrList[$i].Name, $NvrList[$i].Uri)
    }
    Write-Host ("  [A] Все ({0} шт.)" -f $NvrList.Count)
    $choice = Read-Host 'Номер (или A)'
    if ($choice -match '^[AaАа]$') {
        $targets = $NvrList
    } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $NvrList.Count) {
        $targets = @($NvrList[[int]$choice - 1])
    } else {
        throw 'Некорректный выбор.'
    }
}

# ================= Базовая OU =================
$domainDN = (Get-ADDomain).DistinguishedName
$ouBase   = "OU=Dahua,OU=NVR,OU=Группы,$domainDN"
if (-not (Test-AdObjectExists $ouBase)) {
    throw "Не найдена базовая OU: $ouBase — создайте её в ADUC или поправьте путь в скрипте."
}

foreach ($target in $targets) {
    Write-Host ''
    Write-Host ('=' * 70) -ForegroundColor DarkCyan
    try {
        $NvrUri  = $target.Uri
        $NvrUser = $target.User
        $NvrPass = $target.Pass

        Write-Host ('=' * 70)
        Write-Host "Dahua NVR: $NvrUri"
        Write-Host ('=' * 70)

        # ================= Подключение к NVR =================
        $session = New-DahuaSession -Uri $NvrUri -User $NvrUser -Pass $NvrPass

        # --- алиас ---
        if ($Alias) {
            $deviceName = $Alias
        } elseif ($target.Alias) {
            $deviceName = $target.Alias
        } else {
            $deviceName = $null
            foreach ($act in @('getDeviceName', 'getMachineName')) {
                try {
                    $r = Invoke-Dahua -Session $session -Path "/cgi-bin/magicBox.cgi?action=$act"
                    if ($r.Status -eq 200 -and -not [string]::IsNullOrWhiteSpace($r.Body)) {
                        $line = ($r.Body -split "`r?`n")[0].Trim()
                        if ($line -match '^[^=]+=(.*)$') { $deviceName = $Matches[1].Trim() }
                        else { $deviceName = $line }
                        if ($deviceName) { break }
                    }
                } catch { }
            }
            if (-not $deviceName) { throw "Не удалось прочитать имя устройства с NVR. Укажите имя OU ключом -Alias или в поле Alias в \$NvrList." }
        }
        $ouAliasName = Get-AdSafeName $deviceName
        if (-not $ouAliasName) { throw 'Имя OU пустое после очистки. Задайте его ключом -Alias.' }
        Write-Host "Имя OU (алиас): $ouAliasName" -ForegroundColor Cyan

        # ================= Каналы =================
        $r = Invoke-Dahua -Session $session -Path '/cgi-bin/configManager.cgi?action=getConfig&name=ChannelTitle'
        if ($r.Status -ne 200) { throw "ChannelTitle: HTTP $($r.Status) — $($r.Body)" }

        $channels = @{}
        foreach ($line in ($r.Body -split "`r?`n")) {
            if ($line -match '^table\.ChannelTitle\[(\d+)\]\.Name=(.*)$') {
                $num  = [int]$Matches[1] + 1
                $name = $Matches[2].Trim()
                if ($name) { $channels[$num] = $name }
            }
        }
        if ($channels.Count -eq 0) { throw 'В ответе ChannelTitle не найдено ни одного канала.' }
        Write-Host "Каналов получено: $($channels.Count)"

        # ================= Каталог прав устройства =================
        $catalog = Get-DahuaAuthorityCatalog -Session $session
        Write-Host "Прав в каталоге устройства: $(@($catalog).Count)"

        # ================= План =================
        $ouAlias = "OU=$ouAliasName,$ouBase"
        $ouCh    = "OU=Channels,$ouAlias"
        $ouRi    = "OU=Rights,$ouAlias"
        $ouSy    = "OU=Sys,$ouAlias"

        $plan = New-Object System.Collections.Generic.List[object]
        $plan.Add([pscustomobject]@{ Kind='OU'; Name=$ouAliasName; Path=$ouBase;   Dn=$ouAlias; Desc="Dahua NVR $NvrUri" })
        $plan.Add([pscustomobject]@{ Kind='OU'; Name='Channels';   Path=$ouAlias;  Dn=$ouCh;    Desc='' })
        $plan.Add([pscustomobject]@{ Kind='OU'; Name='Rights';     Path=$ouAlias;  Dn=$ouRi;    Desc='' })
        $plan.Add([pscustomobject]@{ Kind='OU'; Name='Sys';        Path=$ouAlias;  Dn=$ouSy;    Desc='' })

        foreach ($num in ($channels.Keys | Sort-Object)) {
            $gName = "DAH-$ouAliasName-$('{0:d2}' -f $num)-$(Get-AdSafeName $channels[$num])"
            $plan.Add([pscustomobject]@{
                Kind = 'Group'
                Name = $gName
                Path = $ouCh
                Dn   = "CN=$gName,$ouCh"
                Desc = "dahua://$ouAliasName/channels/$('{0:d2}' -f $num)"
            })
        }

        $plan.Add([pscustomobject]@{ Kind='Group'; Name="DAH-$ouAliasName-PTZ";       Path=$ouRi; Dn="CN=DAH-$ouAliasName-PTZ,$ouRi";       Desc="dahua://$ouAliasName/channels/all;right=PTZControl" })
        $plan.Add([pscustomobject]@{ Kind='Group'; Name="DAH-$ouAliasName-Backup";    Path=$ouRi; Dn="CN=DAH-$ouAliasName-Backup,$ouRi";    Desc="dahua://$ouAliasName/channels/all;right=AuthBackup" })

        # v5.3: по одной группе на каждое системное право — права выдаются
        # по отдельности, составом групп в AD. Каталог = только реально
        # существующие права; канальные (с номером) отфильтрованы.
        $sysRights = @(@($catalog) | Where-Object { $_ -notmatch '^(Monitor|Replay|Voice|PTZControl|AudioTalk)_\d+$' } | Sort-Object -Unique)
        if (@($sysRights).Count -eq 0) {
            Write-Host 'Каталог системных прав пуст — sys-группы не запланированы' -ForegroundColor Yellow
        }
        foreach ($sr in $sysRights) {
            $gName = "DAH-$ouAliasName-SYS-$sr"
            $plan.Add([pscustomobject]@{
                Kind = 'Group'
                Name = $gName
                Path = $ouSy
                Dn   = "CN=$gName,$ouSy"
                Desc = "dahua://$ouAliasName/sys@$sr"
            })
        }

        # ================= Вывод плана =================
        Write-Host ''
        Write-Host 'План (dry-run: только показывает. -Apply — создаёт):' -ForegroundColor Yellow
        foreach ($p in $plan) {
            $mark = if (Test-AdObjectExists $p.Dn) { '[OK]   ' } else { '[DRY]  ' }
            if ($p.Kind -eq 'OU') {
                Write-Host "$mark OU  $($p.Dn)  $($p.Desc)"
            } else {
                Write-Host "$mark GRP $($p.Dn)  ->  $($p.Desc)"
            }
        }
        Write-Host ''

        if (-not $Apply) {
            Write-Host 'Dry-run: ничего не создано. Запустите ещё раз с -Apply.' -ForegroundColor Yellow
            continue
        }

        # ================= Apply =================
        foreach ($p in $plan) {
            if (Test-AdObjectExists $p.Dn) { Write-Host "[OK]     $($p.Dn)"; continue }
            try {
                if ($p.Kind -eq 'OU') {
                    New-ADObject -Name $p.Name -Type organizationalUnit -Path $p.Path -Description $p.Desc -ProtectedFromAccidentalDeletion:$false | Out-Null
                } else {
                    New-ADGroup -Name $p.Name -GroupScope Global -GroupCategory Security -Path $p.Path -Description $p.Desc | Out-Null
                }
                Write-Host "[CREATE] $($p.Dn)" -ForegroundColor Green
            } catch {
                Write-Host "[ERROR]  $($p.Dn): $($_.Exception.Message)" -ForegroundColor Red
            }
        }

        Write-Host ''
        Write-Host "Готово: $ouAliasName." -ForegroundColor Green
    } catch {
        Write-Host "[FAIL]   $($target.Name) ($($target.Uri)): $($_.Exception.Message)" -ForegroundColor Red
        continue
    }
}

Write-Host ''
Write-Host 'Обработка завершена.' -ForegroundColor Green
