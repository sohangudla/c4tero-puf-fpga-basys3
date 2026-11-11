@echo off
echo ========================================================
echo  Opening MicroBlaze C4TERO PUF SoC in Vivado GUI...
echo  Reference: IEEE TCSI 2025 (Section IV, Figure 7)
echo ========================================================
start "" "C:\Xilinx\Vivado\2018.2\bin\vivado.bat" mb_soc_proj\mb_soc_proj.xpr
