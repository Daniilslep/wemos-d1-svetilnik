# Заливка прошивки и веб-интерфейса на Wemos D1 mini (ESP8266, 4 МБ, FS 2 МБ).
# Запуск из папки репозитория:
#   powershell -ExecutionPolicy Bypass -File .\upload.ps1
# При необходимости поменяйте COM-порт.

$ErrorActionPreference = "Stop"

$Port = "COM6"
$Fqbn = "esp8266:esp8266:d1_mini:eesz=4M2M"
$Sketch = $PSScriptRoot
$DataDir = Join-Path $Sketch "data"
$Image = Join-Path $Sketch "littlefs.bin"

function Find-ArduinoCli {
  $candidates = @(
    "arduino-cli",
    "$env:LOCALAPPDATA\Programs\Arduino IDE\resources\app\lib\backend\resources\arduino-cli.exe"
  )
  foreach ($item in $candidates) {
    if ($item -eq "arduino-cli") {
      $cmd = Get-Command arduino-cli -ErrorAction SilentlyContinue
      if ($cmd) { return $cmd.Source }
    } elseif (Test-Path $item) {
      return $item
    }
  }
  throw "arduino-cli не найден. Установите Arduino IDE или arduino-cli."
}

function Find-FirstFile([string]$Root, [string]$Filter) {
  $found = Get-ChildItem $Root -Recurse -Filter $Filter -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $found) { throw "Не найден $Filter в $Root" }
  return $found.FullName
}

$cli = Find-ArduinoCli
$packages = Join-Path $env:LOCALAPPDATA "Arduino15\packages\esp8266"
$mklittlefs = Find-FirstFile (Join-Path $packages "tools\mklittlefs") "mklittlefs.exe"
$esptool = Find-FirstFile (Join-Path $packages "hardware\esp8266") "esptool.py"
$pyserial = Join-Path (Split-Path (Split-Path $esptool -Parent) -Parent) "pyserial"
if (-not (Test-Path $pyserial)) {
  $pyserial = Find-FirstFile (Join-Path $packages "hardware\esp8266") "serial"
  $pyserial = Split-Path $pyserial -Parent
}

Write-Host "Сборка прошивки..."
& $cli compile --fqbn $Fqbn $Sketch
if ($LASTEXITCODE -ne 0) { throw "Ошибка сборки" }

Write-Host "Заливка прошивки на $Port..."
& $cli upload -p $Port --fqbn $Fqbn $Sketch
if ($LASTEXITCODE -ne 0) { throw "Ошибка заливки прошивки" }

Write-Host "Сборка файловой системы..."
if (Test-Path $Image) { Remove-Item $Image -Force }
& $mklittlefs -c $DataDir -b 8192 -p 256 -s 0x1FA000 $Image
if ($LASTEXITCODE -ne 0) { throw "Ошибка сборки LittleFS" }

$python = Get-Command python -ErrorAction SilentlyContinue
if (-not $python) { throw "Python не найден. Он нужен для записи LittleFS через esptool." }

Write-Host "Заливка веб-интерфейса..."
$env:PYTHONPATH = $pyserial
& $python.Source $esptool --port $Port --baud 460800 write_flash 0x200000 $Image
if ($LASTEXITCODE -ne 0) { throw "Ошибка заливки LittleFS" }

Remove-Item $Image -Force -ErrorAction SilentlyContinue
Write-Host "Готово. Откройте http://leds.local/ или подключитесь к точке доступа LEDs - XXXX."
