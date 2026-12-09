@rem LED Slate build environment: MSVC 2022 x64 + Qt 6.8.3 + jom (all tools under C:\Developer\Tools)
@call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsall.bat" x64 >nul
@set "QTDIR=C:\Developer\Tools\Qt-6.8.3\6.8.3\msvc2022_64"
@set "PATH=%QTDIR%\bin;C:\Developer\Tools\jom-1.1.7;%PATH%"
