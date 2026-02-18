@echo off
REM flash_qspi.bat — Generate BOOT.bin and flash to QSPI
REM
REM Prerequisites:
REM   1. output/fsbl/fsbl.elf    (run: xsct tcl/gen_fsbl.tcl)
REM   2. output/chipdemo.bit     (from Vivado build)
REM   3. output/chipdemo_fw.elf  (from SDK build, copy here)
REM
REM Usage:
REM   1. Set JP5 to JTAG
REM   2. Power on board, connect USB
REM   3. Run this script
REM   4. Set JP5 to QSPI
REM   5. Power cycle — demo boots!

set XILINX_SDK=C:\Xilinx\SDK\2019.1
set PROJECT_DIR=%~dp0
set OUTPUT_DIR=%PROJECT_DIR%output

echo ============================================
echo  Chipdemo QSPI Flash Tool
echo ============================================

REM Check prerequisites
if not exist "%OUTPUT_DIR%\fsbl\fsbl.elf" (
    echo ERROR: FSBL not found. Generate it first:
    echo   %XILINX_SDK%\bin\xsct.bat tcl\gen_fsbl.tcl
    exit /b 1
)
if not exist "%OUTPUT_DIR%\chipdemo.bit" (
    echo ERROR: Bitstream not found. Run Vivado build first.
    exit /b 1
)
if not exist "%OUTPUT_DIR%\chipdemo_fw.elf" (
    echo ERROR: Firmware ELF not found.
    echo   Build in SDK, then copy .elf to output\chipdemo_fw.elf
    exit /b 1
)

echo.
echo --- Step 1: Creating BOOT.bin ---
cd /d "%OUTPUT_DIR%"
%XILINX_SDK%\bin\bootgen.bat -image chipdemo.bif -o BOOT.bin -w on
if errorlevel 1 (
    echo ERROR: bootgen failed!
    exit /b 1
)
echo   Created: %OUTPUT_DIR%\BOOT.bin

echo.
echo --- Step 2: Flashing QSPI ---
echo   Make sure JP5 is set to JTAG and board is powered on...
%XILINX_SDK%\bin\program_flash.bat -f BOOT.bin -offset 0 ^
    -flash_type qspi-x4-single ^
    -fsbl fsbl\fsbl.elf ^
    -blank_check -verify
if errorlevel 1 (
    echo ERROR: Flash programming failed!
    exit /b 1
)

echo.
echo ============================================
echo  QSPI flash complete!
echo.
echo  Now:
echo    1. Power off the board
echo    2. Set JP5 jumper to QSPI
echo    3. Power on — demo starts automatically!
echo.
echo  Connect HDMI to monitor, headphones to audio jack.
echo  The demo plays her10.mod with reactive fractals.
echo ============================================
