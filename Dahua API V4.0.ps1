## Данный скрипт написан для удобной, комфортной и быстрой настройки камер Dahua при помощи отправки API запросов. 

#Запуск таймера
$watch = [System.Diagnostics.Stopwatch]::StartNew()
$watch.Start()

#Авторизация
$user_ = "admin"
$pass_ = "пароль от камер"
$secpasswd_ = ConvertTo-SecureString $pass_ -AsPlainText -Force
$cred_ = New-Object System.Management.Automation.PSCredential($user_, $secpasswd_)
      
# Получаем текущую дату
$currentDate = Get-Date -Format "dd-MM-yyyy"
# Файл для логов
$logFile = "С:\путь к вашему лог файлу\logfile_Cam_Dah_$currentDate.txt"

#IP адреса 
$DNS = '10.2.6.1' 
$IPL=  '10.2.6.'
$NetMask= '255.255.255.128'

#Новая сетка
#$NewIPNetwork=
#$NetMask=
#$DNS=

#Подставляем IP адрес в запрос на проверку, если статус код 200, то выполняем команды, если не 200, то пишем в лог ошибку. 
# Диапазон IP адресов
for ($i = 135; $i -le 159; $i++) {
    # Переменная для подставления IP адреса
    $IP = $IPL + $i

    

    # Отправляем запрос и сохраняем его в переменные для последующей работы
    try {
        # Отправляем запрос Invoke-WebRequest и берем параметры StatusCode и StatusDescription
        $Response = Invoke-WebRequest -Uri "http://$IP/cgi-bin/magicBox.cgi?action=getSystemInfo" -Credential $cred_
        # Записываем в переменные StatusCode и StatusDescription
        $StatusCode = $Response.StatusCode
        $StatusDescription = $Response.StatusDescription
    } 
    catch {
        $StatusCode = $_.Exception.Response.StatusCode.value__
        $StatusDescription = $_.Exception.Response.StatusDescription.value__
    }

    # Выводим полученные данные
    #$StatusCode
    #$StatusDescription
    Write-Host $IP $StatusCode $StatusDescription
      
    # Записываем в лог
    Add-Content -Path $logFile -Value "[$(Get-Date)] $IP - Статус: $StatusCode, Описание: $StatusDescription"
   

    # Если StatusCode равен 200, то выполняем все команды, указанные ниже
    if (200 -eq $StatusCode) {    
        # Переменная с основной частью API команды 
        $URLset = "http://$IP/cgi-bin/configManager.cgi?action=setConfig"

        # Сетевые настройки 
        # Меняем IP адрес, маску, шлюз
        # Write-host "IPAddress, SubnetMask, DefaultGateway"
        # Invoke-RestMethod -uri "$URLset&Network.eth0.IPAddress=$NewIPNetwork&Network.eth0.SubnetMask=$NetMask&Network.eth0.DefaultGateway=$DNS" -Credential $cred_
      #Add-Content -Path $logFile -Value "[$(Get-Date)] Заменили IP $IP адрес на $NewIPNetwork маску на $NetMask и шлюз 

        # Команда указывает, какой DNS записать в камеру
        Write-host "DnsServers 0"
        Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[0]=$DNS" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен DNS 0: $DNS на $IP"
   
        Write-host "DnsServers 1"
        Invoke-RestMethod -uri "$URLset&Network.eth0.DnsServers[1]=10.0.17.7" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен DNS 1: DNS сети камер на $IP"

        # Системные настройки
        Write-host "Language"
        Invoke-RestMethod -uri "$URLset&Language=Russian" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен язык: Russian на $IP"
   
        # Настройка времени
        Write-host "TimeZone"
        Invoke-RestMethod -uri "$URLset&NTP.TimeZone=3" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлена временная зона: +3 на $IP"
   
        #Write-host "NTP.Address"
        #Invoke-RestMethod -uri "$URLset&NTP.Address=ntp.pr-lg.ru" -Credential $cred_
      #Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен NTP адрес: ntp.pr-lg.ru на $IP"

        Write-host "NTP.Enable"
        Invoke-RestMethod -uri "$URLset&NTP.Address=10.0.17.5&NTP.Enable=true" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен адрес NTP и включен NTP на камере с адресом$IP"
   
        Write-host "TimeFormat"
        Invoke-RestMethod -uri "$URLset&Locales.TimeFormat=dd-MM-yyyy HH:mm:ss" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Установлен формат времени на $IP : dd-MM-yyyy HH:mm:ss"
   
        # Настройки видео      
        Write-host "EncodeBlend"
        Invoke-RestMethod -uri "$URLset&VideoWidget[0].ChannelTitle.EncodeBlend=false" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Выключено имя канала на $IP"

        # Настройки видео      
        Write-host "MotionDetect - Dejitter"
        Invoke-RestMethod -uri "$URLset&MotionDetect.MotionDetect[0].EventHandler.Dejitter=1" -Credential $cred_
        Add-Content -Path $logFile -Value "[$(Get-Date)] Устанавливает Антидизеринг на 1 единицу"        
    }
}

#Остановка таймера и вывод времени выполнения скрипта
$watch.Stop() 
Write-Host "Время выполнения скрипта $($watch.Elapsed)" 
