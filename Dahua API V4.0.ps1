#Запуск таймера
$watch = [System.Diagnostics.Stopwatch]::StartNew()
$watch.Start()

#Авторизация
#Автоматическое подставление логина и пароля
#$webclient = New-Object System.Net.WebClient
#$creds = New-Object System.Net.NetworkCredential("admin", "r@vthf123");
#$webclient.Credentials = $creds

#Автоматическое подставление логина и пароля
$user_="admin"
$pass_ = "r@vthf123"
$secpasswd_ = ConvertTo-SecureString $pass_ -AsPlainText -Force

$cred_ = New-Object System.Management.Automation.PSCredential($user_, $secpasswd_)

#Ручное подставление логина и пароля RestMethod
#$cred = Get-Credential
#$headers = @{
#    Authorization = "Basic"
#}
 

#
#$DNS = '' 
#$IPL=  '.'
#$NetMask= '255.255.255.0'


#Диапазон IP адресов 
for ($i =131; $i -le 192; $i++)
    {
    #Переменная для подставления IP адреса
    $IP = $IPL + $i

   try
    {
        #Отправляем запрос Invoke-WebRequest -Uri "http://$IP/cgi-bin/magicBox.cgi?action=getSystemInfo" и берем параметры StatusCode и StatusDescription
        $Response = Invoke-WebRequest -Uri "http://$IP/cgi-bin/magicBox.cgi?action=getSystemInfo" -Credential $cred_
        #Это будет выполнено только в том случае, если запрос Invoke-WebRequest выполнен успешно
        $StatusCode = $Response.StatusCode
        $StatusDescription = $Response.StatusDescription
    } 

    #Вылавлием необходимые нам данные
    catch 
    {
        $StatusCode = $_.Exception.Response.StatusCode.value__
        $StatusDescription=$_.Exception.Response.StatusDescription.value__
    }

    #Выводим полученые данные с $Response = Invoke-WebRequest -Uri "http://$IP/cgi-bin/magicBox.cgi?action=getSystemInfo"
    $StatusCode
    $StatusDescription

    #Если StatusCode равен 200 то выполняем все команды указанные ниже, если нет, то пропаскаем данный ip адрес 
    $value = $StatusCode
    if ( 200 -eq $value ) 
    {
        #Переменная для подставления IP адреса
        #$IP = $IPL + $i

        #Переменная с основной частью API команды 
        $URLset = "http://$IP/cgi-bin/configManager.cgi?action=setConfig"

        #Меняем IP адрес
        #Invoke-RestMethod -uri "$URLset&Network.eth0.IPAddress=$NewIPNetwork" -Credential $cred_
        #Write-host -uri "$URLset&Network.eth0.IPAddress=$NewIPNetwork" -Credential $cred_

        #Указываем маску
        #Invoke-RestMethod -uri "$URLset&Network.eth0.SubnetMask=$NetMask"  -Credential $cred_
        #Write-host -uri "$URLset&Network.eth0.SubnetMask=$NetMask" -Credential $cred_

        #Указываем шлюз
        #Invoke-RestMethod -uri "$URLset&Network.eth0.DefaultGateway=$DNS"  -Credential $cred_
        #Write-host -uri "$URLset&Network.eth0.DefaultGateway=$DNS"  -Credential $cred_
        
        #команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
        Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred_
        Write-host -uri "$URLset&Network.eth0.DnsServers[0]=$DNS"  -Credential $cred_

        #команда указывает какой днс записать в камеру. В [] нужно указать 0 или 1 в ковычках, а так же вместо interface, пишем название интерфейса, в даном случае eth0
        Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[1]=10.0.17.7"  -Credential $cred_
        Write-host -uri "$URLset&Network.eth0.DnsServers[1]=10.0.17.7"  -Credential $cred_

        #Указываем язык системы
        Invoke-RestMethod -uri "$URLset&Language=Russian"  -Credential $cred_
        Write-host -uri "$URLset&Language=Russian"  -Credential $cred_

        #Указываем временную зону
        Invoke-RestMethod -uri "$URLset&NTP.TimeZone=3"  -Credential $cred_
        Write-host -uri "$URLset&NTP.TimeZone=3"  -Credential $cred_

        #Включение NTP
        Invoke-RestMethod -uri "$URLset&NTP.Enable=true" -Credential $cred_
        Write-host -uri "$URLset&NTP.Enable=true" -Credential $cred_

        #Указываем NTP адресс сервера
        Invoke-RestMethod -uri "$URLset&NTP.Address=ntp.pr-lg.ru"  -Credential $cred_
        Write-host -uri "$URLset&NTP.Address=ntp.pr-lg.ru"  -Credential $cred_

        #Выставление формата времени и даты " День-Месяц-Год Час-минуты-секунды "                     
        Invoke-RestMethod -uri "$URLset&Locales.TimeFormat=dd-MM-yyyy HH:mm:ss" -Credential $cred_
        Write-host -uri "$URLset&Locales.TimeFormat=dd-MM-yyyy HH:mm:ss" -Credential $cred_
              
        #Выключение имени канала
        Invoke-RestMethod -uri "$URLset&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred_
        Write-host -uri "$URLset&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred_
        
        #Изменение пароля на камере
        #Invoke-RestMethod -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred
        #Write-host -uri "http://$ip/cgi-bin/userManager.cgi?action=modifyPassword&name=admin&pwd=<пароль новый>&pwdOld=<Пароль старый>"  -Credential $cred
    }

    <#
    if ( 200 -ne $value )
    {
     # сохраним IP адрес и все значения в файл 
     Write-host "пиздец"
     
    }#>
}

#Остановка таймера и вывод времени выполнения скрипта
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
