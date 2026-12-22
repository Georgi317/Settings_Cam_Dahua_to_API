
param(
    [string[]]$NvrUri,
    [string]$Nvr,
    [string]$NvrUser,
    [string]$NvrPass,
    [string]$NvrAlias,   # если задан — обрабатываются только группы этого алиаса
    [string]$OuBase,     # по умолчанию OU=Dahua,OU=NVR,OU=Группы,<домен>
    [switch]$Apply,
    [switch]$DeleteOrphans,
    [switch]$NoVoice,

    # --- Пароль создаваемых учёток (v4.2) ---
    # По умолчанию пароль генерируется для каждой учётки отдельно.
    # -UserPassword '...' — один пароль для всех учёток, созданных этим запуском;
    # -AskPassword        — спросить пароль интерактивно (один раз, скрытым вводом).
    # В dry-run ничего не спрашивается — параметры работают только с -Apply.
    [string]$UserPassword = '',
    [switch]$AskPassword,

    # --- SMTP: письмо с реквизитами созданных учёток (порт 25, как в trassir-версии) ---
    [string]$SmtpServer = '',
    [int]$SmtpPort = 25,
    [string]$MailFrom = '',
    [string[]]$MailTo = @(),
    [string]$MailSubjectPrefix = '[Dahua NVR]'
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'DahuaModule.psm1') -ErrorAction Stop -Force
Import-Module ActiveDirectory -ErrorAction Stop

# ---------- Тень New-DahuaGroup: create с sys-правами, домерж через модуль ----------
# Прошивка SK10: addGroup требует cookie-сессии; при отказе 268959743
# Invoke-DahuaRpc (модуль, патченный) сам поднимает свежую cookie-сессию
# и повторяет запрос — вторых логинов вручную больше нигде нет.
function New-DahuaGroup {
    param($Session, [string]$Name, [string]$Memo = '', $AuthorityList = @())
    if (-not $Memo) { $Memo = $Name }
    $Memo = ([string]$Memo) -replace ':', ''
    $all     = @($AuthorityList | Where-Object { $_ })
    $all     = @($AuthorityList | Where-Object { $_ })
    $sysOnly = @($all | Where-Object { $_ -match '^Auth' })
    # SK10: addGroup отвергает пустой AuthorityList; если у группы только
    # канальные права — создаём с минимальным системным, modifyGroup ниже
    # ставит настоящий набор
    $boot = @($sysOnly)
    if (@($boot).Count -eq 0) { $boot = @('AuthUserMag') }
    Invoke-DahuaRpc -Session $Session -Method 'userManager.addGroup' `
        -Params @{ group = @{ Name = [string]$Name; Memo = [string]$Name; AuthorityList = $boot } } | Out-Null


    # addGroup принимает только простой Memo (пробел/двоеточие отвергает
    # кодом 268959743); настоящий Memo ставит modifyGroup ниже
    Invoke-DahuaRpc -Session $Session -Method 'userManager.addGroup' `
        -Params @{ group = @{ Name = [string]$Name; Memo = [string]$Name; AuthorityList = $sysOnly } } | Out-Null
    Start-Sleep -Milliseconds 800
    $found = @((Invoke-DahuaRpc -Session $Session -Method 'userManager.getGroupInfoAll').params) |
        Where-Object { [string]$_.'Name' -eq $Name } | Select-Object -First 1
    if (-not $found) { throw "New-DahuaGroup ${Name}: группа не появилась в списке — addGroup отвергнут" }
    if (@($all).Count -gt @($sysOnly).Count) {
        $cmd = Get-Command Set-DahuaGroupRights -ErrorAction SilentlyContinue
        if ($cmd) {
            $gp = @{ Session = $Session; Name = $Name; AuthorityList = @($all) }
            if ($cmd.Parameters.ContainsKey('Memo')) { $gp.Memo = $Memo }
            Set-DahuaGroupRights @gp
        }
    }
    return $true
}



# ================= Конфигурация регистраторов =================
# Реквизиты живут здесь: добавляйте новые регистраторы по образцу.
# Если -NvrUser/-NvrPass заданы в командной строке, они перекрывают список.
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
    # Новые регистраторы добавляйте сюда по образцу (Name = алиас, должен
    # совпадать с именем OU в AD, например NVR-34-13):
    # [pscustomobject]@{ Name = 'NVR-34-13'; Uri = 'http://192.168.34.13'; User = 'admin'; Pass = '' }
)

$script:LogFile = Join-Path $PSScriptRoot 'dahua-sync.log'
function Log {
    param([string]$msg)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Host $line
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
}

# ---------- 0. Базовая OU и список целей ----------
$domainDN = (Get-ADDomain).DistinguishedName
if (-not $OuBase) { $OuBase = "OU=Dahua,OU=NVR,OU=Группы,$domainDN" }
if (-not (Get-ADObject -Filter "distinguishedName -eq '$OuBase'" -ErrorAction SilentlyContinue)) {
    Log ("Базовая OU не найдена: " + $OuBase + " — проверьте путь или задайте -OuBase")
    return
}

$targets = @()
if ($NvrUri) {
    # Старый стиль: адреса в строке. Логин/пароль берём из -NvrUser/-NvrPass,
    # а если они не заданы — подхватываем из $NvrList по IP.
    foreach ($u in $NvrUri) {
        if ($u -notmatch '^https?://') { $u = 'http://' + $u }
        $h = ([uri]$u).Host
        $cred = $NvrList | Where-Object { ([uri]$_.Uri).Host -eq $h } | Select-Object -First 1
        $uu = $NvrUser; $pp = $NvrPass
        if (-not $uu -and $cred) { $uu = $cred.User }
        if (-not $pp -and $cred) { $pp = $cred.Pass }
        if (-not $uu -or -not $pp) {
            Log ("Для " + $u + " нет логина/пароля: заполните строку в списке NvrList или укажите -NvrUser/-NvrPass")
            continue
        }
        $targets += [pscustomobject]@{ Uri = $u; User = $uu; Pass = $pp; Name = '' }
    }
} else {
    # Новый стиль: из $NvrList. -Nvr сужает выбор до одного (имя или часть IP).
    $sel = $NvrList
    if ($Nvr) {
        $sel = @($NvrList | Where-Object { $_.Name -ieq $Nvr -or $_.Uri -like ("*" + $Nvr + "*") })
        if ($sel.Count -eq 0) { Log ("В списке NvrList не найден регистратор по '" + $Nvr + "'") }
    }
    foreach ($c in $sel) {
        $uu = $NvrUser; $pp = $NvrPass
        if (-not $uu) { $uu = $c.User }
        if (-not $pp) { $pp = $c.Pass }
        if (-not $uu -or -not $pp) {
            Log ("Для " + $c.Uri + " не задан логин/пароль — заполните поля User/Pass в NvrList")
            continue
        }
        $targets += [pscustomobject]@{ Uri = $c.Uri; User = $uu; Pass = $pp; Name = $c.Name }
    }
}
if ($targets.Count -eq 0) { Log 'Нет регистраторов для обработки — завершение.'; return }

# ---------- 0а. Пароль создаваемых учёток ----------
# Решение принимается один раз на весь запуск: либо -UserPassword,
# либо -AskPassword (один скрытый ввод с повтором), либо генерация.
$script:CreatePass = $null
if ($Apply) {
    if ($UserPassword) {
        if ($UserPassword.Length -lt 8) { throw 'Пароль короче 8 символов — прошивка может его не принять.' }
        $script:CreatePass = $UserPassword
        Log 'Пароль создаваемых учёток: задан вручную (-UserPassword)'
    } elseif ($AskPassword) {
        $p1 = Read-Host -AsSecureString 'Пароль для создаваемых учёток'
        $p2 = Read-Host -AsSecureString 'Повторите пароль'
        $bstr1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1)
        $bstr2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2)
        $p1t = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr1)
        $p2t = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr2)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr1)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr2)
        if ($p1t -cne $p2t) { throw 'Пароли не совпадают — запуск прерван.' }
        if ($p1t.Length -lt 8) { throw 'Пароль короче 8 символов — прошивка может его не принять.' }
        $script:CreatePass = $p1t
        Log 'Пароль создаваемых учёток: введён вручную (-AskPassword)'
    } else {
        Log 'Пароль создаваемых учёток: будет сгенерирован для каждой отдельно'
    }
}

$ReservedNames = @('admin', 'default', '888888','Ohrana','zbx','user')

# ---------- 1. Группы AD ----------

Log ('Чтение групп из ' + $OuBase)
$adGroups = Get-ADGroup -Filter 'Description -like "dahua://*"' -SearchBase $OuBase -SearchScope Subtree -Properties Description
if (-not $adGroups) {
    Log 'Групп с описаниями dahua:// не найдено — сначала запустите CreateGroupByChannels.ps1'
    return
}

$byAlias = @{}
foreach ($g in $adGroups) {
    $d = [string]$g.Description
    # описание может содержать несколько записей через запятую:
    #   dahua://АЛИАС/channels/01, dahua://АЛИАС/sys@ИмяПрава, dahua://АЛИАС/sys;right=full
    foreach ($tok in ($d -split ',')) {
        $tok = $tok.Trim()
        if (-not $tok) { continue }
        $alias = $null; $kind = ''; $chan = $null; $right = ''
        if ($tok -match '^dahua://([^/]+)/channels/(all|\d{1,2})(?:;right=([A-Za-z0-9]+))?$') {
            $alias = $Matches[1]; $kind = 'channel'; $chan = $Matches[2]
            if ($Matches[3]) { $right = $Matches[3] }
        } elseif ($tok -match '^dahua://([^/]+)/sys(?:@([A-Za-z0-9_*]+))?(?:;right=([A-Za-z0-9]+))?$') {
            $alias = $Matches[1]; $kind = 'sys'
            if ($Matches[2]) { $right = $Matches[2] }
            elseif ($Matches[3]) { $right = $Matches[3] }
            if ($right -eq '*') { $right = 'full' }
        } else {
            Log ('Нераспознанное описание у ' + $g.Name + ': ' + $tok)
            continue
        }
        if (-not $byAlias.ContainsKey($alias)) {
            $byAlias[$alias] = @{ ChannelGroups = @(); RightGroups = @(); SysGroups = @(); FullGroups = @() }
        }
        if ($kind -eq 'sys') {
            if ($right -ieq 'full') { $byAlias[$alias].FullGroups += $g.DistinguishedName }
            elseif ($right) { $byAlias[$alias].SysGroups += @{ DN = $g.DistinguishedName; Right = $right } }
        } else {
            if ($right) { $byAlias[$alias].RightGroups += @{ DN = $g.DistinguishedName; Right = $right; Channel = $chan } }
            else { $byAlias[$alias].ChannelGroups += @{ DN = $g.DistinguishedName; Channel = $chan } }
        }
    }
}

function Get-GroupUserSams {
    param([string]$DN)
    try {
        Get-ADGroupMember -Identity $DN -Recursive -ErrorAction Stop |
            Where-Object { $_.objectClass -eq 'user' } |
            ForEach-Object { $_.SamAccountName }
    } catch {
        Log ('Get-ADGroupMember(' + $DN + '): ' + $_.Exception.Message)
        @()
    }
}

$desired = @{}   # sam -> @{ alias -> состояние }
function Add-UserState {
    param([string]$Sam, [string]$Alias)
    if (-not $desired.ContainsKey($Sam)) { $desired[$Sam] = @{} }
    if (-not $desired[$Sam].ContainsKey($Alias)) {
        $desired[$Sam][$Alias] = @{ Channels = @{}; AllChannels = $false; RightMap = @(); SysRights = @(); Full = $false }
    }
    return $desired[$Sam][$Alias]
}

foreach ($alias in $byAlias.Keys) {
    foreach ($cg in $byAlias[$alias].ChannelGroups) {
        foreach ($sam in (Get-GroupUserSams $cg.DN)) {
            $st = Add-UserState $sam $alias
            if ($cg.Channel -eq 'all') { $st.AllChannels = $true }
            else { $st.Channels[[int]$cg.Channel] = $true }
        }
    }
    foreach ($rg in $byAlias[$alias].RightGroups) {
        foreach ($sam in (Get-GroupUserSams $rg.DN)) {
            $st = Add-UserState $sam $alias
            if ($rg.Right -match '^Auth') { $st.SysRights += $rg.Right; continue }
            if ($rg.Channel -eq 'all') {
                $st.RightMap += @{ Right = $rg.Right; Channel = 'all' }
            } else {
                $st.Channels[[int]$rg.Channel] = $true
                $st.RightMap += @{ Right = $rg.Right; Channel = [int]$rg.Channel }
            }
        }
    }
    foreach ($sg in $byAlias[$alias].SysGroups) {
        foreach ($sam in (Get-GroupUserSams $sg.DN)) {
            $st = Add-UserState $sam $alias
            $st.SysRights += $sg.Right
        }
    }
    foreach ($dn in $byAlias[$alias].FullGroups) {
        foreach ($sam in (Get-GroupUserSams $dn)) {
            $st = Add-UserState $sam $alias
            $st.Full = $true
        }
    }
}
Log ('Пользователей с правами в AD: ' + $desired.Count)

function Send-CredsMail {
    param([string]$Subject, [string]$Body)
    if (-not $SmtpServer -or -not $MailFrom -or (@($MailTo).Count -eq 0)) { return }
    try {
        Send-MailMessage -SmtpServer $SmtpServer -Port $SmtpPort -From $MailFrom -To $MailTo -Subject $Subject -Body $Body -Encoding UTF8 -ErrorAction Stop
        Log ('Письмо отправлено: ' + $Subject)
    } catch {
        Log ('SMTP не сработал: ' + $_.Exception.Message)
    }
}
# ---------- обёртки записи с Memo (v4.8) ----------
# Memo передаётся только если модуль поддерживает параметр —
# скрипт работает с любой версией DahuaModule.
function Set-UserRightsEx {
    param($Session, [string]$Name, $AuthorityList, [string]$Group, [string]$Memo)
    $p = @{ Session = $Session; Name = $Name; AuthorityList = $AuthorityList; Group = $Group }
    $cmd = Get-Command Set-DahuaUserRights -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Parameters.ContainsKey('Memo')) { $p.Memo = $Memo }
    Set-DahuaUserRights @p
}
function Set-GroupRightsEx {
    param($Session, [string]$Name, $AuthorityList, [string]$Memo)
    $p = @{ Session = $Session; Name = $Name; AuthorityList = $AuthorityList }
    $cmd = Get-Command Set-DahuaGroupRights -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Parameters.ContainsKey('Memo')) { $p.Memo = $Memo }
    Set-DahuaGroupRights @p
}

# ---------- 2. Обход регистраторов ----------

$SysFullGroupName = 'THD_Admin'   # группа полного доступа на устройстве
$GrpPrefix        = 'GR_'         # персональные группы: GR_<логин>

for ($ni = 0; $ni -lt $targets.Count; $ni++) {
    $t = $targets[$ni]
    $nvr = $t.Uri
    if ($NvrAlias) {
        if (@($NvrAlias).Count -eq $targets.Count) { $alias = $NvrAlias[$ni] } else { $alias = $NvrAlias }
    } elseif ($t.Name) {
        $alias = $t.Name
    } else {
        $alias = ([uri]$nvr).Host
    }

    Write-Host ''
    Write-Host ('=== Подключение к ' + $nvr + ' (алиас: ' + $alias + ') ===')
    if (-not $byAlias.ContainsKey($alias)) {
        Log ('Для алиаса ' + $alias + ' нет групп в AD — пропуск')
        continue
    }

    try { $sess = New-DahuaSession -Ip ([uri]$nvr).Host -User $t.User -Password $t.Pass }
    catch { Log ('Подключение к ' + $nvr + ' не удалось: ' + $_.Exception.Message); continue }

    $titles = Get-DahuaChannelTitles -Session $sess
    $cc = @($titles).Count; if ($cc -lt 1) { $cc = 32 }
    $catalog = Get-DahuaAuthorityCatalog -Session $sess
    if (@($catalog).Count -ge 5) { Log ('Каталог прав с устройства: ' + @($catalog).Count + ' прав') }
    else { Log 'Каталог прав недоступен — используется стандартный набор' }

    # Полный шаблон прав — AuthorityList встроенной группы admin ЭТОГО устройства:
    # точные имена прав прошивки (на NVRNEXT 107: 11 системных Auth* + канальные
    # Monitor_/Replay_/Voice_). Стандартные списки модуля по именам не совпадают
    # с прошивкой и терялись при приведении к каталогу — поэтому полный набор
    # берём только с устройства. Запасной путь — каталог из списка пользователей.
    $devGroups = @()
    try { $devGroups = @(Get-DahuaGroups -Session $sess) } catch { }
    $fullTemplate = @()
    $admG = $devGroups | Where-Object { $_.Name -ieq 'admin' } | Select-Object -First 1
    if ($admG) { $fullTemplate = @($admG.AuthorityList | Where-Object { $_ }) }
    if (@($fullTemplate).Count -lt 10) { $fullTemplate = @($catalog) }
    Log ('Полный набор прав (шаблон группы admin): ' + @($fullTemplate).Count + ' прав')

    # определение паддинга номеров каналов (Monitor_01 или Monitor_1)
    $users = Get-DahuaUsers -Session $sess
    $pad = $true
    foreach ($u in $users) {
        foreach ($a in @($u.AuthorityList)) {
            if ($a -match '^Monitor_\d{2,}') { $pad = $true }
            elseif ($a -match '^Monitor_\d$') { $pad = $false }
        }
    }

    # ---- желаемые права пользователей ----
    $userAuth = @{}   # sam -> массив прав
    foreach ($sam in ($desired.Keys | Sort-Object)) {
        if (-not $desired[$sam].ContainsKey($alias)) { continue }
        $st = $desired[$sam][$alias]
        if ($st.Full) { $userAuth[$sam] = @($fullTemplate); continue }
        $chans = @()
        if ($st.AllChannels) { $chans = 1..$cc } else { $chans = @($st.Channels.Keys | Sort-Object) }
        $rightMap = @()
        foreach ($rm in $st.RightMap) {
            if ($rm.Channel -eq 'all') { $rightMap += @{ Right = $rm.Right; Channels = $chans } }
            else { $rightMap += @{ Right = $rm.Right; Channels = @([int]$rm.Channel) } }
        }
        $p = @{ Channels = $chans; RightMap = $rightMap; GlobalRights = $st.SysRights; ChannelCount = $cc; ZeroPad = $pad; Catalog = $catalog }
        if ($NoVoice) { $p.NoVoice = $true }
        $userAuth[$sam] = @(New-DahuaAuthoritySet @p)
    }

    # ---- желаемые группы устройства ----
    # full-пользователи -> общая группа THD_Admin; остальные -> персональная GR_<логин>
    $wantGroups = @{}   # имя группы -> @{ Rights; Memo }
    foreach ($sam in ($userAuth.Keys | Sort-Object)) {
        $st = $desired[$sam][$alias]
        if ($st.Full) {
            $wantGroups[$SysFullGroupName] = @{ Rights = @($fullTemplate | Sort-Object -Unique); Memo = 'AD sync: full' }
        } else {
            $gname = ConvertTo-DahuaGroupName ($GrpPrefix + $sam)
            $wantGroups[$gname] = @{ Rights = @($userAuth[$sam] | Sort-Object -Unique); Memo = ('AD sync: ' + $sam) }
        }
    }

    # ---- план групп ----
    $grpPlan = @()
    foreach ($gname in ($wantGroups.Keys | Sort-Object)) {
        $want = @($wantGroups[$gname].Rights | Sort-Object -Unique)
        $ex = $devGroups | Where-Object { $_.Name -ieq $gname } | Select-Object -First 1
        if (-not $ex) {
            $grpPlan += @{ Name = $gname; Action = 'GRP-CREATE'; Rights = $want; Memo = $wantGroups[$gname].Memo; Note = ('прав: ' + @($want).Count); Diff = @() }
        } else {
            $have = @($ex.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique
            if (($have -join '|') -eq ($want -join '|')) {
                $grpPlan += @{ Name = $gname; Action = 'GRP-OK'; Rights = $want; Memo = ''; Note = ''; Diff = @() }
            } else {
                $diff = @()
                foreach ($a in $want) { if ($have -notcontains $a) { $diff += ('+' + $a) } }
                foreach ($a in $have) { if ($want -notcontains $a) { $diff += ('-' + $a) } }
                $grpPlan += @{ Name = $gname; Action = 'GRP-UPDATE'; Rights = $want; Memo = ''; Note = ('изменений: ' + @($diff).Count); Diff = $diff }
            }
        }
    }

    # ---- план пользователей ----
    $plan = @()
    foreach ($sam in ($userAuth.Keys | Sort-Object)) {
        $st = $desired[$sam][$alias]
        $wantGroup = if ($st.Full) { $SysFullGroupName } else { ConvertTo-DahuaGroupName ($GrpPrefix + $sam) }
        $auth = @($userAuth[$sam] | Sort-Object -Unique)
        $nvrUser = $users | Where-Object { $_.Name -ieq $sam } | Select-Object -First 1
        $isReserved = ($ReservedNames -icontains $sam) -or ($nvrUser -and ($nvrUser.Reserved -ieq 'true'))
        if ($isReserved) {
            $plan += @{ Sam = $sam; Action = 'SKIP'; Auth = $auth; WantGroup = $wantGroup; Note = 'системная учётка'; Diff = @() }
        } elseif (-not $nvrUser) {
            $plan += @{ Sam = $sam; Action = 'CREATE'; Auth = $auth; WantGroup = $wantGroup; Note = ('в группу ' + $wantGroup + ', прав: ' + @($auth).Count); Diff = @() }
        } else {
            $have = @($nvrUser.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique
            $want = @($auth) | Sort-Object -Unique
            $curGroup = ''
            if ($nvrUser.PSObject.Properties['Group']) { $curGroup = [string]$nvrUser.Group }
            $needMove = ($curGroup -ine $wantGroup)
            if (-not $curGroup) { $needMove = $false }   # группу прошивка не отдаёт — сверяем только права
            $needRights = (($have -join '|') -ne ($want -join '|'))
            if (-not $needMove -and -not $needRights) {
                $plan += @{ Sam = $sam; Action = 'OK'; Auth = $auth; WantGroup = $wantGroup; Note = ''; Diff = @() }
            } else {
                $diff = @()
                foreach ($a in $want) { if ($have -notcontains $a) { $diff += ('+' + $a) } }
                foreach ($a in $have) { if ($want -notcontains $a) { $diff += ('-' + $a) } }
                $note = ''
                if ($needMove) {
                    $curDisp = $curGroup; if (-not $curDisp) { $curDisp = '—' }
                    $note = ('перенос в группу ' + $wantGroup + ' (сейчас: ' + $curDisp + ')')
                    if ($needRights) { $note += ', плюс изменение прав' }
                } else {
                    $note = 'изменение прав'
                }
                $plan += @{ Sam = $sam; Action = 'MOVE'; Auth = $auth; WantGroup = $wantGroup; Note = $note; Diff = $diff }
            }
        }
    }

    $orphanPlan = @()
    foreach ($u in $users) {
        if ($ReservedNames -icontains $u.Name) { continue }
        if ($u.Reserved -ieq 'true') { continue }
        if (-not $desired.ContainsKey($u.Name)) { $orphanPlan += $u.Name }
        elseif (-not $desired[$u.Name].ContainsKey($alias)) { $orphanPlan += $u.Name }
    }

    Log ('План для ' + $nvr + ': GRP=' + @($grpPlan | Where-Object { $_.Action -ne 'GRP-OK' }).Count +
         ' CREATE=' + @($plan | Where-Object { $_.Action -eq 'CREATE' }).Count +
         ' MOVE=' + @($plan | Where-Object { $_.Action -eq 'MOVE' }).Count +
         ' OK=' + @($plan | Where-Object { $_.Action -eq 'OK' }).Count +
         ' SKIP=' + @($plan | Where-Object { $_.Action -eq 'SKIP' }).Count)
    foreach ($g in $grpPlan) {
        $extra = $g.Note
        if ($g.Diff.Count -gt 0) { $extra = $g.Note + ' [' + ($g.Diff -join ' ') + ']' }
        Log ('  {0,-10} {1}  {2}' -f $g.Action, $g.Name, $extra)
    }
    foreach ($p in $plan) {
        $extra = $p.Note
        if ($p.Diff.Count -gt 0) { $extra = $p.Note + ' [' + ($p.Diff -join ' ') + ']' }
        Log ('  {0,-10} {1}  {2}' -f $p.Action, $p.Sam, $extra)
    }
    if ($orphanPlan.Count -gt 0) {
        Log ('  сироты: ' + ($orphanPlan -join ', '))
    }

    if (-not $Apply) {
        Log 'Dry-run: ничего не изменено. Для применения добавьте -Apply.'
        $sess = $null
        continue
    }

    # ---------- применение: группы ----------
    foreach ($g in $grpPlan) {
        try {
            switch ($g.Action) {
                'GRP-CREATE' {
                    New-DahuaGroup -Session $sess -Name $g.Name -Memo $g.Memo -AuthorityList $g.Rights | Out-Null
                    Log ('GRP-CREATE ' + $g.Name + ' — применено, подтверждено списком')
                }
                'GRP-UPDATE' {
                    Set-DahuaGroupRights -Session $sess -Name $g.Name -AuthorityList $g.Rights | Out-Null
                    Log ('GRP-UPDATE ' + $g.Name + ' — применено, подтверждено списком')
                }
            }
        } catch {
            Log ('ОШИБКА группы ' + $g.Name + ': ' + $_.Exception.Message)
        }
    }

    # ---------- применение: пользователи ----------
    $users = Get-DahuaUsers -Session $sess   # перечитать после операций с группами
    foreach ($p in $plan) {
        try {
            switch ($p.Action) {
                'CREATE' {
                    $newPass = $script:CreatePass
                    if (-not $newPass) { $newPass = New-DahuaPassword }
                    New-DahuaUser -Session $sess -Name $p.Sam -Password $newPass -Group $p.WantGroup -Memo 'AD sync' | Out-Null
                    Set-UserRightsEx -Session $sess -Name $p.Sam -AuthorityList $p.Auth -Group $p.WantGroup -Memo 'AD sync'
                    # сверка перечитыванием: ответам прошивки на запись доверять нельзя
                    $u2 = Get-DahuaUsers -Session $sess | Where-Object { $_.Name -ieq $p.Sam } | Select-Object -First 1
                    $have2 = @(); if ($u2) { $have2 = @($u2.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique }
                    $want2 = @($p.Auth) | Sort-Object -Unique
                    if (($have2 -join '|') -ne ($want2 -join '|')) {
                        Log ('CREATE ' + $p.Sam + ' — права не совпали, повторная запись')
                        Set-UserRightsEx -Session $sess -Name $p.Sam -AuthorityList $p.Auth -Group $p.WantGroup -Memo 'AD sync'
                        $u3 = Get-DahuaUsers -Session $sess | Where-Object { $_.Name -ieq $p.Sam } | Select-Object -First 1
                        if ($u3) { $have2 = @($u3.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique }
                    }
                    $curG = ''
                    $uu = $u3; if (-not $uu) { $uu = $u2 }
                    if ($uu -and $uu.PSObject.Properties['Group']) { $curG = [string]$uu.Group }
                    if (($have2 -join '|') -eq ($want2 -join '|') -and $curG -ieq $p.WantGroup) {
                        if (Test-DahuaUser -Session $sess -Name $p.Sam -Password $newPass) {
                            Log ('CREATE ' + $p.Sam + ' — создана в группе ' + $p.WantGroup + ', права подтверждены списком, вход проверен. Пароль: ' + $newPass)
                            Send-CredsMail -Subject ($MailSubjectPrefix + ' учётка создана: ' + $p.Sam) -Body ("Учётка: " + $p.Sam + "`nПароль: " + $newPass + "`nРегистратор: " + $nvr)
                        } else {
                            Log ('CREATE ' + $p.Sam + ' — создана, права подтверждены, но тестовый вход не прошёл. Пароль: ' + $newPass + ' — проверьте вручную')
                        }
                    } else {
                        Log ('CREATE ' + $p.Sam + ' — создана, но группа/права не подтвердились после повтора (группа: ' + $curG + ') — сверить вручную')
                    }
                }
                'MOVE' {
                    # перенос в группу и запись прав одной операцией modifyUser —
                    # пароль учётки при этом не меняется
                    Set-UserRightsEx -Session $sess -Name $p.Sam -AuthorityList $p.Auth -Group $p.WantGroup -Memo 'AD sync'
                    $uu2 = Get-DahuaUsers -Session $sess | Where-Object { $_.Name -ieq $p.Sam } | Select-Object -First 1
                    $hv2 = @(); $gr2 = ''
                    if ($uu2) {
                        $hv2 = @($uu2.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique
                        if ($uu2.PSObject.Properties['Group']) { $gr2 = [string]$uu2.Group }
                    }
                    $wn2 = @($p.Auth) | Sort-Object -Unique
                    if (($hv2 -join '|') -eq ($wn2 -join '|') -and $gr2 -ieq $p.WantGroup) {
                        Log ('MOVE ' + $p.Sam + ' — в группе ' + $p.WantGroup + ', права подтверждены списком (пароль сохранён)')
                    } else {
                        Log ('MOVE ' + $p.Sam + ' — сверка не совпала (группа: ' + $gr2 + '), повторная запись')
                        Set-UserRightsEx -Session $sess -Name $p.Sam -AuthorityList $p.Auth -Group $p.WantGroup -Memo 'AD sync'
                        $uu3 = Get-DahuaUsers -Session $sess | Where-Object { $_.Name -ieq $p.Sam } | Select-Object -First 1
                        if ($uu3) {
                            $hv3 = @($uu3.AuthorityList | Where-Object { $_ }) | Sort-Object -Unique
                            $gr3 = ''
                            if ($uu3.PSObject.Properties['Group']) { $gr3 = [string]$uu3.Group }
                            if (($hv3 -join '|') -eq ($wn2 -join '|') -and $gr3 -ieq $p.WantGroup) {
                                Log ('MOVE ' + $p.Sam + ' — подтверждено со второй попытки')
                            } else {
                                Log ('MOVE ' + $p.Sam + ' — не подтвердилось (группа: ' + $gr3 + '), сверить вручную')
                            }
                        }
                    }
                }
                'SKIP' { Log ('SKIP ' + $p.Sam) }
                'OK'   { Log ('OK ' + $p.Sam) }
            }
        } catch {
            Log ('ОШИБКА ' + $p.Sam + ': ' + $_.Exception.Message)
        }
    }

    if ($orphanPlan.Count -gt 0) {
        if ($DeleteOrphans) {
            foreach ($n in $orphanPlan) {
                try { Remove-DahuaUser -Session $sess -Name $n | Out-Null; Log ('DELETE ' + $n) }
                catch { Log ('ОШИБКА DELETE ' + $n + ': ' + $_.Exception.Message) }
            }
        } else {
            Log ('Сироты не тронуты — для удаления запустите с -DeleteOrphans -Apply')
        }
    }
    $sess = $null
}

Log 'Готово.'
