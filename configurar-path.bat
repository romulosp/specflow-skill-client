@echo off
setlocal
set "SPECFLOW_HOME=%~dp0"
if "%SPECFLOW_HOME:~-1%"=="\" set "SPECFLOW_HOME=%SPECFLOW_HOME:~0,-1%"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command ^
  "$homePath = [IO.Path]::GetFullPath($env:SPECFLOW_HOME); " ^
  "$binPath = Join-Path $homePath 'bin'; " ^
  "if (!(Test-Path -LiteralPath (Join-Path $binPath 'specflow.cmd'))) { throw 'Launcher specflow.cmd nao encontrado em bin.' }; " ^
  "[Environment]::SetEnvironmentVariable('SPECFLOW_HOME', $homePath, 'User'); " ^
  "$current = [Environment]::GetEnvironmentVariable('Path', 'User'); " ^
  "$entries = @($current -split ';' | Where-Object { $_ }); " ^
  "if ($entries -notcontains '%SPECFLOW_HOME%\bin') { $entries += '%SPECFLOW_HOME%\bin' }; " ^
  "[Environment]::SetEnvironmentVariable('Path', ($entries -join ';'), 'User'); " ^
  "Write-Output ('SPECFLOW_HOME=' + $homePath); Write-Output 'Adicionado %SPECFLOW_HOME%\bin ao PATH de usuario.'"
if errorlevel 1 exit /b 1
echo Feche e reabra os terminais para carregar as variaveis atualizadas.
