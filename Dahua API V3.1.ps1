$watch = [System.Diagnostics.Stopwatch]::StartNew()
#Запуск таймера
$watch.Start()


#Авторизация
#Автоматическое подставление логина и пароль
#$webclient = New-Object System.Net.WebClient
#$creds = New-Object System.Net.NetworkCredential("admin","r@vthf123");
#$webclient.Credentials = $creds

#Ручное подставление логина и пароля
$cred = Get-Credential
$headers = @{
    Authorization = "Basic"
}
 
#Кропоткин /27
#$DNS = '10.0.64.161'  
#$IPL=  '10.0.64.'

#Махачкала /25
#$DNS = '10.0.74.1'   
#$IPL=  '10.0.74.'

#Майкоп /27
#$DNS = '10.0.36.161'  
#$IPL=  '10.0.36.'

#Москва /26
#$DNS = '10.0.26.129'  
#$IPL=  '10.0.26.'

#Астрахань /26
#$DNS = '10.0.24.129'  
#$IPL=  '10.0.24.'

#Волгоград /26
#$DNS = '10.0.8.1129'  
#$IPL=  '10.0.8.'

#Сочи /27
#$DNS = '10.0.30.161'  
#$IPL=  '10.0.30.'

#Новороссийск /27
#$DNS = '10.0.28.161'  
#$IPL=  '10.0.28.'

#Симферополь /26
#$DNS = '10.0.34.129'  
#$IPL=  '10.0.34.'

#Симферополь продажы /26
#$DNS = '10.0.58.129'  
#$IPL=  '10.0.58.'

#Пятигорск /26
#$DNS = '10.0.12.129'  
#$IPL=  '10.0.12.'

#Ставрополь /27
#$DNS = '10.0.6.161'  
#$IPL=  '10.0.6.'

#Владикавказ /26
#$DNS = '10.0.38.129' 
#$IPL=  '10.0.38.'

#Владикавказ /28
#$DNS = '10.0.38.17'  
#$IPL=  '10.0.38.'

#Воронеж /27 
#$DNS = '10.0.14.161' 
#$IPL=  '10.0.14.'

#Батайск /23
$DNS = '10.0.44.1'   
$IPL =  '10.0.44.'
#$IPL =  '10.0.45.'

#Краснодар /25
#$DNS = '10.0.61.1'   
#$IPL=  '10.0.61.'

#Краснодар LDC /27
#$DNS = '10.0.56.129' 
#$IPL=  '10.0.56.'

#Хутор     
#$DNS = '10.0.20.1'   
#$IPL=  '10.0.20.'

#Ростов-на-Дону белорусская /27
#$DNS = '10.0.57.129' 
#$IPL=  '10.0.57.'

#Ростов-на-Дону Доватора /27
#$DNS = '10.0.60.129'
#$IPL=  '10.0.60.'

#Ростов-на-Дону пикап /27
#$DNS = '10.0.62.129' 
#$IPL=  '10.0.62.'


for ($i=7; $i -le 255; $i++)
{
    $IP = $IPL + $i
     $URLset = "http://$ip/cgi-bin/configManager.cgi?action=setConfig"

#команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred
Write-host -uri "$URLset&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred

#команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[1]=10.0.17.7"  -Credential $cred
Write-host -uri "$URLset&Network.eth0.DnsServers[1]=10.0.17.7"  -Credential $cred

#Указание языка системы
Invoke-RestMethod -uri "$URLset&Language=Russian"  -Credential $cred 
Write-host -uri "$URLset&Language=Russian"  -Credential $cred 

#Указание маски
#Invoke-RestMethod -uri "$URLset&Network.eth0.SubnetMask=255.255.254.0" -Headers $header -Credential $cred
#Write-host -uri "$URLset&Network.eth0.SubnetMask=255.255.254.0" -Headers $header -Credential $cred

#Указание шлюза
#Invoke-RestMethod -uri "$URLset&Network.eth0.DefaultGateway=10.0.44.1" -Headers $header -Credential $cred
#Write-host -uri "$URLset&Network.eth0.DefaultGateway=10.0.44.1" -Headers $header -Credential $cred

#Указание временной зоны
Invoke-RestMethod -uri "$URLset&NTP.TimeZone=3"  -Credential $cred
Write-host -uri "$URLset&NTP.TimeZone=3"  -Credential $cred

#Указываем NTP адресс сервера
Invoke-RestMethod -uri "$URLset&NTP.Address=ntp.pr-lg.ru"  -Credential $cred
Write-host -uri "$URLset&NTP.Address=ntp.pr-lg.ru"  -Credential $cred

#Включение NTP
Invoke-RestMethod -uri "$URLset&NTP.Enable=true" -Credential $cred
Write-host -uri "$URLset&NTP.Enable=true" -Credential $cred

#Выключение имени канала
Invoke-RestMethod -uri "$URLset&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred
Write-host -uri "$URLset&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred

#Выставление формата времени и даты " День-Месяц-Год Час-минуты-секунды "
Invoke-RestMethod -uri "$URLset&Locales.TimeFormat=dd-MM-yy%20HH:mm:ss" -Credential $cred
Write-host -uri "$URLset&Locales.TimeFormat=dd-MM-yy%20HH:mm:ss" -Credential $cred

#Изменение пароля на камере
#Invoke-RestMethod -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred
#Write-host -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred

}

#Остановка таймера
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
