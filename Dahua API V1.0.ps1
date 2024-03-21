#Авторизация
#Автоматическое подставление логина и пароль
$webclient = New-Object System.Net.WebClient
$creds = New-Object System.Net.NetworkCredential("User","Pss");
$webclient.Credentials = $creds

#Ручное подставление логина и пароля
#$cred = Get-Credential
#$headers = @{
#    Authorization = "Basic"
#}

#Подставление IP адресов в команды

#Указание языка системы
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&Language=Russian'  -Credential $cred

#команда указывает какой днс записать в камеру. ДНС писать нужно в [] и 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[0]='  -Credential $cred

#команда указывает какой днс записать в камеру. ДНС писать нужно в [] и 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DnsServers[1]='  -Credential $cred

#Указание маски
#Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.SubnetMask=255.255.255.0' -Headers $header -Credential $cred

#Указание шлюза
#Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&Network.eth0.DefaultGateway=' -Headers $header -Credential $cred

#Указание временной зоны
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&NTP.TimeZone=3'  -Credential $cred

#Указываем NTP адресс сервера
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&NTP.Address=ntp'  -Credential $cred

#Включение NTP
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&NTP.Enable=true' -Credential $cred

#Выключение имени канала
Invoke-RestMethod -uri 'http://Ipadres/cgi-bin/configManager.cgi?action=setConfig&VideoWidget[0].ChannelTitle.EncodeBlend=false' -Credential $cred

#


#


#
