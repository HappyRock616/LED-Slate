@rem Builds LED Slate into build\ledslate\release and deploys the Qt runtime next to LEDSlate.exe.
@rem Run from anywhere; output stays inside the project folder. Log: logs\build-ledslate.log
@setlocal
@call "%~dp0env.bat"
@set "ROOT=%~dp0..\.."
@if not exist "%ROOT%\build\ledslate" mkdir "%ROOT%\build\ledslate"
@pushd "%ROOT%\build\ledslate"
qmake "%ROOT%\OpenRGB.pro" CONFIG-=debug_and_release CONFIG+=release || exit /b 1
jom || exit /b 1
windeployqt --release --qmldir "%ROOT%\ledslate\qml" --no-translations --no-system-d3d-compiler --no-opengl-sw .\release\LEDSlate.exe || exit /b 1
@rem The offscreen platform lets selftest.ps1 run the UI invisibly
copy /y "%QTDIR%\plugins\platforms\qoffscreen.dll" .\release\platforms\ >nul || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check-deps.ps1" -Release ".\release" || exit /b 1
@popd
@echo LED Slate build OK: %ROOT%\build\ledslate\release\LEDSlate.exe
