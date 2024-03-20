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
 
#Кропоткин /27
#$DNS = '10.0.64.161'  
#$IPL=  '10.0.64.'
#$NetMask= '255.255.255.192'

#Махачкала /25
#$DNS = '10.0.74.1'   
#$IPL=  '10.0.74.'
#$NetMask= '255.255.255.192'

#Майкоп /26
#$DNS = '10.0.36.128'  
#$IPL = '10.0.36.'
#$NetMask= '255.255.255.192'

#Москва /26
#$DNS = '10.0.26.129'  
#$IPL=  '10.0.26.'
#$NetMask= '255.255.255.192'

#Астрахань /26
#$DNS = '10.0.24.129'  
#$IPL=  '10.0.24.'
#$NetMask= '255.255.255.192'

#Волгоград /26
#$DNS = '10.0.8.1129'  
#$IPL=  '10.0.8.'
#$NetMask= '255.255.255.192'

#Сочи /27
#$DNS = '10.0.30.161'  
#$IPL=  '10.0.30.'
#$NetMask= '255.255.255.192'

#Новороссийск /27
#$DNS = '10.0.28.161'  
#$IPL=  '10.0.28.'
#$NetMask= '255.255.255.192'

#Симферополь /26
$DNS = '10.0.34.129'  
$IPL=  '10.0.34.'
#$NetMask= '255.255.255.192'

#Симферополь продажы /26
#$DNS = '10.0.58.129'  
#$IPL=  '10.0.58.'
#$NetMask= '255.255.255.192'

#Пятигорск /26
#$DNS = '10.0.12.129'  
#$IPL=  '10.0.12.'
#$NetMask= '255.255.255.192'

#Ставрополь /27
#$DNS = '10.0.6.161'  
#$IPL=  '10.0.6.'
#$NetMask= '255.255.255.192'

#Владикавказ /26
#$DNS = '10.0.38.129' 
#$IPL=  '10.0.38.'
#$NetMask= '255.255.255.192'

#Владикавказ /28
#$DNS = '10.0.38.17'  
#$IPL=  '10.0.38.'
#$NetMask= '255.255.255.192'

#Воронеж /27 
#$DNS = '10.0.14.161' 
#$IPL=  '10.0.14.'
#$NetMask= '255.255.255.192'

#Батайск /23
#$DNS = '10.0.44.1'   
#$IPL =  '10.0.44.'
#$IPL =  '10.0.45.'
#$NetMask= '255.255.254.0'

#Краснодар /25
#$DNS = '10.0.61.1'   
#$IPL=  '10.0.61.'
#$NetMask= '255.255.255.128'

#Краснодар LDC /27
#$DNS = '10.0.56.129' 
#$IPL=  '10.0.56.'
#$NetMask= '255.255.255.192'

#Хутор  /24
#$DNS = '10.0.20.1'   
#$IPL=  '10.0.20.'
#$NetMask= '255.255.255.192'

#Ростов-на-Дону белорусская /27
#$DNS = '10.0.57.129' 
#$IPL=  '10.0.57.'
#$NetMask= '255.255.255.192'

#Ростов-на-Дону Доватора /27
#$DNS = '10.0.60.129'
#$IPL=  '10.0.60.'
#$NetMask= '255.255.255.192'

#Ростов-на-Дону пикап /27
#$DNS = '10.0.62.129' 
#$IPL=  '10.0.62.'
#$NetMask= '255.255.255.192'

#$NewIPNetwork= '10.0.62.'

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
