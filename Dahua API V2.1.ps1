#Авторизация
#Автоматическое подставление логина и пароль
$webclient = New-Object System.Net.WebClient
$creds = New-Object System.Net.NetworkCredential("User","Pass");
$webclient.Credentials = $creds

#Ручное подставление логина и пароля
#$cred = Get-Credential
#$headers = @{
#    Authorization = "Basic"
#}

#папка с файлами  
Set-Location C:\Video\

#Импорт настроек согласно названию оп из файлf
#Новые камеры
#$ipl = (Import-Csv ./CamLNew.txt).IP
#$DNS = ''


foreach($ip in $ipl) {

#Write-host (Import-Csv ./CameraList.txt).IP

#команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred

#команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[1]="  -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[1]="  -Credential $cred

#Указание языка системы
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Language=Russian"  -Credential $cred 
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Language=Russian"  -Credential $cred 

#Указание маски
#Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.SubnetMask=255.255.254.0" -Headers $header -Credential $cred
#Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.SubnetMask=255.255.254.0" -Headers $header -Credential $cred

#Указание шлюза
#Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DefaultGateway=10.0.44.1" -Headers $header -Credential $cred
#Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DefaultGateway=10.0.44.1" -Headers $header -Credential $cred

#Указание временной зоны
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.TimeZone=3"  -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.TimeZone=3"  -Credential $cred

#Указываем NTP адресс сервера
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.Address=ntp"  -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.Address=ntp"  -Credential $cred

#Включение NTP
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.Enable=true" -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&NTP.Enable=true" -Credential $cred

#Выключение имени канала
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred

#Выставление формата времени и даты " День-Месяц-Год Час-минуты-секунды "
Invoke-RestMethod -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Locales.TimeFormat=dd-MM-yy%20HH:mm:ss" -Credential $cred
Write-host -uri "http://$ip/cgi-bin/configManager.cgi?action=setConfig&Locales.TimeFormat=dd-MM-yy%20HH:mm:ss" -Credential $cred

#Изменение пароля на камере
#Invoke-RestMethod -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred
#Write-host -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred

}
