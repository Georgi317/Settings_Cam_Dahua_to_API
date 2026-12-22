Import-Module (Join-Path $PSScriptRoot 'DahuaModule.psm1') -ErrorAction Stop -Force

$targets = @(
    @{Name='имя вашего регистратора';        Ip='IP адрес регистратора';  Pass='пароль от admin'}
   
)
#Учетка которую нужно удалить
$users = 'g.legutin'

foreach ($t in $targets) {
    try {
        $s = New-DahuaSession -Ip $t.Ip -User 'admin' -Password $t.Pass
        $names = @((Get-DahuaUsers -Session $s) | ForEach-Object { $_.Name })
        if ($names -notcontains $users) {
            Write-Host ("{0}: учётки нет — пропуск" -f $t.Name)
            continue
        }
        Remove-DahuaUser -Session $s -Name $users
        Start-Sleep -Milliseconds 800
        $after = @((Get-DahuaUsers -Session $s) | ForEach-Object { $_.Name })
        if ($after -notcontains $users) {
            Write-Host ("{0}: óäàëåíà" -f $t.Name)
        } else {
            Write-Host ("{0}: ВНИМАНИЕ — после удаления всё ещё в списке" -f $t.Name)
        }
    }
    catch {
        Write-Host ("{0}: ошибка — {1}" -f $t.Name, $_.Exception.Message)
    }
}
