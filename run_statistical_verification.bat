@echo off
echo ================================================================================
echo  Running C4TERO PUF Pre-Silicon Statistical Verification Suite...
echo  Reference: IEEE TCSI February 2025 (Section IV, Table IV)
echo ================================================================================
echo.

set "PY_EXE=C:\Program Files\ANSYS Inc\ANSYS Student\v252\commonfiles\CPython\3_10\winx64\Release\python\python.exe"
if exist "%PY_EXE%" (
    "%PY_EXE%" sw\run_simulation.py
) else (
    python sw\run_simulation.py
)

echo.
pause
