@echo off
echo ================================================================================
echo  C4TERO PUF Multi-FPGA Physical Hardware Testing Suite
echo  Reference: IEEE TCSI February 2025 (Equations 5 & 6)
echo ================================================================================
echo.

set "PY_EXE=C:\Program Files\ANSYS Inc\ANSYS Student\v252\commonfiles\CPython\3_10\winx64\Release\python\python.exe"
if exist "%PY_EXE%" (
    "%PY_EXE%" sw\test_multi_boards.py
) else (
    python sw\test_multi_boards.py
)

echo.
pause
