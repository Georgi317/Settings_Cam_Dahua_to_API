# Set-NvrPasswords.ps1 — смена паролей на регистраторах Dahua (v1.0)
# По умолчанию dry-run: показывает, ЧТО будет сменено, ничего не меняя.
# Для применения: -Apply + один из вариантов пароля (-NewPassword, -AskPassword, -Generate).
param(
    [string]$Nvr,
    [string[]]$Users = @(),           # логины; если не заданы — спросит интерактивно
    [switch]$All,
    [string]$NewPassword = '',
    [switch]$AskPassword,
    [switch]$Generate,
    [switch]$Apply,
    [string]$CredsCsv = 'nvr-passwords.csv'
)


$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'DahuaModule.psm1') -ErrorAction Stop -Force

# NvrList — копия из UpdateUsersDahua.ps1. Держите два списка синхронно:
# смена пароля admin здесь ОБЯЗЫВАЕТ обновить Pass в обоих файлах.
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
    if ($targets.Count -eq 0) { throw ('В NvrList не найден регистратор по "' + $Nvr + '"') }
}

# ---------- пароль ----------
$script:Pass = $null
if ($Apply) {
    if ($Generate) {
        Log 'Пароли: уникальные для каждой учётки (New-DahuaPassword)'
    } elseif ($NewPassword) {
        if ($NewPassword.Length -lt 8) { throw 'Пароль короче 8 символов — прошивка может его не принять.' }
        $script:Pass = $NewPassword
        Log 'Пароль: задан вручную (-NewPassword). В лог НЕ пишется.'
    } elseif ($AskPassword) {
        $p1 = Read-Host -AsSecureString 'Новый пароль'
        $p2 = Read-Host -AsSecureString 'Повторите'
        $b1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1)
        $b2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2)
        $t1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b1)
        $t2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b2)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b1)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b2)
        if ($t1 -cne $t2) { throw 'Пароли не совпадают — запуск прерван.' }
        if ($t1.Length -lt 8) { throw 'Пароль короче 8 символов — прошивка может его не принять.' }
        $script:Pass = $t1
        Log 'Пароль: введён вручную (-AskPassword). В лог НЕ пишется.'
    } else {
        throw 'Укажите -NewPassword, -AskPassword или -Generate'
    }
}

$ReservedNames = @('admin','default','888888','Ohrana','zbx','user')

# ---------- логины учёток ----------
if (-not $All -and @($Users).Count -eq 0) {
    $inp = Read-Host 'Логин учётки для смены пароля (несколько — через запятую)'
    $Users = @($inp -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if (@($Users).Count -eq 0) { throw 'Не указан ни один логин — запуск прерван.' }
    Log ('Целевые учётки: ' + ($Users -join ', '))
    foreach ($r in $ReservedNames) {
        if ($Users -icontains $r) {
            Log ('ВНИМАНИЕ: ' + $r + ' — системная учётка; после смены пароля обновите реквизиты в NvrList обоих скриптов!')
        }
    }
}


$script:Report = @()

foreach ($t in $targets) {
    $ip = ([uri]$t.Uri).Host
    Write-Host ''
    Write-Host ('=== ' + $t.Name + ' (' + $t.Uri + ') ===')
    try { $sess = New-DahuaSession -Ip $ip -User $t.User -Password $t.Pass }
    catch { Log ('Подключение не удалось: ' + $_.Exception.Message); continue }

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
            Log ('Учётка ' + $m + ' на устройстве не найдена — пропуск')
        }
    }
    if ($list.Count -eq 0) { Log 'Нечего менять — пропуск'; $sess = $null; continue }

    foreach ($n in $list) {
        if ($n -ieq 'admin' -and $t.User -ine 'admin') {
            Log ('Смена пароля admin под учёткой ' + $t.User + ' — прав не хватит, пропуск')
            continue
        }
        $newPass = $script:Pass
        if ($Generate -and $Apply) { $newPass = New-DahuaPassword }
        if (-not $Apply) { Log ('PLAN  ' + $t.Name + ' :: ' + $n + ' — пароль будет сменён'); continue }
        #if (-not $Apply) { Log ('PLAN  ' + $n + ' — пароль будет сменён'); continue }
        try {
            Invoke-DahuaRpc -Session $sess -Method 'userManager.modifyUser' `
                -Params @{ name = $n; user = @{ Name = $n; Password = $newPass } } | Out-Null
            Start-Sleep -Milliseconds 800
            if (Test-DahuaUser -Session $sess -Name $n -Password $newPass) {
                Log ('OK    ' + $n + ' — пароль сменён, вход проверен')
                $script:Report += [pscustomobject]@{ Nvr = $t.Name; Uri = $t.Uri; Account = $n; Password = $newPass }
            } else {
                Log ('ОШИБКА ' + $n + ' — RPC прошёл, но вход с новым паролем не удался. Сверить вручную!')
            }
        } catch {
            Log ('ОШИБКА ' + $n + ': ' + $_.Exception.Message)
        }
    }
    $sess = $null
}

if ($Apply -and @($script:Report).Count -gt 0) {
    $csv = Join-Path $PSScriptRoot $CredsCsv
    $script:Report | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
    Log ('Реквизиты записаны: ' + $csv + ' — файл в ОТКРЫТОМ виде, уберите в защищённое место')
}
if (-not $Apply) { Log 'Dry-run: ничего не изменено. Для применения добавьте -Apply.' }
Log 'Готово.'
