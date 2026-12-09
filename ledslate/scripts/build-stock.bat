@rem Builds unmodified OpenRGB into build\stock (toolchain check). Log: logs\build-stock.log
@setlocal
@call "%~dp0env.bat"
@set "ROOT=%~dp0..\.."
@if not exist "%ROOT%\build\stock" mkdir "%ROOT%\build\stock"
@pushd "%ROOT%\build\stock"
qmake "%ROOT%\OpenRGB.pro" CONFIG-=debug_and_release CONFIG+=release || exit /b 1
jom || exit /b 1
@popd
