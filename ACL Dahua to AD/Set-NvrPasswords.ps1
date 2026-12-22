# Set-NvrPasswords.ps1 Ч смена паролей на регистраторах Dahua (v1.0)
# ѕо умолчанию dry-run: показывает, „“ќ будет сменено, ничего не мен€€.
# ƒл€ применени€: -Apply + один из вариантов парол€ (-NewPassword, -AskPassword, -Generate).
param(
    [string]$Nvr,
    [string[]]$Users = @(),           # логины; если не заданы Ч спросит интерактивно
    [switch]$All,
    [string]$NewPassword = '',
    [switch]$AskPassword,
    [switch]$Generate,
    [switch]$Apply,
    [string]$CredsCsv = 'nvr-passwords.csv'
)


$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'DahuaModule.psm1') -ErrorAction Stop -Force

# NvrList Ч копи€ из UpdateUsersDahua.ps1. ƒержите два списка синхронно:
# смена парол€ admin здесь ќЅя«џ¬ј≈“ обновить Pass в обоих файлах.
$NvrList = @(
    [pscustomobject]@{ Name = 'MP1-NVR1';        Uri = 'http://192.168.33.10';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP1-NVR2';        Uri = 'http://192.168.33.11';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP1-NVR3';        Uri = 'http://192.168.33.12';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP2-NVR1';        Uri = 'http://192.168.34.10';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP2-NVR2';        Uri = 'http://192.168.34.11';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP2Parking-NVR3'; Uri = 'http://192.168.34.12';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'MP2Parking-NVR4'; Uri = 'http://192.168.34.13';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'NSN109-3-NVR1';   Uri = 'http://192.168.3.40';   User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'NSN109-3-NVR2';   Uri = 'http://192.168.3.41';   User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'NSN109-4-NVR1';   Uri = 'http://192.168.4.20';   User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'NSN109-4-NVR2';   Uri = 'http://192.168.4.21';   User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'NSN109-4-NVR3';   Uri = 'http://192.168.4.22';   User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'PHK-NVR2';        Uri = 'http://192.168.10.11';  User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'PHK-NVR3';        Uri = 'http://192.168.10.12';  User = 'admin'; Pass = 'sk10registr@tor' }
    [pscustomobject]@{ Name = 'KSM-NVR2';        Uri = 'http://10.2.6.131';     User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'KSM-NVR3';        Uri = 'http://10.2.6.132';     User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'KTL-NVR1';        Uri = 'http://10.2.2.130';     User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'KTL-NVR2';        Uri = 'http://10.2.2.131';     User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'KTL-NVR3';        Uri = 'http://10.2.2.132';     User = 'admin'; Pass = 'SK10-Reg-1998' }
    [pscustomobject]@{ Name = 'ERN10-NVR1';      Uri = 'http://10.2.17.130';    User = 'zbx';   Pass = 'h3pQ973W-v' }
    [pscustomobject]@{ Name = 'LNK-NVR2';        Uri = 'http://192.168.0.103';  User = 'admin'; Pass = 'SK10-Reg-1998' }
)

$script:LogFile = Join-Path $PSScriptRoot 'nvr-passwords.log'
function Log {
    param([string]$msg)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Host $line
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8
}

# ---------- цели ----------
$targets = @($NvrList)
if ($Nvr) {
    $targets = @($NvrList | Where-Object { $_.Name -ieq $Nvr -or $_.Uri -like ('*' + $Nvr + '*') })
    if ($targets.Count -eq 0) { throw ('¬ NvrList не найден регистратор по "' + $Nvr + '"') }
}

# ---------- пароль ----------
$script:Pass = $null
if ($Apply) {
    if ($Generate) {
        Log 'ѕароли: уникальные дл€ каждой учЄтки (New-DahuaPassword)'
    } elseif ($NewPassword) {
        if ($NewPassword.Length -lt 8) { throw 'ѕароль короче 8 символов Ч прошивка может его не прин€ть.' }
        $script:Pass = $NewPassword
        Log 'ѕароль: задан вручную (-NewPassword). ¬ лог Ќ≈ пишетс€.'
    } elseif ($AskPassword) {
        $p1 = Read-Host -AsSecureString 'Ќовый пароль'
        $p2 = Read-Host -AsSecureString 'ѕовторите'
        $b1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1)
        $b2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2)
        $t1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b1)
        $t2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b2)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b1)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b2)
        if ($t1 -cne $t2) { throw 'ѕароли не совпадают Ч запуск прерван.' }
        if ($t1.Length -lt 8) { throw 'ѕароль короче 8 символов Ч прошивка может его не прин€ть.' }
        $script:Pass = $t1
        Log 'ѕароль: введЄн вручную (-AskPassword). ¬ лог Ќ≈ пишетс€.'
    } else {
        throw '”кажите -NewPassword, -AskPassword или -Generate'
    }
}

$ReservedNames = @('admin','default','888888','Ohrana','zbx','user')

# ---------- логины учЄток ----------
if (-not $All -and @($Users).Count -eq 0) {
    $inp = Read-Host 'Ћогин учЄтки дл€ смены парол€ (несколько Ч через зап€тую)'
    $Users = @($inp -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if (@($Users).Count -eq 0) { throw 'Ќе указан ни один логин Ч запуск прерван.' }
    Log ('÷елевые учЄтки: ' + ($Users -join ', '))
    foreach ($r in $ReservedNames) {
        if ($Users -icontains $r) {
            Log ('¬Ќ»ћјЌ»≈: ' + $r + ' Ч системна€ учЄтка; после смены парол€ обновите реквизиты в NvrList обоих скриптов!')
        }
    }
}


$script:Report = @()

foreach ($t in $targets) {
    $ip = ([uri]$t.Uri).Host
    Write-Host ''
    Write-Host ('=== ' + $t.Name + ' (' + $t.Uri + ') ===')
    try { $sess = New-DahuaSession -Ip $ip -User $t.User -Password $t.Pass }
    catch { Log ('ѕодключение не удалось: ' + $_.Exception.Message); continue }

    $devUsers = @(Get-DahuaUsers -Session $sess)
    $names = @($devUsers | ForEach-Object { [string]$_.Name })

    $list = @()
    if ($All) {
        $list = @($devUsers | Where-Object {
            $_.Name -inotin @('default', '888888') -and
            (-not ($_.PSObject.Properties['Reserved'] -and $_.Reserved -ieq 'true'))
        } | ForEach-Object { [string]$_.Name })
    } else {
        $list = @($Users | Where-Object { $names -icontains $_ })
        foreach ($m in @($Users | Where-Object { $names -inotcontains $_ })) {
            Log ('”чЄтка ' + $m + ' на устройстве не найдена Ч пропуск')
        }
    }
    if ($list.Count -eq 0) { Log 'Ќечего мен€ть Ч пропуск'; $sess = $null; continue }

    foreach ($n in $list) {
        if ($n -ieq 'admin' -and $t.User -ine 'admin') {
            Log ('—мена парол€ admin под учЄткой ' + $t.User + ' Ч прав не хватит, пропуск')
            continue
        }
        $newPass = $script:Pass
        if ($Generate -and $Apply) { $newPass = New-DahuaPassword }
        if (-not $Apply) { Log ('PLAN  ' + $t.Name + ' :: ' + $n + ' Ч пароль будет сменЄн'); continue }
        #if (-not $Apply) { Log ('PLAN  ' + $n + ' Ч пароль будет сменЄн'); continue }
        try {
            Invoke-DahuaRpc -Session $sess -Method 'userManager.modifyUser' `
                -Params @{ name = $n; user = @{ Name = $n; Password = $newPass } } | Out-Null
            Start-Sleep -Milliseconds 800
            if (Test-DahuaUser -Session $sess -Name $n -Password $newPass) {
                Log ('OK    ' + $n + ' Ч пароль сменЄн, вход проверен')
                $script:Report += [pscustomobject]@{ Nvr = $t.Name; Uri = $t.Uri; Account = $n; Password = $newPass }
            } else {
                Log ('ќЎ»Ѕ ј ' + $n + ' Ч RPC прошЄл, но вход с новым паролем не удалс€. —верить вручную!')
            }
        } catch {
            Log ('ќЎ»Ѕ ј ' + $n + ': ' + $_.Exception.Message)
        }
    }
    $sess = $null
}

if ($Apply -and @($script:Report).Count -gt 0) {
    $csv = Join-Path $PSScriptRoot $CredsCsv
    $script:Report | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
    Log ('–еквизиты записаны: ' + $csv + ' Ч файл в ќ“ –џ“ќћ виде, уберите в защищЄнное место')
}
if (-not $Apply) { Log 'Dry-run: ничего не изменено. ƒл€ применени€ добавьте -Apply.' }
Log '√отово.'
