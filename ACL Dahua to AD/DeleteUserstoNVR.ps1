Import-Module (Join-Path $PSScriptRoot 'DahuaModule.psm1') -ErrorAction Stop -Force

$targets = @(
    @{Name='MP1-NVR1';        Ip='192.168.33.10';  Pass='SK10-Reg-1998'}
    @{Name='MP1-NVR2';        Ip='192.168.33.11';  Pass='SK10-Reg-1998'}
    @{Name='MP1-NVR3';        Ip='192.168.33.12';  Pass='SK10-Reg-1998'}
    @{Name='MP2-NVR1';        Ip='192.168.34.10';  Pass='SK10-Reg-1998'}
    @{Name='MP2-NVR2';        Ip='192.168.34.11';  Pass='SK10-Reg-1998'}
    @{Name='MP2Parking-NVR3'; Ip='192.168.34.12';  Pass='SK10-Reg-1998'}
    @{Name='MP2Parking-NVR4'; Ip='192.168.34.13';  Pass='SK10-Reg-1998'}
    @{Name='NSN109-3-NVR1';   Ip='192.168.3.40';   Pass='SK10-Reg-1998'}
    @{Name='NSN109-3-NVR2';   Ip='192.168.3.41';   Pass='SK10-Reg-1998'}
    @{Name='NSN109-4-NVR1';   Ip='192.168.4.20';   Pass='SK10-Reg-1998'}
    @{Name='NSN109-4-NVR2';   Ip='192.168.4.21';   Pass='SK10-Reg-1998'}
    @{Name='NSN109-4-NVR3';   Ip='192.168.4.22';   Pass='SK10-Reg-1998'}
    @{Name='PHK-NVR2';        Ip='192.168.10.11';  Pass='SK10-Reg-1998'}
    @{Name='PHK-NVR3';        Ip='192.168.10.12';  Pass='sk10registr@tor'}
    @{Name='KSM-NVR2';        Ip='10.2.6.131';     Pass='SK10-Reg-1998'}
    @{Name='KSM-NVR3';        Ip='10.2.6.132';     Pass='SK10-Reg-1998'}
    @{Name='KTL-NVR1';        Ip='10.2.2.130';     Pass='SK10-Reg-1998'}
    @{Name='KTL-NVR2';        Ip='10.2.2.131';     Pass='SK10-Reg-1998'}
    @{Name='KTL-NVR3';        Ip='10.2.2.132';     Pass='SK10-Reg-1998'}
)
#”четка которую нужно удалить"
$users = 'g.legutin'

foreach ($t in $targets) {
    try {
        $s = New-DahuaSession -Ip $t.Ip -User 'admin' -Password $t.Pass
        $names = @((Get-DahuaUsers -Session $s) | ForEach-Object { $_.Name })
        if ($names -notcontains $users) {
            Write-Host ("{0}: учЄтки нет Ч пропуск" -f $t.Name)
            continue
        }
        Remove-DahuaUser -Session $s -Name $users
        Start-Sleep -Milliseconds 800
        $after = @((Get-DahuaUsers -Session $s) | ForEach-Object { $_.Name })
        if ($after -notcontains $users) {
            Write-Host ("{0}: удалена" -f $t.Name)
        } else {
            Write-Host ("{0}: ¬Ќ»ћјЌ»≈ Ч после удалени€ всЄ ещЄ в списке" -f $t.Name)
        }
    }
    catch {
        Write-Host ("{0}: ошибка Ч {1}" -f $t.Name, $_.Exception.Message)
    }
}
