@echo off
@rem LenoMusic HarmonyOS local build script.
@rem Wraps DevEco toolchain env and redirects hvigor cache to avoid ~/.hvigor EPERM.
@rem Usage: build.bat            (default: assembleHap)
@rem        build.bat clean      (run any other hvigor task)
setlocal
set "DEVECO=D:\DevEco Studio"
set "JAVA_HOME=%DEVECO%\jbr"
set "DEVECO_SDK_HOME=%DEVECO%\sdk"
set "HVIGOR_USER_HOME=%~dp0.hvigor-home"
set "PATH=%DEVECO%\tools\node;%PATH%"
if "%~1"=="" (
  call "%DEVECO%\tools\hvigor\bin\hvigorw.bat" --mode module -p module=entry@default -p product=default assembleHap --no-daemon
) else (
  call "%DEVECO%\tools\hvigor\bin\hvigorw.bat" --mode module -p module=entry@default -p product=default %* --no-daemon
)
endlocal