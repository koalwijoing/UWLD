@echo off
call "D:\Visual Studio\VC\Auxiliary\Build\vcvars64.bat"
if errorlevel 1 exit /b 1
cl /nologo /O2 /MD /LD /fp:precise /I"E:\matlab\extern\include" p6_ray_mex.c /link /EXPORT:mexFunction /LIBPATH:"E:\matlab\extern\lib\win64\microsoft" libmex.lib libmx.lib /OUT:p6_ray_mex.mexw64
