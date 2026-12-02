@echo off
rem C4TERO measurement campaign on one Basys-3 board (protocol-v2 bitstream).
rem Usage: run_multi_fpga_test.bat COM4 board1
rem Then, after all boards: python sw\evaluate.py results\board1 results\board2 results\board3
if "%~2"=="" (
  echo Usage: run_multi_fpga_test.bat COMx boardname
  exit /b 1
)
python sw\campaign.py --port %1 --board %2
pause
