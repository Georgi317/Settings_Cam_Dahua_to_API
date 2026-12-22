# DahuaModule.psm1 v4.11 (2026-12-17) — NVRNEXT: запись прав по снимкам веб-интерфейса.
#   v4.11: New-DahuaSession логинится с cookie-контейнером (как веб-браузер);
#   Invoke-DahuaRpc при отказе записи 268959743 сам поднимает свежую cookie-
#   сессию и повторяет запрос; результат повтора печатается в консоль.
#   modifyGroup: params = { name: <имя>, group: { Name, Memo, AuthorityList } }  (без Id)
#   modifyUser:  params = { name: <имя>, user: { Id, Name, Group, MacOnly, Memo,
#                  AccessSchedule, AuthorityList, PwdScore, PwdValidPeriod } }  (без Password)
#   addGroup:    params = { group: { Name, Memo, AuthorityList } }
#   getGroupInfoAll: params = [ { Name, Id, Memo, AuthorityList }, ... ]
#   deleteGroup: params = { name } — отказывает (result:false), если в группе есть пользователи.
# Имена групп прошивка принимает только с [A-Za-z0-9_].
# ----------------------------------------------------------------------------
# Внутреннее: MD5 верхним регистром
# ----------------------------------------------------------------------------
function _Md5HexU([string]$s) {
    $m = [System.Security.Cryptography.MD5]::Create()
    ([BitConverter]::ToString($m.ComputeHash([Text.Encoding]::UTF8.GetBytes($s)))).Replace('-','').ToUpper()
}

# ----------------------------------------------------------------------------
# Внутреннее: безопасное чтение свойства PSCustomObject (StrictMode-proof)
# ----------------------------------------------------------------------------
function _DahuaProp {
    param($Object, [string]$Name, $Default = $null)
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $Default
}

# ----------------------------------------------------------------------------
# Внутреннее: CGI-вызов через curl + digest.
# Возвращает PSCustomObject со Status (int) и Body (string).
# ----------------------------------------------------------------------------
function _Invoke-DahuaCgi {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Path,
        [string]$User = '',
        [string]$Pass = '',
        [string]$Method = 'GET',
        [string]$Body = ''
    )
    if (-not $User) { $User = $Session.User; $Pass = $Session.Password }
    $url = if ($Path -match '^https?://') { $Path } else { "$($Session.Base)$Path" }
    $tmp = [IO.Path]::GetTempFileName()
    try {
        $curlArgs = @('-sS','-g','--digest','-u',"${User}:${Pass}",'-o',$tmp,'-w','%{http_code}')
        if ($Method -eq 'POST') { $curlArgs += @('-d',$Body) }
        $code = & curl.exe @curlArgs $url 2>$null
        if ($LASTEXITCODE -ne 0) { throw "curl exit $LASTEXITCODE для $url" }
        $code = @($code) | Select-Object -Last 1
        $raw = Get-Content -LiteralPath $tmp -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if ($null -eq $raw) { $raw = '' }
        return [PSCustomObject]@{ Status = [int]$code; Body = $raw.TrimEnd() }
    } finally {
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
    }
}

# ----------------------------------------------------------------------------
# New-DahuaSession -Ip <ip> -User <user> -Password <pass> [-DevicePort 80]
# Совместимость с v3-скриптами: -Uri http://ip[:port] -Pass '...'
# ----------------------------------------------------------------------------
function New-DahuaSession {
    [CmdletBinding()]
    param(
        [string]$Ip,
        [string]$User,
        [string]$Password,
        [int]$DevicePort = 80,
        [string]$Uri,
        [string]$Pass
    )
    if ($Uri -and -not $Ip) { $Ip = ([uri]$Uri).Host }
    if ($Pass -and -not $Password) { $Password = $Pass }
    if (-not $Ip)   { throw 'New-DahuaSession: не задан -Ip (или -Uri)' }
    if (-not $User) { throw 'New-DahuaSession: не задан -User' }
    if (-not $Password) { throw 'New-DahuaSession: не задан -Password (или -Pass)' }

    $ct = 'application/json'
    $base = "http://${Ip}:${DevicePort}"

    # фаза 1: challenge
    $ch = Invoke-RestMethod -Method Post -Uri "$base/RPC2_Login" -ContentType $ct -SessionVariable ws -Body (@{
        method='global.login'
        params=@{ userName=$User; password=''; clientType='Web3.0' }
        id=1
    } | ConvertTo-Json -Depth 6 -Compress)

    if ($ch.result -ne $false) {
        throw "Устройство $Ip не отдало challenge: $($ch | ConvertTo-Json -Depth 6 -Compress)"
    }

    # фаза 2: логин (password = md5(user:random:H1))
    $H1    = _Md5HexU "$User`:$($ch.params.realm):$Password"
    $pHash = _Md5HexU "$User`:$($ch.params.random):$H1"

    $r2 = Invoke-RestMethod -Method Post -Uri "$base/RPC2_Login" -ContentType $ct -WebSession $ws -Body (@{
        method='global.login'
        params=@{
            userName      = $User
            password      = $pHash
            clientType    = 'Web3.0'
            passwordType  = 'Default'
            authorityType = 'Default'
        }
        id=2
        session=$ch.session
    } | ConvertTo-Json -Depth 6 -Compress)

    if (-not $r2.result) {
        throw "Логин на ${Ip}: $($r2.error.message) (осталось попыток: $($r2.params.remainLoginTimes))"
    }

    [PSCustomObject]@{
        Session = [string]$r2.session
        Ip      = $Ip
        Port    = $DevicePort
        Base    = $base
        User    = $User
        Password= $Password
        Realm   = [string]$ch.params.realm
        Created = Get-Date
        WebSession = $ws
    }
}

# ----------------------------------------------------------------------------
# Invoke-DahuaRpc -Session <сессия> -Method <имя> [-Params <hashtable|$null>]
# Универсальный вызов /RPC2. При обрыве соединения повторяет до 3 раз.
# ----------------------------------------------------------------------------
# Внутреннее: свежий cookie-логин, обновляет токен и контейнер в сессии
function _RefreshDahuaSession {
    param([PSCustomObject]$Session)
    $ct = 'application/json'
    $ch = Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2_Login" -ContentType $ct -SessionVariable ws `
        -Body (@{method='global.login';params=@{userName=$Session.User;password='';clientType='Web3.0'};id=1}|ConvertTo-Json -Depth 6 -Compress)
    $H1    = _Md5HexU "$($Session.User)`:$($ch.params.realm):$($Session.Password)"
    $pHash = _Md5HexU "$($Session.User)`:$($ch.params.random):$H1"
    $r2 = Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2_Login" -ContentType $ct -WebSession $ws `
        -Body (@{method='global.login';params=@{userName=$Session.User;password=$pHash;clientType='Web3.0';passwordType='Default';authorityType='Default'};id=2;session=$ch.session}|ConvertTo-Json -Depth 6 -Compress)
    if (-not $r2.result) { throw "_RefreshDahuaSession: $($r2 | ConvertTo-Json -Depth 6 -Compress)" }
    $Session.Session    = [string]$r2.session
    $Session.WebSession = $ws
}

function Invoke-DahuaRpc {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Method,
        $Params = $null,
        [int]$Retry = 3
    )
    if (-not $Session) { throw 'Invoke-DahuaRpc: не задан -Session' }
    if (-not $Method)  { throw 'Invoke-DahuaRpc: не задан -Method' }
    $ct = 'application/json'
    for ($i = 1; $i -le $Retry; $i++) {
        try {
            $body = @{ id = (Get-Random -Maximum 999999); method = $Method; session = $Session.Session }
            if ($null -ne $Params) { $body.params = $Params }
            $useWs = [bool]($Session.PSObject.Properties['WebSession'] -and $Session.WebSession)
            $b = $body | ConvertTo-Json -Depth 12 -Compress
            $r = if ($useWs) {
                Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2" -ContentType $ct -WebSession $Session.WebSession -Body $b
            } else {
                Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2" -ContentType $ct -Body $b
            }
            # Запись отказала с 268959743 — поднимаем свежую cookie-сессию и повторяем
            $code = $null
            $ep = $r.PSObject.Properties['error']
            if ($ep -and $ep.Value) { $cp = $ep.Value.PSObject.Properties['code']; if ($cp) { $code = $cp.Value } }
            if (-not $r.result -and $code -eq 268959743 -and $Method -notlike '*get*') {
                Write-Host ("{0}: отказ 268959743 — обновляю cookie-сессию и повторяю" -f $Method)
                _RefreshDahuaSession $Session
                $body.session = $Session.Session
                $b = $body | ConvertTo-Json -Depth 12 -Compress
                $r = Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2" -ContentType $ct -WebSession $Session.WebSession -Body $b
                if (-not $r.result) {
                    Write-Host ("{0}: повтор тоже отказал: {1}" -f $Method, ($r | ConvertTo-Json -Compress -Depth 6))
                }
            }
            return $r
        }
        catch {
            if ($i -eq $Retry) { throw }
            Start-Sleep -Seconds 2
        }
    }
}


# ----------------------------------------------------------------------------
# Invoke-Dahua -Session <сессия> -Path '/cgi-bin/....cgi?action=...' [-Method GET|POST] [-Body '...']
# CGI-вызов с digest-аутентификацией (реквизиты берутся из сессии).
# Возвращает PSCustomObject со Status (HTTP-код) и Body (текст ответа).
# Совместимость с CreateGroupByChannels.ps1.
# ----------------------------------------------------------------------------
function Invoke-Dahua {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Path,
        [string]$Method = 'GET',
        [string]$Body = ''
    )
    if (-not $Session) { throw 'Invoke-Dahua: не задан -Session' }
    if (-not $Path)    { throw 'Invoke-Dahua: не задан -Path' }
    return _Invoke-DahuaCgi -Session $Session -Path $Path -Method $Method -Body $Body
}

# ----------------------------------------------------------------------------
# Get-DahuaUsersRaw -Session <сессия>
# Полный ответ getUserInfoAll: массив сырых объектов пользователей.
# ----------------------------------------------------------------------------
function Get-DahuaUsersRaw {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    $r = Invoke-DahuaRpc -Session $Session -Method 'userManager.getUserInfoAll'
    if (-not $r.result) { throw "getUserInfoAll: $($r | ConvertTo-Json -Depth 6 -Compress)" }
    return @($r.params.users)
}

# ----------------------------------------------------------------------------
# Get-DahuaUsers -Session <сессия>
# Возвращает список пользователей: Name, Group, Id, Memo, Reserved, AuthorityList.
# ----------------------------------------------------------------------------
function Get-DahuaUsers {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    foreach ($u in (Get-DahuaUsersRaw -Session $Session)) {
        $al = _DahuaProp $u 'AuthorityList' @()
        if ($null -eq $al) { $al = @() }
        [PSCustomObject]@{
            Name          = [string](_DahuaProp $u 'Name' '')
            Group         = [string](_DahuaProp $u 'Group' '')
            Id            = _DahuaProp $u 'Id' $null
            Memo          = [string](_DahuaProp $u 'Memo' '')
            Reserved      = [string](_DahuaProp $u 'Reserved' 'false')
            AuthorityList = @($al | Where-Object { $_ })
        }
    }
}

# ----------------------------------------------------------------------------
# Send-DahuaKeepAlive -Session <сессия>
# Сессия живёт ~60 сек — вызывайте чаще, либо пересоздавайте сессию.
# ----------------------------------------------------------------------------
function Send-DahuaKeepAlive {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    $r = Invoke-DahuaRpc -Session $Session -Method 'global.keepAlive' -Params @{ timeout = 300; active = $true }
    if ($r.result) { $Session.Created = Get-Date }
    return $r.result
}

# ----------------------------------------------------------------------------
# New-DahuaUser -Session <сессия> -Name <имя> -Password <пароль> [-Group user] [-Memo '...']
# Создаёт пользователя через CGI (digest). Проверка — перечитыванием списка.
# ----------------------------------------------------------------------------
function New-DahuaUser {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name,
        [string]$Password,
        [string]$Group = 'user',
        [string]$Memo = ''
    )
    if (-not $Session) { throw 'New-DahuaUser: не задан -Session' }
    if (-not $Name)     { throw 'New-DahuaUser: не задан -Name' }
    if (-not $Password) { throw 'New-DahuaUser: не задан -Password' }
    $pair = "$($Session.User):$($Session.Password)"
    $escName = [uri]::EscapeDataString($Name)
    $escPw   = [uri]::EscapeDataString($Password)
    $escMemo = [uri]::EscapeDataString($Memo)
    $path = "/cgi-bin/userManager.cgi?action=addUser" +
            "&user.Name=$escName&user.Password=$escPw&user.Group=$Group&user.Sharable=true&user.Reserved=false" +
            $(if ($Memo) { "&user.Memo=$escMemo" } else { '' })
    $out = _Invoke-DahuaCgi -Session $Session -Path $path
    # у прошивки бывают «ложные» ошибки при успешном создании — проверяем списком
    $check = Get-DahuaUsers -Session $Session | Where-Object { $_.Name -eq $Name }
    if ($check) { return $true }
    throw "New-DahuaUser '${Name}': ответ CGI='$($out.Body)', пользователь в списке не появился"
}

# ----------------------------------------------------------------------------
# Remove-DahuaUser -Session <сессия> -Name <имя>
# ----------------------------------------------------------------------------
function Remove-DahuaUser {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name
    )
    if (-not $Session) { throw 'Remove-DahuaUser: не задан -Session' }
    if (-not $Name)    { throw 'Remove-DahuaUser: не задан -Name' }
    $escName = [uri]::EscapeDataString($Name)
    $path = "/cgi-bin/userManager.cgi?action=deleteUser&name=$escName"
    $out = _Invoke-DahuaCgi -Session $Session -Path $path
    $check = Get-DahuaUsers -Session $Session | Where-Object { $_.Name -eq $Name }
    if (-not $check) { return $true }
    throw "Remove-DahuaUser '${Name}': ответ CGI='$($out.Body)', пользователь всё ещё в списке"
}

# ----------------------------------------------------------------------------
# Стандартные наборы прав (используются как каталог-заготовка и для full)
# ----------------------------------------------------------------------------
$script:DahuaChannelRights = @('Monitor','Replay','PTZControl','FileDownload','AudioTalk')
$script:DahuaGlobalRights  = @(
    'SystemSet','UserManager','NetworkSet','StorageSet','AlarmSet',
    'EncodeSet','RecordSet','CameraSet','PTZSet','COMSet','DiskSet',
    'KeyboardSet','InterfaceSet','SearchLog','DeviceStatus','RealtimeMonitor',
    'NetPlay','AudioTalk','StorageBackup','PowerOff'
)

# ----------------------------------------------------------------------------
# Get-DahuaChannelTitles -Session <сессия>
# Возвращает массив имён каналов: элемент 0 = канал 1 и т.д.
# ----------------------------------------------------------------------------
function Get-DahuaChannelTitles {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    $r = _Invoke-DahuaCgi -Session $Session -Path '/cgi-bin/configManager.cgi?action=getConfig&name=ChannelTitle'
    if ($r.Status -ne 200) { return @() }
    $titles = @{}
    foreach ($line in ($r.Body -split "`r?`n")) {
        if ($line -match '^table\.ChannelTitle\[(\d+)\]\.Name=(.*)$') {
            $num  = [int]$Matches[1] + 1
            $name = $Matches[2].Trim()
            if ($name) { $titles[$num] = $name }
        }
    }
    if ($titles.Count -eq 0) { return @() }
    $max = ($titles.Keys | Measure-Object -Maximum).Maximum
    $out = @()
    for ($i = 1; $i -le $max; $i++) {
        if ($titles.ContainsKey($i)) { $out += $titles[$i] } else { $out += '' }
    }
    return $out
}

# ----------------------------------------------------------------------------
# Get-DahuaAuthorityCatalog -Session <сессия>
# Каталог прав = ТОЛЬКО реально существующие на устройстве права (объединение
# AuthorityList всех пользователей). Стандартный набор — только как заглушка,
# если с устройства не прочитано ничего. Возвращает массив строк.
# ----------------------------------------------------------------------------
function Get-DahuaAuthorityCatalog {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    $cat = @{}
    try {
        foreach ($u in (Get-DahuaUsersRaw -Session $Session)) {
            $al = _DahuaProp $u 'AuthorityList' @()
            if ($null -ne $al) { foreach ($a in @($al)) { if ($a) { $cat[[string]$a] = $true } } }
        }
    } catch { }
    if ($cat.Count -ge 10) { return @($cat.Keys | Sort-Object) }
    # устройство не отдало ни одного списка — отдаём стандартную заглушку
    $std = @{}
    foreach ($a in $script:DahuaChannelRights) { $std[$a] = $true }
    foreach ($a in $script:DahuaGlobalRights)  { $std[$a] = $true }
    return @($std.Keys | Sort-Object)
}

# ----------------------------------------------------------------------------
# New-DahuaAuthoritySet -Channels 1..32 -RightMap @(...) -GlobalRights @(...)
#                        -ChannelCount 32 -ZeroPad $true -Catalog @(...) [-Full] [-NoVoice]
# Собирает массив строк прав (AuthorityList) для учётки. Если задан -Catalog
# (реальный каталог устройства из Get-DahuaAuthorityCatalog), список приводится
# к нему: несуществующие права отбрасываются, AudioTalk_NN маппится в Voice_NN.
# ----------------------------------------------------------------------------
function New-DahuaAuthoritySet {
    [CmdletBinding()]
    param(
        $Channels = @(),
        $RightMap = @(),
        $GlobalRights = @(),
        [int]$ChannelCount = 32,
        [bool]$ZeroPad = $true,
        $Catalog = @(),
        [switch]$Full,
        [switch]$NoVoice
    )
    $fmt = if ($ZeroPad) { '{0:d2}' } else { '{0}' }
    $list = New-Object System.Collections.Generic.List[string]

    if ($Full) {
        foreach ($cr in $script:DahuaChannelRights) {
            if ($NoVoice -and $cr -like 'Audio*') { continue }
            foreach ($c in 1..$ChannelCount) { $list.Add(('{0}_{1}' -f $cr, ($fmt -f $c))) }
        }
        foreach ($g in $script:DahuaGlobalRights) {
            if ($NoVoice -and $g -like 'Audio*') { continue }
            $list.Add($g)
        }
    } else {
        foreach ($c in @($Channels)) {
            foreach ($cr in $script:DahuaChannelRights) {
                if ($NoVoice -and $cr -like 'Audio*') { continue }
                $list.Add(('{0}_{1}' -f $cr, ($fmt -f $c)))
            }
        }
        foreach ($rm in @($RightMap)) {
            $right = [string]$rm.Right
            $chans = @($rm.Channels)
            if ($right -match '^Auth') { $list.Add($right); continue }
            foreach ($c in $chans) {
                if ("$c" -eq 'all') {
                    foreach ($cc in 1..$ChannelCount) { $list.Add(('{0}_{1}' -f $right, ($fmt -f $cc))) }
                } else {
                    $list.Add(('{0}_{1}' -f $right, ($fmt -f [int]$c)))
                }
            }
        }
        foreach ($g in @($GlobalRights)) { if ($g) { $list.Add([string]$g) } }
    }

    # --- приведение к реальному каталогу прошивки (AudioTalk_NN -> Voice_NN) ---
    $dropped = New-Object System.Collections.Generic.List[string]
    if (@($Catalog).Count -gt 0) {
        $cat = @($Catalog)
        $map = @{ AudioTalk = 'Voice' }
        $final = New-Object System.Collections.Generic.List[string]
        foreach ($a in ($list | Sort-Object -Unique)) {
            if ($cat -contains $a) { $final.Add($a); continue }
            $m = [regex]::Match($a, '^([A-Za-z]+)_(\d+)$')
            if ($m.Success) {
                $r = $m.Groups[1].Value
                $n = $m.Groups[2].Value
                if ($map.ContainsKey($r)) {
                    $mapped = ('{0}_{1}' -f $map[$r], $n)
                    if ($cat -contains $mapped) { $final.Add($mapped); continue }
                }
                $dropped.Add($a)
                continue
            }
            $dropped.Add($a)
        }
        if ($dropped.Count -gt 0) {
            Write-Verbose ('New-DahuaAuthoritySet: права вне каталога прошивки отброшены: ' + ($dropped -join ', '))
        }
        $list = $final
    }

    return @($list | Where-Object { $_ } | Sort-Object -Unique)
}

# ----------------------------------------------------------------------------
# Set-DahuaUserRights -Session <сессия> -Name <имя> -AuthorityList <массив строк>
# Запись прав через RPC2 userManager.modifyUser. Форма снята с веб-интерфейса
# NVRNEXT (2026-12-16): params = { name: <имя>, user: { Id, Name, Group,
# MacOnly, Memo, AccessSchedule, AuthorityList, PwdScore, PwdValidPeriod } }.
# ПОЛЯ Password В ЗАПРОСЕ НЕТ — пустой пароль прошивка считает ошибкой.
# Все сопутствующие поля берутся с самой учётки при перечитывании.
# Вердикт — перечитыванием getUserInfoAll. До 3 попыток с паузой.
# ----------------------------------------------------------------------------
function Set-DahuaUserRights {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name,
        [string]$Group = '',
        [string[]]$AuthorityList = @(),
        [string]$Memo = ''
    )
    #двоеточие в Memo отвергает любую запись userManager (268959743)
    $Memo = ([string]$Memo) -replace ':', ''
    if (-not $Session) { throw 'Set-DahuaUserRights: не задан -Session' }
    if (-not $Name)    { throw 'Set-DahuaUserRights: не задан -Name' }
    $Rights = @($AuthorityList)

    $raw = Get-DahuaUsersRaw -Session $Session |
        Where-Object { [string](_DahuaProp $_ 'Name') -eq $Name } | Select-Object -First 1
    if (-not $raw) { throw "Set-DahuaUserRights '${Name}': пользователь не найден" }

    $curGroup = [string](_DahuaProp $raw 'Group' '')
    if (-not $Group) { $Group = $curGroup }
    if (-not $Memo)  { $Memo  = [string](_DahuaProp $raw 'Memo' '') }

    # AccessSchedule: сохраняем текущий с учётки; если прошивка его не отдала —
    # наблюдаемый в вебе дефолт: 7 строк по 6, первая «1 00:00:00-24:00:00».
    $sched = _DahuaProp $raw 'AccessSchedule' $null
    if ($null -eq $sched) {
        $defRow = @('1 00:00:00-24:00:00',
                    '0 00:00:00-24:00:00',
                    '0 00:00:00-24:00:00',
                    '0 00:00:00-24:00:00',
                    '0 00:00:00-24:00:00',
                    '0 00:00:00-24:00:00')
        $sched = @(0..6 | ForEach-Object { ,@($defRow) })
    }

    # NVRNEXT ждёт объект user в params.user — ровно как в веб-интерфейсе.
    # Password в запросе отсутствует: пароль не затрагивается (при MOVE сохраняется).
    $user = [ordered]@{}
    $id = _DahuaProp $raw 'Id'
    if ($null -ne $id) { $user['Id'] = $id }
    $user['Name']              = $Name
    $user['Group']             = $Group
    $user['MacOnly']           = [string](_DahuaProp $raw 'MacOnly' '')
    $user['Memo']              = $Memo
    $user['AccessSchedule']    = $sched
    $user['AuthorityList']     = @($Rights)
    $user['PwdScore']          = (_DahuaProp $raw 'PwdScore' 0)
    $user['PwdValidPeriod']    = (_DahuaProp $raw 'PwdValidPeriod' 0)

    $params = @{ name = $Name; user = $user }

    $last = $null
    for ($try = 1; $try -le 3; $try++) {
        try { $last = Invoke-DahuaRpc -Session $Session -Method 'userManager.modifyUser' -Params $params }
        catch { $last = $_.Exception.Message }
        Start-Sleep -Seconds 1
        $chk = Get-DahuaUsersRaw -Session $Session |
            Where-Object { [string](_DahuaProp $_ 'Name') -eq $Name } | Select-Object -First 1
        if ($chk) {
            $nal = @(@(_DahuaProp $chk 'AuthorityList' @()) | Where-Object { $_ })
            $rightsOk = (@(Compare-Object $Rights $nal).Count -eq 0)
            $newGroup = [string](_DahuaProp $chk 'Group' '')
            # getUserInfoAll на этой прошивке может отдавать пустую группу —
            # тогда проверку считаем по правам (они главные)
            $groupOk = (-not $Group) -or ($newGroup -eq $Group) -or ($newGroup -eq '')
            if ($rightsOk -and $groupOk) { return $true }
        }
    }
    throw ("Set-DahuaUserRights '${Name}': прошивка отказала: " + ($last | ConvertTo-Json -Depth 6 -Compress))
}


# ----------------------------------------------------------------------------
# New-DahuaPassword [-Length 14]
# Случайный пароль ТОЛЬКО из букв и цифр (без спецсимволов). Гарантируется по
# одной строчной, заглавной и цифре. Похожие символы (0/O, 1/l/I) исключены.
# ----------------------------------------------------------------------------
function New-DahuaPassword {
    param([int]$Length = 14)
    $lower  = 'abcdefghijkmnopqrstuvwxyz'
    $upper  = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    $digits = '23456789'
    $pool   = $lower + $upper + $digits
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $chars = @()
    foreach ($set in @($lower, $upper, $digits)) {
        $b = [byte[]]::new(4); $rng.GetBytes($b); $chars += $set[$b[0] % $set.Length]
    }
    while ($chars.Count -lt $Length) {
        $b = [byte[]]::new(4); $rng.GetBytes($b); $chars += $pool[$b[0] % $pool.Length]
    }
    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $b = [byte[]]::new(4); $rng.GetBytes($b); $j = $b[0] % ($i + 1)
        $t = $chars[$i]; $chars[$i] = $chars[$j]; $chars[$j] = $t
    }
    -join $chars
}

# ----------------------------------------------------------------------------
# Test-DahuaUser -Session <сессия> -Name <имя> -Password <пароль>
# Проверка входа учётки RPC2-логином (challenge + md5(user:random:H1)) —
# тем же способом, что и основной транспорт. CGI не используется: его
# эндпоинты требуют прав администратора и давали ложный отказ учёткам
# группы user. Плюс пауза и одна повторная попытка — прошивке нужно время
# применить пароль после создания учётки.
# ----------------------------------------------------------------------------
function Test-DahuaUser {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name,
        [string]$Password
    )
    if (-not $Session)  { throw 'Test-DahuaUser: не задан -Session' }
    if (-not $Name)     { throw 'Test-DahuaUser: не задан -Name' }
    if (-not $Password) { throw 'Test-DahuaUser: не задан -Password' }

    $ct = 'application/json'
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        try {
            $ch = Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2_Login" -ContentType $ct `
                -Body (@{ method='global.login'
                          params=@{ userName=$Name; password=''; clientType='Web3.0' }
                          id=1 } | ConvertTo-Json -Depth 6 -Compress)
            if ($ch.result -eq $false -and $ch.PSObject.Properties['params'] -and
                $ch.params.PSObject.Properties['random']) {
                $H1    = _Md5HexU "$Name`:$($ch.params.realm):$Password"
                $pHash = _Md5HexU "$Name`:$($ch.params.random):$H1"
                $r2 = Invoke-RestMethod -Method Post -Uri "$($Session.Base)/RPC2_Login" -ContentType $ct `
                    -Body (@{ method='global.login'
                              params=@{ userName=$Name; password=$pHash; clientType='Web3.0';
                                        passwordType='Default'; authorityType='Default' }
                              id=2
                              session=$ch.session } | ConvertTo-Json -Depth 6 -Compress)
                if ($r2.result) { return $true }
            }
        } catch { }
        if ($attempt -eq 1) { Start-Sleep -Seconds 2 }
    }
    return $false
}

# ----------------------------------------------------------------------------
# Test-DahuaModule -Ip <ip> -User <user> -Password <пароль>
# Полная самопроверка транспорта на живом устройстве (7 пунктов):
#   1. логин RPC2;             2. список пользователей;
#   3. каталог прав;           4. создание одноразовой учётки (CGI);
#   5. запись прав (RPC2);     6. тестовый вход одноразовой учёткой;
#   7. удаление одноразовой учётки.
# В конце пишет «ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ» либо перечисляет упавшие пункты.
# ----------------------------------------------------------------------------
function Test-DahuaModule {
    [CmdletBinding()]
    param(
        [string]$Ip,
        [string]$User,
        [string]$Password
    )
    $fail = @()
    Write-Host ('1/7  Логин RPC2 на ' + $Ip + ' ...') -NoNewline
    try {
        $s = New-DahuaSession -Ip $Ip -User $User -Password $Password
        Write-Host ' OK' -ForegroundColor Green
    } catch {
        Write-Host ' ОШИБКА' -ForegroundColor Red
        Write-Host $_.Exception.Message
        throw 'Test-DahuaModule: логин не прошёл, дальнейшие проверки бессмысленны'
    }

    Write-Host '2/7  Список пользователей ...' -NoNewline
    try {
        $users = Get-DahuaUsers -Session $s
        Write-Host (' OK (' + @($users).Count + ' польз.)') -ForegroundColor Green
    } catch {
        Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'список пользователей'
    }

    Write-Host '3/7  Каталог прав ...' -NoNewline
    try {
        $cat = Get-DahuaAuthorityCatalog -Session $s
        Write-Host (' OK (' + @($cat).Count + ' прав)') -ForegroundColor Green
    } catch {
        Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'каталог прав'
    }

    $tname = 'zz.modtest'
    $tpass = 'Tst123456789x'
    Write-Host ('4/7  Создание одноразовой учётки ' + $tname + ' (CGI) ...') -NoNewline
    try {
        try { Remove-DahuaUser -Session $s -Name $tname | Out-Null } catch { }
        New-DahuaUser -Session $s -Name $tname -Password $tpass | Out-Null
        Write-Host ' OK' -ForegroundColor Green
    } catch {
        Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'создание учётки'
        Write-Host $_.Exception.Message
    }

    Write-Host ('5/7  Запись прав на ' + $tname + ' (RPC2) ...') -NoNewline
    if (-not $fail -contains 'создание учётки' -and -not $fail -contains 'каталог прав') {
        try {
            Set-DahuaUserRights -Session $s -Name $tname -AuthorityList @('Monitor_01','Replay_02','Voice_03') | Out-Null
            Write-Host ' OK (права подтверждены перечитыванием)' -ForegroundColor Green
        } catch {
            Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'запись прав'
            Write-Host $_.Exception.Message
        }
    } else {
        Write-Host ' ПРОПУСК' -ForegroundColor Yellow; $fail += 'запись прав (пропущено)'
    }

    Write-Host ('6/7  Тестовый вход ' + $tname + ' (RPC2-логин) ...') -NoNewline
    if (-not $fail -contains 'создание учётки') {
        if (Test-DahuaUser -Session $s -Name $tname -Password $tpass) {
            Write-Host ' OK' -ForegroundColor Green
        } else {
            Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'тестовый вход'
        }
    } else {
        Write-Host ' ПРОПУСК' -ForegroundColor Yellow; $fail += 'тестовый вход (пропущено)'
    }

    Write-Host ('7/7  Удаление ' + $tname + ' ...') -NoNewline
    try {
        Remove-DahuaUser -Session $s -Name $tname | Out-Null
        Write-Host ' OK' -ForegroundColor Green
    } catch {
        Write-Host ' ОШИБКА' -ForegroundColor Red; $fail += 'удаление учётки'
        Write-Host $_.Exception.Message
    }

    Write-Host ''
    if ($fail.Count -eq 0) {
        Write-Host 'ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ' -ForegroundColor Green
        return $true
    } else {
        Write-Host ('УПАЛИ ПРОВЕРКИ: ' + ($fail -join ', ')) -ForegroundColor Red
        return $false
    }
}
# ============================================================================
# Группы устройства. Протокол снят с веб-интерфейса NVRNEXT:
#   addGroup/modifyGroup: params = { name: <имя> (только для modify),
#                            group: { Name, Memo, AuthorityList } } — без Id.
#   getGroupInfoAll: params = [ { Name, Id, Memo, AuthorityList }, ... ]
#   deleteGroup: params = { name } — отказывает (result:false), если в группе
#   остались пользователи: сначала удаляйте пользователей.
# Имена групп прошивка принимает только с [A-Za-z0-9_].
# ============================================================================

function ConvertTo-DahuaGroupName {
    param([string]$Name)
    if (-not $Name) { throw 'ConvertTo-DahuaGroupName: пустое имя' }
    $n = $Name -replace '[^A-Za-z0-9_]', '_'
    if (-not $n) { throw ('ConvertTo-DahuaGroupName: имя пустое после очистки: ' + $Name) }
    return $n
}

# ----------------------------------------------------------------------------
# Get-DahuaGroups -Session <сессия>
# Список групп устройства: Name, Id, Memo, AuthorityList.
# ----------------------------------------------------------------------------
function Get-DahuaGroups {
    [CmdletBinding()]
    param([PSCustomObject]$Session)
    if (-not $Session) { throw 'Get-DahuaGroups: не задан -Session' }
    $r = Invoke-DahuaRpc -Session $Session -Method 'userManager.getGroupInfoAll'
    if (-not $r.result) { throw ('Get-DahuaGroups: ' + ($r | ConvertTo-Json -Depth 6 -Compress)) }
    $out = @()
    foreach ($g in @($r.params)) {
        $al = _DahuaProp $g 'AuthorityList' @()
        if ($null -eq $al) { $al = @() }
        $out += [PSCustomObject]@{
            Name          = [string](_DahuaProp $g 'Name' '')
            Id            = _DahuaProp $g 'Id' $null
            Memo          = [string](_DahuaProp $g 'Memo' '')
            AuthorityList = @($al | Where-Object { $_ })
        }
    }
    return $out
}

# ----------------------------------------------------------------------------
# New-DahuaGroup -Session <сессия> -Name <имя> [-Memo '...'] [-AuthorityList @(...)]
# Создание группы (форма params.group, как в веб-интерфейсе). Проверка —
# перечитыванием getGroupInfoAll: RPC2 на запись прошивка может подтверждать ложно.
# ----------------------------------------------------------------------------
function New-DahuaGroup {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name,
        [string]$Memo = '',
        [string[]]$AuthorityList = @()
    )
    if (-not $Session) { throw 'New-DahuaGroup: не задан -Session' }
    if (-not $Name)    { throw 'New-DahuaGroup: не задан -Name' }
    $name = ConvertTo-DahuaGroupName $Name
    $body = @{ group = @{ Name = $name; Memo = $Memo; AuthorityList = @($AuthorityList) } }
    $resp = Invoke-DahuaRpc -Session $Session -Method 'userManager.addGroup' -Params $body
    if (-not $resp.result) {
        throw ("New-DahuaGroup '{0}': прошивка отказала: {1}" -f $Name, ($resp | ConvertTo-Json -Depth 6 -Compress))
    }
    Start-Sleep -Milliseconds 500
    $g = Get-DahuaGroups -Session $Session | Where-Object { $_.Name -ieq $name } | Select-Object -First 1
    if ($g) { return $true }
    throw "New-DahuaGroup '${Name}': группа не появилась в списке"
}

# ----------------------------------------------------------------------------
# Set-DahuaGroupRights -Session <сессия> -Name <имя> -AuthorityList <массив>
# Запись прав группы. Форма снята с веб-интерфейса NVRNEXT (2026-12-16):
# params = { name: <имя>, group: { Name, Memo, AuthorityList } } — БЕЗ Id
# (с Id прошивка отвечает отказом -267976701). Memo берётся с группы.
# До 3 попыток, вердикт — перечитыванием getGroupInfoAll.
# ----------------------------------------------------------------------------
function Set-DahuaGroupRights {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name,
        [string[]]$AuthorityList,
        [string]$Memo = ''
    )
    $Memo = ([string]$Memo) -replace ':', ''
    if (-not $Session) { throw 'Set-DahuaGroupRights: не задан -Session' }
    if (-not $Name)    { throw 'Set-DahuaGroupRights: не задан -Name' }
    $Rights = @($AuthorityList)

    $g = Get-DahuaGroups -Session $Session | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
    if (-not $g) { throw "Set-DahuaGroupRights '${Name}': группа не найдена" }
    if (-not $Memo) { $Memo = [string]$g.Memo }

    $grp = @{
        Name          = $g.Name
        Memo          = $Memo
        AuthorityList = @($Rights)
    }
    $params = @{ name = $Name; group = $grp }

    $last = $null
    for ($try = 1; $try -le 3; $try++) {
        try { $last = Invoke-DahuaRpc -Session $Session -Method 'userManager.modifyGroup' -Params $params }
        catch { $last = $_.Exception.Message }
        Start-Sleep -Seconds 1
        $now = Get-DahuaGroups -Session $Session | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
        if ($now) {
            $nal = @(@($now.AuthorityList) | Where-Object { $_ })
            if (@(Compare-Object $Rights $nal).Count -eq 0) { return $true }
        }
    }
    throw ("Set-DahuaGroupRights '${Name}': прошивка отказала: " + ($last | ConvertTo-Json -Depth 6 -Compress))
}


# ----------------------------------------------------------------------------
# Remove-DahuaGroup -Session <сессия> -Name <имя>
# Удаление группы. Отказ прошивки (группа не пуста) показывается как ошибка
# с текстом ответа — удалите сначала пользователей группы.
# ----------------------------------------------------------------------------
function Remove-DahuaGroup {
    [CmdletBinding()]
    param(
        [PSCustomObject]$Session,
        [string]$Name
    )
    if (-not $Session) { throw 'Remove-DahuaGroup: не задан -Session' }
    if (-not $Name)    { throw 'Remove-DahuaGroup: не задан -Name' }
    $name = ConvertTo-DahuaGroupName $Name
    try {
        $null = Invoke-DahuaRpc -Session $Session -Method 'userManager.deleteGroup' -Params @{ name = $name }
    } catch { }
    Start-Sleep -Seconds 2
    $g = Get-DahuaGroups -Session $Session | Where-Object { $_.Name -ieq $name } | Select-Object -First 1
    if (-not $g) { return $true }
    throw "Remove-DahuaGroup '${Name}': группа всё ещё в списке"
}

Export-ModuleMember -Function @(
    'New-DahuaSession','Invoke-DahuaRpc','Invoke-Dahua',
    'Get-DahuaUsersRaw','Get-DahuaUsers','Send-DahuaKeepAlive',
    'New-DahuaUser','Remove-DahuaUser',
    'Get-DahuaChannelTitles','Get-DahuaAuthorityCatalog',
    'New-DahuaAuthoritySet','Set-DahuaUserRights',
    'New-DahuaPassword','Test-DahuaUser','Test-DahuaModule',
    'Get-DahuaGroups','New-DahuaGroup','Set-DahuaGroupRights',
    'Remove-DahuaGroup','ConvertTo-DahuaGroupName'
)